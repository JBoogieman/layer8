using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Management;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace Layer8.Device
{
    /// <summary>One user profile on a device, as Free up space and the Profiles tab read it.</summary>
    internal sealed class DeviceProfile
    {
        public string Sid;
        /// <summary>The profile's folder on the device, as Windows has it (C:\Users\jdoe).</summary>
        public string Folder;
        /// <summary>The account's name, or the folder's name when the console can't look it up (a local account of the device).</summary>
        public string User;
        /// <summary>Signed in, or a service is using it.</summary>
        public bool Loaded;
        /// <summary>Windows' own (SYSTEM, the service accounts), by Win32_UserProfile.Special.</summary>
        public bool Special;
        /// <summary>
        /// When it was last signed out of, in UTC: the ProfileList key's LocalProfileUnloadTime (Windows 10 1903 and
        /// later write it at sign-out), else NTUSER.DAT's last write over C$. Null when neither could be read.
        /// </summary>
        public DateTime? LastSignOut;
        /// <summary>Where LastSignOut came from: "sign-out" or "NTUSER.DAT"; null with no LastSignOut.</summary>
        public string SignOutFrom;
        /// <summary>Win32_UserProfile.LastUseTime, shown on the Profiles tab only: Windows updates touch it on every profile, so no rule reads it.</summary>
        public DateTime? LastUsed;
    }

    /// <summary>What Free up space would do on one device: the profiles it would delete, and the ones it keeps and why.</summary>
    internal sealed class ProfilePlan
    {
        public string Host;
        public readonly List<DeviceProfile> Delete = new List<DeviceProfile>();
        public readonly List<KeyValuePair<DeviceProfile, string>> Kept = new List<KeyValuePair<DeviceProfile, string>>();
        /// <summary>Why the device's profiles couldn't be read; null when they could.</summary>
        public string Error;
    }

    /// <summary>
    /// Free up space from the Health Dashboard's Low disk tile: deletes user profiles nobody has signed out of in a set
    /// number of days, and clears the ConfigMgr client cache. A profile is deleted only by Windows' own way
    /// (Win32_UserProfile's Delete, which removes the folder and its ProfileList key together), and only after the
    /// dashboard has listed it by name and the admin has said yes (and typed the count, for more than one device).
    ///
    /// Never deleted: a loaded profile (signed in, or a service is using it), the profile of anyone signed in now,
    /// Windows' own profiles, the built-in Administrator (RID 500), one used inside the days, one whose last
    /// sign-out can't be read, and anything on a server. Win32_UserProfile.LastUseTime isn't used: Windows updates
    /// touch it on every profile, so it makes old profiles look new.
    /// </summary>
    internal static class ProfileCleanup
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(ProfileCleanup));
        private const string ProfileListKey = @"SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList";
        /// <summary>A SID as Win32_UserProfile has it, and nothing else: it goes into a WMI object path.</summary>
        private static readonly Regex SidPattern = new Regex(@"^S-1-\d+(-\d+)+$", RegexOptions.Compiled);

        /// <summary>
        /// Every profile on the device, Windows' own included (Special), with the last sign-out read as described on
        /// DeviceProfile. One registry read per profile, and C$ only for the ones without a sign-out time.
        /// </summary>
        internal static List<DeviceProfile> ReadProfiles(string host)
        {
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            ManagementScope registry = Utility.GetWMIScope(host, "default");
            List<DeviceProfile> profiles = new List<DeviceProfile>();
            foreach (ManagementObject profile in Utility.SearchWMIToList(cimv2, "SELECT SID, LocalPath, LastUseTime, Loaded, Special FROM Win32_UserProfile"))
            {
                using (profile)
                {
                    DeviceProfile read = new DeviceProfile
                    {
                        Sid = profile["SID"] as string ?? string.Empty,
                        Folder = profile["LocalPath"] as string,
                        Loaded = profile["Loaded"] is bool loaded && loaded,
                        Special = profile["Special"] is bool special && special,
                        LastUsed = ClientActions.ToDateTime(profile["LastUseTime"]),
                    };
                    read.User = AccountName(read.Sid) ?? Path.GetFileName(read.Folder ?? string.Empty);
                    if (!read.Special)
                    {
                        read.LastSignOut = UnloadTime(registry, read.Sid);
                        if (read.LastSignOut.HasValue) read.SignOutFrom = "sign-out";
                        else
                        {
                            read.LastSignOut = HiveWritten(host, read.Folder);
                            if (read.LastSignOut.HasValue) read.SignOutFrom = "NTUSER.DAT";
                        }
                    }
                    profiles.Add(read);
                }
            }
            return profiles;
        }

        /// <summary>The account's name as the console's side can look it up; null for a local account of the device, or an unknown SID.</summary>
        private static string AccountName(string sid)
        {
            if (string.IsNullOrEmpty(sid)) return null;
            try
            {
                return new System.Security.Principal.SecurityIdentifier(sid).Translate(typeof(System.Security.Principal.NTAccount)).Value;
            }
            catch (SystemException)
            {
                return null;
            }
        }

        /// <summary>
        /// LocalProfileUnloadTimeHigh and Low under the profile's ProfileList key, as a FILETIME in UTC. Null when either
        /// is missing (older Windows, or never signed out) or 0.
        /// </summary>
        private static DateTime? UnloadTime(ManagementScope registry, string sid)
        {
            if (!SidPattern.IsMatch(sid ?? string.Empty)) return null;
            object high = SystemInfoReader.RegistryValue(registry, "GetDWORDValue", ProfileListKey + "\\" + sid, "LocalProfileUnloadTimeHigh");
            object low = SystemInfoReader.RegistryValue(registry, "GetDWORDValue", ProfileListKey + "\\" + sid, "LocalProfileUnloadTimeLow");
            if (high == null || low == null) return null;
            return FromFileTime(Convert.ToUInt32(high, CultureInfo.InvariantCulture), Convert.ToUInt32(low, CultureInfo.InvariantCulture));
        }

        /// <summary>Two DWORDs of a FILETIME as a UTC time; null for 0 or a value outside what a FILETIME holds.</summary>
        internal static DateTime? FromFileTime(uint high, uint low)
        {
            long ticks = (long)(((ulong)high << 32) | low);
            if (ticks <= 0) return null;
            try
            {
                return DateTime.FromFileTimeUtc(ticks);
            }
            catch (ArgumentOutOfRangeException)
            {
                return null;
            }
        }

        /// <summary>When the profile's NTUSER.DAT was last written, over the admin share; null if it can't be read.</summary>
        private static DateTime? HiveWritten(string host, string folder)
        {
            if (folder == null || folder.Length < 3 || !char.IsLetter(folder[0]) || folder[1] != ':' || folder[2] != '\\') return null;
            string hive = string.Format(@"\\{0}\{1}${2}\NTUSER.DAT", Utility.ComputerName(host), folder[0], folder.Substring(2).TrimEnd('\\'));
            try
            {
                return File.Exists(hive) ? File.GetLastWriteTimeUtc(hive) : (DateTime?)null;
            }
            catch (Exception ex) when (ex is IOException || ex is UnauthorizedAccessException || ex is NotSupportedException || ex is ArgumentException)
            {
                log.DebugFormat("Profiles on {0}: no NTUSER.DAT time for {1}: {2}", host, folder, ex.Message);
                return null;
            }
        }

        /// <summary>The SIDs of everyone signed in now: the owners of explorer.exe, as the dashboard's Signed in reads them.</summary>
        internal static HashSet<string> SignedInSids(ManagementScope cimv2)
        {
            HashSet<string> sids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (ManagementObject explorer in Utility.SearchWMIToList(cimv2, "SELECT Handle FROM Win32_Process WHERE Name = 'explorer.exe'"))
            {
                using (explorer)
                using (ManagementBaseObject owner = explorer.InvokeMethod("GetOwnerSid", null, null))
                {
                    if (owner?["Sid"] is string sid && sid.Length > 0) sids.Add(sid);
                }
            }
            return sids;
        }

        /// <summary>
        /// Why a profile is kept, or null when Free up space may delete it. In the order the never-list is checked, so
        /// the first reason is the one that matters: a server, Windows' own, the built-in Administrator, loaded, signed
        /// in now, no sign-out time, then used inside the days.
        /// </summary>
        internal static string WhyKept(DeviceProfile profile, int days, DateTime nowUtc, ICollection<string> signedIn, bool? isServer)
        {
            if (isServer == true) return "a server";
            if (isServer == null) return "couldn't tell if it's a server";
            string sid = profile.Sid ?? string.Empty;
            // Real people's accounts: domain and local (S-1-5-21-...) and Entra ID (S-1-12-1-...). The rest is Windows'.
            bool person = sid.StartsWith("S-1-5-21-", StringComparison.OrdinalIgnoreCase) || sid.StartsWith("S-1-12-1-", StringComparison.OrdinalIgnoreCase);
            if (profile.Special || !person || !SidPattern.IsMatch(sid)) return "Windows' own profile";
            if (sid.EndsWith("-500", StringComparison.Ordinal)) return "the built-in Administrator";
            if (profile.Loaded) return "loaded (signed in, or a service is using it)";
            if (signedIn != null && signedIn.Contains(sid)) return "signed in now";
            if (!profile.LastSignOut.HasValue) return "last sign-out unknown";
            TimeSpan age = nowUtc - profile.LastSignOut.Value;
            if (age.TotalDays < days) return "used " + (age.TotalDays < 1 ? "today" : Utility.Days((int)age.TotalDays) + " ago");
            return null;
        }

        /// <summary>What Free up space would delete on one device, read now. A device that can't be read comes back with Error set.</summary>
        internal static ProfilePlan Plan(string host, int days)
        {
            ProfilePlan plan = new ProfilePlan { Host = host };
            try
            {
                ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
                bool? isServer = IsServer(cimv2);
                HashSet<string> signedIn = SignedInSids(cimv2);
                DateTime now = DateTime.UtcNow;
                foreach (DeviceProfile profile in ReadProfiles(host))
                {
                    string why = WhyKept(profile, days, now, signedIn, isServer);
                    if (why == null) plan.Delete.Add(profile);
                    else if (!profile.Special) plan.Kept.Add(new KeyValuePair<DeviceProfile, string>(profile, why));
                }
            }
            catch (Exception ex)
            {
                Exception root = SafeAction.Unwrap(ex);
                plan.Error = root.Message.Trim();
                log.Warn(string.Format("Free up space on {0}: couldn't read its profiles", host), root);
            }
            return plan;
        }

        private static bool? IsServer(ManagementScope cimv2)
        {
            using (ManagementObject os = Utility.GetFirstWMIInstance(cimv2, "SELECT ProductType FROM Win32_OperatingSystem"))
            {
                object productType = os?["ProductType"];
                return productType == null ? (bool?)null : Convert.ToUInt32(productType, CultureInfo.InvariantCulture) != 1;
            }
        }

        /// <summary>Free space on C:, in bytes; null when it can't be read.</summary>
        private static double? FreeOnC(ManagementScope cimv2)
        {
            using (ManagementObject disk = Utility.GetFirstWMIInstance(cimv2, "SELECT FreeSpace FROM Win32_LogicalDisk WHERE DeviceID = 'C:'"))
            {
                return disk?["FreeSpace"] == null ? (double?)null : Convert.ToDouble(disk["FreeSpace"], CultureInfo.InvariantCulture);
            }
        }

        /// <summary>
        /// Free up space on one device, after the dashboard's question: the profiles approved for it (by SID) that
        /// still pass the never-list when read again now, then the client cache if asked. A profile someone signed in to
        /// since the question is kept. Reports C: before and after, what was deleted and what Windows refused.
        /// </summary>
        internal static DeviceColumns FreeUpSpace(IResultObject device, ICollection<string> approvedSids, int days, bool clearCache)
        {
            string host = device["Name"].StringValue;
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            double? before = FreeOnC(cimv2);
            List<string> deleted = new List<string>();
            List<string> notDeleted = new List<string>();

            if (approvedSids != null && approvedSids.Count > 0)
            {
                ProfilePlan plan = Plan(host, days);
                if (plan.Error != null) throw new InvalidOperationException("Couldn't read its profiles again: " + plan.Error);
                foreach (KeyValuePair<DeviceProfile, string> kept in plan.Kept.Where(each => approvedSids.Contains(each.Key.Sid)))
                {
                    notDeleted.Add(kept.Key.User + " (" + kept.Value + " now)");
                }
                foreach (DeviceProfile profile in plan.Delete.Where(each => approvedSids.Contains(each.Sid)))
                {
                    string refused = DeleteProfile(cimv2, host, profile);
                    if (refused == null) deleted.Add(profile.User);
                    else notDeleted.Add(profile.User + " (" + refused + ")");
                }
            }

            string cache = null;
            if (clearCache)
            {
                try
                {
                    cache = ClientActions.ClearClientCache(device);
                }
                catch (Exception ex)
                {
                    Exception root = SafeAction.Unwrap(ex);
                    cache = root is ManagementException wmi && ClientActions.IsNoClient(wmi) ? "No client" : "Couldn't clear: " + root.Message.Trim();
                    log.Warn(string.Format("Free up space on {0}: couldn't clear the client cache", host), root);
                }
            }

            double? after = FreeOnC(cimv2);
            double? freed = before.HasValue && after.HasValue ? after.Value - before.Value : (double?)null;
            DeviceColumns columns = new DeviceColumns()
                .Add("C: free before", before.HasValue ? Utility.FormatBytes(before.Value, "0.#") : null, before)
                .Add("C: free after", after.HasValue ? Utility.FormatBytes(after.Value, "0.#") : null, after)
                .Add("Freed", freed.HasValue ? Utility.FormatBytes(Math.Max(0, freed.Value), "0.#") : null, freed)
                .Add("Profiles deleted", deleted.Count == 0 ? (approvedSids?.Count > 0 ? "None" : null) : deleted.Count + ": " + string.Join(", ", deleted), deleted.Count)
                .Add("Not deleted", string.Join("; ", notDeleted))
                .Add("Client cache", cache);
            columns.Status = freed.HasValue ? "Freed " + Utility.FormatBytes(Math.Max(0, freed.Value), "0.#") : "Done";
            columns.Summary = string.Format("{0}; profiles deleted: {1}{2}{3}", columns.Status, deleted.Count == 0 ? "none" : string.Join(", ", deleted),
                notDeleted.Count == 0 ? string.Empty : "; not deleted: " + string.Join("; ", notDeleted), cache == null ? string.Empty : "; client cache: " + cache);
            return columns;
        }

        /// <summary>
        /// Deletes one profile the Windows way: Win32_UserProfile's Delete removes its folder and ProfileList key
        /// together. The only place Layer8 deletes a profile. Null when it's gone, or Windows' reason when it refused.
        /// </summary>
        private static string DeleteProfile(ManagementScope cimv2, string host, DeviceProfile profile)
        {
            if (!SidPattern.IsMatch(profile.Sid ?? string.Empty)) return "not a SID Layer8 can name";
            try
            {
                using (ManagementObject instance = new ManagementObject(cimv2, new ManagementPath("Win32_UserProfile.SID='" + profile.Sid + "'"), null))
                {
                    instance.Delete();
                }
                log.InfoFormat("Free up space on {0}: deleted the profile of {1} ({2}, {3}), last signed out {4:u} ({5})",
                    host, profile.User, profile.Sid, profile.Folder, profile.LastSignOut, profile.SignOutFrom);
                return null;
            }
            catch (Exception ex) when (ex is ManagementException || ex is System.Runtime.InteropServices.COMException || ex is UnauthorizedAccessException)
            {
                log.Warn(string.Format("Free up space on {0}: Windows refused to delete the profile of {1} ({2})", host, profile.User, profile.Sid), ex);
                return ex.Message.Trim().TrimEnd('.');
            }
        }

        /// <summary>
        /// System Information's Profiles tab: the profiles that aren't Windows' own, with the last sign-out Free Up
        /// Space goes by beside Windows' "last used", and whether each is loaded. Each row stands for its profile, for
        /// the tab's Delete button.
        /// </summary>
        internal static InfoTable ProfilesTable(string host)
        {
            InfoTable table = new InfoTable("User", "Folder", "Last sign-out", "Last used", "Loaded");
            foreach (DeviceProfile profile in ReadProfiles(host).Where(each => !each.Special))
            {
                InfoCell signOut = profile.LastSignOut.HasValue
                    ? new InfoCell(profile.LastSignOut.Value.ToLocalTime().ToString("g") + (profile.SignOutFrom == "NTUSER.DAT" ? " (NTUSER.DAT)" : string.Empty), profile.LastSignOut.Value)
                    : new InfoCell("Unknown", DateTime.MinValue);
                InfoCell lastUsed = profile.LastUsed.HasValue ? new InfoCell(profile.LastUsed.Value.ToString("g"), profile.LastUsed.Value) : new InfoCell(null);
                table.AddTagged(profile, profile.User, profile.Folder, signOut, lastUsed, profile.Loaded ? "Yes" : "No");
            }
            table.Note = "Loaded means signed in, or a service is using the profile. Last sign-out is what Free Up Space goes by; Windows updates touch Last used on every profile";
            return table;
        }

        /// <summary>
        /// The Profiles tab's Delete: the selected profiles, after the same never-list Free Up Space uses (Layer8
        /// Settings' days), and a question naming each one with No as the default. The device is read again just
        /// before deleting (who's signed in, whether it's a server), and only the named profiles that still qualify go.
        /// </summary>
        internal static Func<string> PrepareDelete(IWin32Window owner, string host, IList<object> selected)
        {
            const string Title = "Delete Profile";
            List<DeviceProfile> profiles = selected.OfType<DeviceProfile>().ToList();
            if (profiles.Count == 0)
            {
                MessageBox.Show(owner, "Select the profile or profiles to delete.", Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return null;
            }
            int days = Layer8Settings.OldProfileDays;
            DateTime now = DateTime.UtcNow;
            // What the tab already knows; who's signed in now and whether it's a server are read again when it runs.
            List<string> refused = profiles.Select(each => new { each.User, Why = WhyKept(each, days, now, null, false) })
                .Where(each => each.Why != null).Select(each => each.User + ": " + each.Why).ToList();
            if (refused.Count > 0)
            {
                MessageBox.Show(owner, "Layer8 won't delete " + string.Join("; ", refused) + ".\n\nOnly profiles not signed out of in " + Utility.Days(days)
                                + " (Layer8 Settings) can be deleted, and never one in use, Windows' own, the built-in Administrator, or on a server.",
                                Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return null;
            }
            string list = string.Join("\n", profiles.Take(10).Select(each => string.Format("{0} ({1}), last signed out {2:d}", each.User, each.Folder, each.LastSignOut.Value.ToLocalTime())));
            if (profiles.Count > 10) list += string.Format("\n...and {0} more", profiles.Count - 10);
            string question = string.Format("Delete {0} on {1}?\n\n{2}\n\nThe folder and everything in it are deleted for good: there's no recycle bin. Windows' own delete removes the profile's registry key with it.",
                profiles.Count == 1 ? "this profile" : "these " + profiles.Count + " profiles", host, list);
            if (MessageBox.Show(owner, question, Title, MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return null;
            HashSet<string> sids = new HashSet<string>(profiles.Select(each => each.Sid), StringComparer.OrdinalIgnoreCase);
            return () => DeleteSelected(host, sids, days);
        }

        /// <summary>The Profiles tab's Delete, after its question: the named profiles that still qualify, in one line for the status.</summary>
        internal static string DeleteSelected(string host, ICollection<string> approvedSids, int days)
        {
            ProfilePlan plan = Plan(host, days);
            if (plan.Error != null) return "Couldn't read the profiles again: " + plan.Error;
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            List<string> results = new List<string>();
            foreach (KeyValuePair<DeviceProfile, string> kept in plan.Kept.Where(each => approvedSids.Contains(each.Key.Sid)))
            {
                results.Add(kept.Key.User + " kept (" + kept.Value + " now)");
            }
            foreach (DeviceProfile profile in plan.Delete.Where(each => approvedSids.Contains(each.Sid)))
            {
                string refused = DeleteProfile(cimv2, host, profile);
                results.Add(profile.User + (refused == null ? " deleted" : " not deleted (" + refused + ")"));
            }
            return results.Count == 0 ? "None of them is there any more" : string.Join("; ", results);
        }

        /// <summary>
        /// Reads the plan on each device, Layer8 Settings' number at a time, with a small window that says how far it
        /// got and can be canceled. Null when canceled.
        /// </summary>
        internal static List<ProfilePlan> PlanAll(IWin32Window owner, IList<string> hosts, int days)
        {
            using (PlanProgress progress = new PlanProgress(hosts, days))
            {
                progress.ShowDialog(owner);
                return progress.Canceled ? null : progress.Plans;
            }
        }

        /// <summary>"Reading profiles: 3 of 8", with Cancel, while the plans are read in the background.</summary>
        private sealed class PlanProgress : Form
        {
            private readonly IList<string> hosts;
            private readonly int days;
            private readonly Label text;
            private readonly ProgressBar bar;
            // Not disposed: the background reads may still hold its token after the window closes.
            private readonly CancellationTokenSource cancel = new CancellationTokenSource();
            private int done;

            public PlanProgress(IList<string> hosts, int days)
            {
                this.hosts = hosts;
                this.days = days;
                AutoScaleDimensions = new SizeF(6F, 13F);
                AutoScaleMode = AutoScaleMode.Font;
                Text = "Free Up Space";
                ClientSize = new Size(360, 96);
                FormBorderStyle = FormBorderStyle.FixedDialog;
                StartPosition = FormStartPosition.CenterParent;
                MinimizeBox = MaximizeBox = false;
                ShowInTaskbar = false;
                ShowIcon = false;
                text = new Label { Location = new Point(12, 12), Size = new Size(336, 18), Text = "Reading the profiles on " + hosts.Count + " device(s)..." };
                bar = new ProgressBar { Location = new Point(12, 34), Size = new Size(336, 16), Maximum = Math.Max(1, hosts.Count) };
                Button stop = new Button { Text = "Cancel", Location = new Point(273, 62), Size = new Size(75, 23), DialogResult = DialogResult.Cancel };
                Controls.AddRange(new Control[] { text, bar, stop });
                CancelButton = stop;
                FormClosing += (s, e) => { if (Plans == null) { Canceled = true; cancel.Cancel(); } };
                Shown += (s, e) => Start();
            }

            public List<ProfilePlan> Plans { get; private set; }
            public bool Canceled { get; private set; }

            private void Start()
            {
                CancellationToken token = cancel.Token;
                ProfilePlan[] plans = new ProfilePlan[hosts.Count];
                int atOnce = Layer8Settings.DevicesAtOnce;
                Task.Run(() =>
                {
                    try
                    {
                        Parallel.For(0, hosts.Count, new ParallelOptions { MaxDegreeOfParallelism = atOnce, CancellationToken = token }, i =>
                        {
                            plans[i] = Plan(hosts[i], days);
                            int count = Interlocked.Increment(ref done);
                            OnUi(() => { bar.Value = Math.Min(bar.Maximum, count); text.Text = string.Format("Reading the profiles: {0} of {1}", count, hosts.Count); });
                        });
                        OnUi(() => { Plans = plans.ToList(); DialogResult = DialogResult.OK; });
                    }
                    catch (OperationCanceledException)
                    {
                    }
                });
            }

            private void OnUi(Action update)
            {
                try
                {
                    if (IsDisposed || !IsHandleCreated) return;
                    BeginInvoke(update);
                }
                catch (ObjectDisposedException) { }
                catch (InvalidOperationException) { }
            }
        }
    }

    /// <summary>
    /// What Free up space should do, ticked in one window: delete profiles not signed out of in a number of days
    /// (Layer8 Settings' number to start with), and clear the client cache. Nothing runs from here: the dashboard
    /// reads what each would delete and asks first.
    /// </summary>
    internal sealed class FreeUpSpaceDialog : Form
    {
        private readonly CheckBox profiles;
        private readonly NumericUpDown days;
        private readonly CheckBox cache;
        private readonly Button ok;

        public FreeUpSpaceDialog(int deviceCount)
        {
            AutoScaleDimensions = new SizeF(6F, 13F);
            AutoScaleMode = AutoScaleMode.Font;
            Text = "Free Up Space";
            ClientSize = new Size(420, 178);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            StartPosition = FormStartPosition.CenterParent;
            MinimizeBox = MaximizeBox = false;
            ShowInTaskbar = false;
            ShowIcon = false;

            Label intro = new Label
            {
                Location = new Point(12, 12),
                Size = new Size(396, 30),
                Text = string.Format("On the {0} shown. Next, Layer8 reads what this would delete on each one and asks before anything is deleted.",
                    deviceCount == 1 ? "device" : deviceCount.ToString("N0", CultureInfo.CurrentCulture) + " devices"),
            };
            profiles = new CheckBox { Location = new Point(14, 50), AutoSize = true, Checked = true, Text = "Delete user profiles not signed out of in (days):" };
            days = new NumericUpDown
            {
                Location = new Point(300, 48),
                Size = new Size(70, 20),
                Minimum = Layer8Settings.MinOldProfileDays,
                Maximum = Layer8Settings.MaxOldProfileDays,
                Value = Layer8Settings.OldProfileDays,
            };
            Label never = new Label
            {
                Location = new Point(32, 72),
                Size = new Size(376, 30),
                ForeColor = SystemColors.GrayText,
                Text = "Never: signed-in or loaded profiles, Windows' own, the built-in Administrator, one with no sign-out time, or servers.",
            };
            cache = new CheckBox { Location = new Point(14, 108), AutoSize = true, Text = "Clear the client cache (content in use, or kept on purpose, stays)" };
            ok = new Button { Text = "Next...", Location = new Point(252, 143), Size = new Size(75, 23), DialogResult = DialogResult.OK };
            Button cancelButton = new Button { Text = "Cancel", Location = new Point(333, 143), Size = new Size(75, 23), DialogResult = DialogResult.Cancel };
            Controls.AddRange(new Control[] { intro, profiles, days, never, cache, ok, cancelButton });
            AcceptButton = ok;
            CancelButton = cancelButton;
            profiles.CheckedChanged += (s, e) => { days.Enabled = profiles.Checked; ok.Enabled = profiles.Checked || cache.Checked; };
            cache.CheckedChanged += (s, e) => ok.Enabled = profiles.Checked || cache.Checked;
        }

        public bool DeleteProfiles => profiles.Checked;
        public int Days => (int)days.Value;
        public bool ClearCache => cache.Checked;
    }
}
