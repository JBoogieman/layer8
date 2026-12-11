using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.Management;
using System.Windows.Forms;

namespace Layer8.Device
{
    /// <summary>A key or value on the Registry tab: what double-click opens and Copy key path copies.</summary>
    internal sealed class RegistryEntry
    {
        /// <summary>The key itself (a subkey row or a search hit's key), or the key holding the value.</summary>
        public string KeyPath;
        public bool IsKey;
    }

    /// <summary>
    /// System Information's Registry tab (1.5): browse a device's registry over WMI's registry provider (StdRegProv),
    /// the same connection every other tab uses. Read-only on purpose: this class only ever calls StdRegProv's Enum and
    /// Get methods, and the regression script checks that it calls nothing else. Admins check uninstall strings, policy
    /// keys and app settings this way; Recast's newest tool (Right Click Tools 5.12, Aug 2026) does the same.
    /// </summary>
    internal sealed class RegistryBrowser
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(RegistryBrowser));

        /// <summary>The hives WMI can reach. HKCU over WMI is the WMI service's own, not the signed-in user's: use HKU\SID.</summary>
        internal static readonly Dictionary<string, uint> Hives = new Dictionary<string, uint>(StringComparer.OrdinalIgnoreCase)
        {
            { "HKLM", 0x80000002 },
            { "HKU", 0x80000003 },
            { "HKCR", 0x80000000 },
            { "HKCC", 0x80000005 },
        };

        private static readonly Dictionary<string, string> LongNames = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            { "HKEY_LOCAL_MACHINE", "HKLM" },
            { "HKEY_USERS", "HKU" },
            { "HKEY_CLASSES_ROOT", "HKCR" },
            { "HKEY_CURRENT_CONFIG", "HKCC" },
        };

        /// <summary>Jump to: the keys admins look at most.</summary>
        internal static readonly KeyValuePair<string, string>[] Shortcuts =
        {
            new KeyValuePair<string, string>("Uninstall", @"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"),
            new KeyValuePair<string, string>("Uninstall (32-bit)", @"HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"),
            new KeyValuePair<string, string>("Run", @"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"),
            new KeyValuePair<string, string>("Policies", @"HKLM\SOFTWARE\Policies"),
            new KeyValuePair<string, string>("ConfigMgr client", @"HKLM\SOFTWARE\Microsoft\SMS"),
            new KeyValuePair<string, string>("Pending restart (servicing)", @"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing"),
            new KeyValuePair<string, string>("Users (HKU)", "HKU"),
        };

        internal const string StartKey = @"HKLM\SOFTWARE";
        internal const int FindDepth = 5;
        internal const int FindKeys = 2000;
        /// <summary>Binary values show this many bytes.</summary>
        internal const int BinaryShown = 64;

        /// <summary>The key shown, always as HIVE\path.</summary>
        public string CurrentKey { get; private set; } = StartKey;

        /// <summary>When set, the next read searches below CurrentKey for this instead of listing it.</summary>
        private string findText;

        /// <summary>The key box in the header, kept in step when a double-click opens a key.</summary>
        private TextBox keyBox;

        /// <summary>Shows CurrentKey in the key box (on the UI thread).</summary>
        public void ShowKey()
        {
            if (keyBox != null) keyBox.Text = CurrentKey;
        }

        public void Open(string path)
        {
            CurrentKey = Normalize(path) ?? throw new ArgumentException("\"" + path + "\" isn't a registry key Layer8 can read. Start with HKLM, HKU, HKCR or HKCC.");
            findText = null;
        }

        public void Up()
        {
            int cut = CurrentKey.LastIndexOf('\\');
            if (cut > 0) CurrentKey = CurrentKey.Substring(0, cut);
            findText = null;
        }

        public void Find(string text)
        {
            findText = string.IsNullOrWhiteSpace(text) ? null : text.Trim();
        }

        public bool Searching => findText != null;

        /// <summary>
        /// "HKLM\SOFTWARE\x" from what someone typed or pasted: HKEY_LOCAL_MACHINE\..., regedit's "Computer\..." and
        /// stray backslashes are all fine. Null when the hive isn't one WMI can read.
        /// </summary>
        internal static string Normalize(string path)
        {
            if (string.IsNullOrWhiteSpace(path)) return null;
            string text = path.Trim().Trim('\\');
            if (text.StartsWith(@"Computer\", StringComparison.OrdinalIgnoreCase)) text = text.Substring(9);
            string[] parts = text.Split(new[] { '\\' }, StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length == 0) return null;
            string hive = LongNames.TryGetValue(parts[0], out string shortName) ? shortName : parts[0].ToUpperInvariant();
            if (!Hives.ContainsKey(hive)) return null;
            parts[0] = hive;
            return string.Join(@"\", parts);
        }

        internal static void Split(string key, out uint hive, out string subKey)
        {
            int cut = key.IndexOf('\\');
            hive = Hives[cut < 0 ? key : key.Substring(0, cut)];
            subKey = cut < 0 ? string.Empty : key.Substring(cut + 1);
        }

        /// <summary>What the tab shows: the current key's subkeys and values, or Find's hits.</summary>
        public InfoTable Read(string host)
        {
            using (ManagementClass registry = new ManagementClass(Utility.GetWMIScope(host, "default"), new ManagementPath("StdRegProv"), null))
            {
                InvokeMethodOptions options = new InvokeMethodOptions { Context = Utility.Provider64Context() };
                return findText == null ? List(registry, options) : Search(registry, options, findText);
            }
        }

        private InfoTable List(ManagementClass registry, InvokeMethodOptions options)
        {
            string key = CurrentKey;
            string[] subKeys = EnumKey(registry, options, key);
            if (subKeys == null) throw new InvalidOperationException(key + " isn't there, or you can't read it");
            InfoTable table = new InfoTable("Name", "Type", "Data");
            foreach (string name in subKeys.OrderBy(n => n, StringComparer.OrdinalIgnoreCase))
            {
                table.AddTagged(new RegistryEntry { KeyPath = key + "\\" + name, IsKey = true }, new InfoCell(name, "0" + name), "Key", string.Empty);
            }
            foreach (RegistryValueRow value in Values(registry, options, key))
            {
                table.AddTagged(new RegistryEntry { KeyPath = key }, new InfoCell(value.Name.Length == 0 ? "(Default)" : value.Name, "1" + value.Name), value.Type, value.Data);
            }
            table.Note = key + "; double-click a key to open it";
            return table;
        }

        /// <summary>Key names, value names and string data containing the text, below the current key, within the limits.</summary>
        private InfoTable Search(ManagementClass registry, InvokeMethodOptions options, string text)
        {
            InfoTable table = new InfoTable("Key", "Name", "Type", "Data");
            Queue<KeyValuePair<string, int>> queue = new Queue<KeyValuePair<string, int>>();
            queue.Enqueue(new KeyValuePair<string, int>(CurrentKey, 0));
            int keys = 0;
            bool tooDeep = false;
            while (queue.Count > 0 && keys < FindKeys)
            {
                KeyValuePair<string, int> next = queue.Dequeue();
                keys++;
                string key = next.Key;
                string[] subKeys = EnumKey(registry, options, key) ?? new string[0];
                foreach (string name in subKeys)
                {
                    string path = key + "\\" + name;
                    if (Contains(name, text)) table.AddTagged(new RegistryEntry { KeyPath = path, IsKey = true }, path, string.Empty, "Key", string.Empty);
                    if (next.Value + 1 < FindDepth) queue.Enqueue(new KeyValuePair<string, int>(path, next.Value + 1));
                    else if (EnumKey(registry, options, path)?.Length > 0) tooDeep = true;
                }
                foreach (RegistryValueRow value in Values(registry, options, key))
                {
                    bool textData = value.Type == "REG_SZ" || value.Type == "REG_EXPAND_SZ" || value.Type == "REG_MULTI_SZ";
                    if (Contains(value.Name, text) || (textData && Contains(value.Data, text)))
                        table.AddTagged(new RegistryEntry { KeyPath = key, IsKey = true }, key, value.Name.Length == 0 ? "(Default)" : value.Name, value.Type, value.Data);
                }
            }
            bool stopped = queue.Count > 0;
            table.Note = string.Format("Find \"{0}\" below {1}: searched {2} keys{3}; double-click a hit to open its key", text, CurrentKey, keys,
                stopped ? string.Format(", stopped at {0} (open a key further down to search there)", FindKeys)
                : tooDeep ? string.Format(", {0} levels down (open a key further down to search deeper)", FindDepth) : string.Empty);
            log.InfoFormat("Registry Find \"{0}\" below {1}: {2} hits in {3} keys", text, CurrentKey, table.Rows.Count, keys);
            return table;
        }

        private static bool Contains(string value, string text) => value != null && value.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0;

        private sealed class RegistryValueRow
        {
            public string Name, Type, Data;
        }

        /// <summary>A key's subkeys (empty when it has none), or null when it isn't there or can't be read.</summary>
        private static string[] EnumKey(ManagementClass registry, InvokeMethodOptions options, string key)
        {
            Split(key, out uint hive, out string subKey);
            using (ManagementBaseObject input = registry.GetMethodParameters("EnumKey"))
            {
                input["hDefKey"] = hive;
                input["sSubKeyName"] = subKey;
                using (ManagementBaseObject output = registry.InvokeMethod("EnumKey", input, options))
                {
                    if (Convert.ToUInt32(output?["ReturnValue"] ?? 1u) != 0) return null;
                    return output["sNames"] as string[] ?? new string[0];
                }
            }
        }

        private static List<RegistryValueRow> Values(ManagementClass registry, InvokeMethodOptions options, string key)
        {
            List<RegistryValueRow> rows = new List<RegistryValueRow>();
            Split(key, out uint hive, out string subKey);
            string[] names;
            int[] types;
            using (ManagementBaseObject input = registry.GetMethodParameters("EnumValues"))
            {
                input["hDefKey"] = hive;
                input["sSubKeyName"] = subKey;
                using (ManagementBaseObject output = registry.InvokeMethod("EnumValues", input, options))
                {
                    if (Convert.ToUInt32(output?["ReturnValue"] ?? 1u) != 0) return rows;
                    names = output["sNames"] as string[];
                    types = output["Types"] as int[];
                }
            }
            if (names == null || types == null) return rows;   // no values, or only an unset (Default)
            for (int i = 0; i < names.Length && i < types.Length; i++)
            {
                rows.Add(new RegistryValueRow { Name = names[i] ?? string.Empty, Type = TypeName(types[i]), Data = Data(registry, options, hive, subKey, names[i] ?? string.Empty, types[i]) });
            }
            return rows.OrderBy(r => r.Name, StringComparer.OrdinalIgnoreCase).ToList();
        }

        internal static string TypeName(int type)
        {
            switch (type)
            {
                case 1: return "REG_SZ";
                case 2: return "REG_EXPAND_SZ";
                case 3: return "REG_BINARY";
                case 4: return "REG_DWORD";
                case 7: return "REG_MULTI_SZ";
                case 11: return "REG_QWORD";
                default: return "Type " + type.ToString(CultureInfo.InvariantCulture);
            }
        }

        /// <summary>The value as regedit would show it; blank for a type StdRegProv can't read.</summary>
        private static string Data(ManagementClass registry, InvokeMethodOptions options, uint hive, string subKey, string name, int type)
        {
            string method;
            switch (type)
            {
                case 1: method = "GetStringValue"; break;
                case 2: method = "GetExpandedStringValue"; break;
                case 3: method = "GetBinaryValue"; break;
                case 4: method = "GetDWORDValue"; break;
                case 7: method = "GetMultiStringValue"; break;
                case 11: method = "GetQWORDValue"; break;
                default: return null;
            }
            using (ManagementBaseObject input = registry.GetMethodParameters(method))
            {
                input["hDefKey"] = hive;
                input["sSubKeyName"] = subKey;
                input["sValueName"] = name;
                using (ManagementBaseObject output = registry.InvokeMethod(method, input, options))
                {
                    if (Convert.ToUInt32(output?["ReturnValue"] ?? 1u) != 0) return null;
                    return FormatData(type, type == 3 || type == 4 || type == 11 ? output["uValue"] : output["sValue"]);
                }
            }
        }

        internal static string FormatData(int type, object value)
        {
            if (value == null) return null;
            switch (type)
            {
                case 3:
                    byte[] bytes = value as byte[] ?? new byte[0];
                    string hex = string.Join(" ", bytes.Take(BinaryShown).Select(b => b.ToString("x2", CultureInfo.InvariantCulture)));
                    return bytes.Length > BinaryShown ? string.Format("{0} ... ({1} bytes)", hex, bytes.Length) : hex;
                case 4:
                    uint dword = Convert.ToUInt32(value, CultureInfo.InvariantCulture);
                    return string.Format(CultureInfo.InvariantCulture, "0x{0:x8} ({0})", dword);
                case 11:
                    ulong qword = Convert.ToUInt64(value, CultureInfo.InvariantCulture);
                    return string.Format(CultureInfo.InvariantCulture, "0x{0:x16} ({0})", qword);
                case 7:
                    return string.Join(" | ", value as string[] ?? new string[0]);
                default:
                    return value as string;
            }
        }

        /// <summary>
        /// The bar above the Registry tab's list: the key box with Go and Up, Jump to, Find and Copy key path.
        /// reload reads the tab again; selected gives the selected rows' entries.
        /// </summary>
        internal Control Header(Action reload, Func<IList<object>> selected)
        {
            // Laid out at its design width before the controls go in: docked, it then stretches to the tab, and the
            // right-anchored buttons move with its right edge. Created at the default 200 px, they moved off screen.
            Panel bar = new Panel { Height = 30, Width = 780 };
            Label keyLabel = new Label { Text = "Key:", Location = new Point(3, 8), AutoSize = true };
            TextBox key = new TextBox { Text = CurrentKey, Location = new Point(35, 5), Size = new Size(330, 20), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            keyBox = key;
            Button go = new Button { Text = "Go", Location = new Point(371, 4), Size = new Size(40, 23), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            Button up = new Button { Text = "Up", Location = new Point(415, 4), Size = new Size(40, 23), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            ComboBox jump = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Location = new Point(461, 5), Size = new Size(150, 21), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            Button find = new Button { Text = "Find...", Location = new Point(617, 4), Size = new Size(60, 23), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            Button copyPath = new Button { Text = "Copy key path", Location = new Point(681, 4), Size = new Size(95, 23), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            jump.Items.Add("Jump to...");
            foreach (KeyValuePair<string, string> shortcut in Shortcuts) jump.Items.Add(shortcut.Key);
            jump.SelectedIndex = 0;

            void Show(Action change)
            {
                try
                {
                    change();
                }
                catch (ArgumentException ex)
                {
                    MessageBox.Show(bar.FindForm(), ex.Message, "Registry", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    key.Text = CurrentKey;   // back to the key the list shows
                    return;
                }
                key.Text = CurrentKey;
                reload();
            }

            go.Click += (s, e) => Show(() => Open(key.Text));
            key.KeyDown += (s, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                Show(() => Open(key.Text));
            };
            up.Click += (s, e) => Show(Up);
            jump.SelectedIndexChanged += (s, e) =>
            {
                if (jump.SelectedIndex <= 0) return;
                string path = Shortcuts[jump.SelectedIndex - 1].Value;
                jump.SelectedIndex = 0;
                Show(() => Open(path));
            };
            find.Click += (s, e) =>
            {
                string text = InputPrompt.Ask("Find in the registry",
                    string.Format("Key names, value names and text data containing (below {0}, {1} levels and {2} keys at most):", CurrentKey, FindDepth, FindKeys), null, owner: find.FindForm());
                if (text == null) return;
                Show(() => Find(text));
            };
            copyPath.Click += (s, e) =>
            {
                RegistryEntry one = selected().OfType<RegistryEntry>().Count() == 1 ? selected().OfType<RegistryEntry>().First() : null;
                string path = one?.KeyPath ?? CurrentKey;
                try
                {
                    Clipboard.SetText(path);
                }
                catch (System.Runtime.InteropServices.ExternalException)
                {
                    // Another program had the clipboard open; a second click works.
                }
            };

            bar.Controls.AddRange(new Control[] { keyLabel, key, go, up, jump, find, copyPath });
            bar.Dock = DockStyle.Top;
            return bar;
        }

        /// <summary>Double-click: a key (or a search hit) opens; a value does nothing.</summary>
        internal bool Activate(object tag)
        {
            if (!(tag is RegistryEntry entry) || !entry.IsKey) return false;
            CurrentKey = entry.KeyPath;
            findText = null;
            return true;
        }
    }
}
