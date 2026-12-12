using Microsoft.Win32;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Xml.Linq;

namespace Layer8
{
    /// <summary>
    /// The settings on Layer8 Settings, kept per Windows user in HKCU\SOFTWARE\Layer8 (the key the log level
    /// already lives in). Every read goes to the registry, so a change applies to the next action without
    /// restarting the console. A missing or unreadable value gives the default; one out of range is clamped.
    /// </summary>
    public static class Layer8Settings
    {
        public const int DefaultDevicesAtOnce = 32;
        public const int MinDevicesAtOnce = 1;
        public const int MaxDevicesAtOnce = 256;

        public const int DefaultConfirmAbove = 100;
        public const int MinConfirmAbove = 0;
        public const int MaxConfirmAbove = 100000;

        public const bool DefaultCheckReachable = true;

        public const int DefaultReachableSeconds = 2;
        public const int MinReachableSeconds = 1;
        public const int MaxReachableSeconds = 30;

        public const int DefaultLowDiskGB = 10;
        public const int MinLowDiskGB = 1;
        public const int MaxLowDiskGB = 1000;

        public const int DefaultLongUptimeDays = 14;
        public const int MinLongUptimeDays = 1;
        public const int MaxLongUptimeDays = 365;

        public const int DefaultNotReportingDays = 7;
        public const int MinNotReportingDays = 1;
        public const int MaxNotReportingDays = 365;

        public const int DefaultBlueScreenDays = 14;
        public const int MinBlueScreenDays = 1;
        public const int MaxBlueScreenDays = 365;

        /// <summary>Two of ConfigMgr's default software update scan cycles (every 7 days): one late scan doesn't count.</summary>
        public const int DefaultNotScanningDays = 14;
        public const int MinNotScanningDays = 1;
        public const int MaxNotScanningDays = 365;

        /// <summary>Windows' own battery report calls a battery worn well before this; 60% is where most vendors replace one under warranty.</summary>
        public const int DefaultBatteryWornPercent = 60;
        public const int MinBatteryWornPercent = 10;
        public const int MaxBatteryWornPercent = 99;

        /// <summary>
        /// Free up space deletes profiles not signed out of in this many days. 30 at the least, so a holiday or a
        /// month's leave never costs anyone their profile.
        /// </summary>
        public const int DefaultOldProfileDays = 90;
        public const int MinOldProfileDays = 30;
        public const int MaxOldProfileDays = 3650;

        /// <summary>
        /// ConfigMgr's own default for the same question, twice over: AD System Discovery's "only computers that
        /// logged on in" filter and the Delete Aged Discovery Data task both start at 90 days (read on the lab's site).
        /// </summary>
        public const int DefaultADNotSeenDays = 90;
        public const int MinADNotSeenDays = 1;
        public const int MaxADNotSeenDays = 3650;

        /// <summary>Windows 11 24H2. A build alone, or a build and update revision ("26100.4652").</summary>
        public const string DefaultWindowsBuild = "26100";
        /// <summary>Windows 10's first release: nothing older reports a build this dashboard can compare.</summary>
        public const int MinWindowsBuild = 10240;

        private const string DevicesAtOnceValue = "DevicesAtOnce";
        private const string ConfirmAboveValue = "ConfirmAbove";
        private const string CheckReachableValue = "CheckReachable";
        private const string ReachableSecondsValue = "ReachableSeconds";
        private const string LowDiskGBValue = "LowDiskGB";
        private const string LongUptimeDaysValue = "LongUptimeDays";
        private const string NotReportingDaysValue = "NotReportingDays";
        private const string BlueScreenDaysValue = "BlueScreenDays";
        private const string NotScanningDaysValue = "NotScanningDays";
        private const string WindowsBuildValue = "WindowsBuild";
        private const string BatteryWornPercentValue = "BatteryWornPercent";
        private const string OldProfileDaysValue = "OldProfileDays";
        private const string ADNotSeenDaysValue = "ADNotSeenDays";
        private const string ADMoveToValue = "ADMoveTo";
        private const string ReportServerUrlValue = "ReportServerUrl";

        /// <summary>How many devices an action on many devices contacts at the same time.</summary>
        public static int DevicesAtOnce
        {
            get { return ReadInt(DevicesAtOnceValue, DefaultDevicesAtOnce, MinDevicesAtOnce, MaxDevicesAtOnce); }
            set { WriteInt(DevicesAtOnceValue, Clamp(value, MinDevicesAtOnce, MaxDevicesAtOnce)); }
        }

        /// <summary>
        /// Ask before an action runs on more devices than this (0 = never ask). Machine Policy on All Systems is
        /// one click; this makes a fleet-wide run a deliberate choice.
        /// </summary>
        public static int ConfirmAbove
        {
            get { return ReadInt(ConfirmAboveValue, DefaultConfirmAbove, MinConfirmAbove, MaxConfirmAbove); }
            set { WriteInt(ConfirmAboveValue, Clamp(value, MinConfirmAbove, MaxConfirmAbove)); }
        }

        /// <summary>
        /// Before connecting to a device, check that it answers on port 135 (WMI) or 445 (file sharing). A device
        /// that answers on neither is listed as offline within a couple of seconds, instead of holding one of the
        /// slots for the 20 seconds or more a WMI connection takes to give up.
        /// </summary>
        public static bool CheckReachable
        {
            get { return ReadInt(CheckReachableValue, DefaultCheckReachable ? 1 : 0, 0, 1) == 1; }
            set { WriteInt(CheckReachableValue, value ? 1 : 0); }
        }

        /// <summary>How long the offline check waits for a device to answer.</summary>
        public static int ReachableSeconds
        {
            get { return ReadInt(ReachableSecondsValue, DefaultReachableSeconds, MinReachableSeconds, MaxReachableSeconds); }
            set { WriteInt(ReachableSecondsValue, Clamp(value, MinReachableSeconds, MaxReachableSeconds)); }
        }

        /// <summary>Health Dashboard: a device with less free space than this on C: (in GB) counts as low on disk.</summary>
        public static int LowDiskGB
        {
            get { return ReadInt(LowDiskGBValue, DefaultLowDiskGB, MinLowDiskGB, MaxLowDiskGB); }
            set { WriteInt(LowDiskGBValue, Clamp(value, MinLowDiskGB, MaxLowDiskGB)); }
        }

        /// <summary>Health Dashboard: a device up this many days or more without a restart counts as up too long.</summary>
        public static int LongUptimeDays
        {
            get { return ReadInt(LongUptimeDaysValue, DefaultLongUptimeDays, MinLongUptimeDays, MaxLongUptimeDays); }
            set { WriteInt(LongUptimeDaysValue, Clamp(value, MinLongUptimeDays, MaxLongUptimeDays)); }
        }

        /// <summary>
        /// Health Dashboard: a client the site hasn't had a policy request from in this many days counts as not
        /// reporting. Seven matches ConfigMgr's own default for client activity.
        /// </summary>
        public static int NotReportingDays
        {
            get { return ReadInt(NotReportingDaysValue, DefaultNotReportingDays, MinNotReportingDays, MaxNotReportingDays); }
            set { WriteInt(NotReportingDaysValue, Clamp(value, MinNotReportingDays, MaxNotReportingDays)); }
        }

        /// <summary>Health Dashboard: a crash dump written in this many days counts as a recent blue screen.</summary>
        public static int BlueScreenDays
        {
            get { return ReadInt(BlueScreenDaysValue, DefaultBlueScreenDays, MinBlueScreenDays, MaxBlueScreenDays); }
            set { WriteInt(BlueScreenDaysValue, Clamp(value, MinBlueScreenDays, MaxBlueScreenDays)); }
        }

        /// <summary>Health Dashboard: a client whose last software update scan finished this many days ago or more counts as not scanning.</summary>
        public static int NotScanningDays
        {
            get { return ReadInt(NotScanningDaysValue, DefaultNotScanningDays, MinNotScanningDays, MaxNotScanningDays); }
            set { WriteInt(NotScanningDaysValue, Clamp(value, MinNotScanningDays, MaxNotScanningDays)); }
        }

        /// <summary>Health Dashboard: a battery that holds less than this share (%) of the charge it was built to hold counts as worn.</summary>
        public static int BatteryWornPercent
        {
            get { return ReadInt(BatteryWornPercentValue, DefaultBatteryWornPercent, MinBatteryWornPercent, MaxBatteryWornPercent); }
            set { WriteInt(BatteryWornPercentValue, Clamp(value, MinBatteryWornPercent, MaxBatteryWornPercent)); }
        }

        /// <summary>Health Dashboard's Free up space: the days a profile goes unused (since its last sign-out) before it can be deleted.</summary>
        public static int OldProfileDays
        {
            get { return ReadInt(OldProfileDaysValue, DefaultOldProfileDays, MinOldProfileDays, MaxOldProfileDays); }
            set { WriteInt(OldProfileDaysValue, Clamp(value, MinOldProfileDays, MaxOldProfileDays)); }
        }

        /// <summary>
        /// AD Cleanup Report: a computer AD hasn't seen in this many days or more (by its last logon or password
        /// change) counts as unused there, and a client the site hasn't heard from in as long counts as silent.
        /// </summary>
        public static int ADNotSeenDays
        {
            get { return ReadInt(ADNotSeenDaysValue, DefaultADNotSeenDays, MinADNotSeenDays, MaxADNotSeenDays); }
            set { WriteInt(ADNotSeenDaysValue, Clamp(value, MinADNotSeenDays, MaxADNotSeenDays)); }
        }

        /// <summary>
        /// AD Cleanup Report: the OU (a distinguished name) its Move to OU offers first: the last one a move used, or
        /// one typed on the settings page. Null when there's none. Only a starting point: every move asks.
        /// </summary>
        public static string ADMoveTo
        {
            get
            {
                string text = (ReadValue(ADMoveToValue) as string)?.Trim();
                return string.IsNullOrEmpty(text) ? null : text;
            }
            set
            {
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(Layer8Log.RegistryKeyPath))
                {
                    if (string.IsNullOrWhiteSpace(value)) key.DeleteValue(ADMoveToValue, false);
                    else key.SetValue(ADMoveToValue, value.Trim(), RegistryValueKind.String);
                }
            }
        }

        /// <summary>
        /// Layer8 > Reports: the report server to open the Layer8 reports on (http://cm01/ReportServer). Null, the
        /// default, means the site's own reporting services point. Only an http or https address is kept.
        /// </summary>
        public static string ReportServerUrl
        {
            get
            {
                string text = (ReadValue(ReportServerUrlValue) as string)?.Trim();
                return IsReportServerUrl(text) ? text.TrimEnd('/') : null;
            }
            set
            {
                if (!string.IsNullOrWhiteSpace(value) && !IsReportServerUrl(value.Trim())) throw new ArgumentException("Not an http or https address: " + value, nameof(value));
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(Layer8Log.RegistryKeyPath))
                {
                    if (string.IsNullOrWhiteSpace(value)) key.DeleteValue(ReportServerUrlValue, false);
                    else key.SetValue(ReportServerUrlValue, value.Trim().TrimEnd('/'), RegistryValueKind.String);
                }
            }
        }

        /// <summary>An absolute http or https address with a host, and nothing after it (no ?query or #part).</summary>
        public static bool IsReportServerUrl(string text)
        {
            if (string.IsNullOrWhiteSpace(text)) return false;
            return Uri.TryCreate(text.Trim(), UriKind.Absolute, out Uri uri)
                && (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps)
                && !string.IsNullOrEmpty(uri.Host) && string.IsNullOrEmpty(uri.Query) && string.IsNullOrEmpty(uri.Fragment);
        }

        /// <summary>
        /// Health Dashboard: a workstation on a Windows build older than this counts as behind. Written the way
        /// winver shows it: a build ("26100") or a build and update revision ("26100.4652"). One that doesn't read
        /// as a build gives the default.
        /// </summary>
        public static string WindowsBuild
        {
            get
            {
                string text = ReadValue(WindowsBuildValue) as string;
                return TryParseWindowsBuild(text, out _) ? text.Trim() : DefaultWindowsBuild;
            }
            set
            {
                if (!TryParseWindowsBuild(value, out _)) throw new ArgumentException("Not a Windows build: " + value, nameof(value));
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(Layer8Log.RegistryKeyPath))
                {
                    key.SetValue(WindowsBuildValue, value.Trim(), RegistryValueKind.String);
                }
            }
        }

        /// <summary>
        /// Reads "26100" or "26100.4652" as a build and update revision (26100.0 for a build alone), so builds
        /// compare in order. False for anything else, or a build older than Windows 10's first.
        /// </summary>
        public static bool TryParseWindowsBuild(string text, out Version build)
        {
            build = null;
            Match match = Regex.Match(text ?? string.Empty, @"^\s*(\d{5})(?:\.(\d{1,6}))?\s*$");
            if (!match.Success) return false;
            int number = int.Parse(match.Groups[1].Value, CultureInfo.InvariantCulture);
            if (number < MinWindowsBuild) return false;
            int revision = match.Groups[2].Success ? int.Parse(match.Groups[2].Value, CultureInfo.InvariantCulture) : 0;
            build = new Version(number, revision);
            return true;
        }

        /// <summary>The log level. Layer8Log reads the same value and picks a change up within a few seconds.</summary>
        public static LogLevel LogLevel
        {
            get { return Layer8Log.Level; }
            set
            {
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(Layer8Log.RegistryKeyPath))
                {
                    key.SetValue(Layer8Log.RegistryValueName, value.ToString(), RegistryValueKind.String);
                }
            }
        }

        /// <summary>
        /// Every setting on Layer8 Settings that a settings file carries (Share your settings, 1.4.0), by the name it has
        /// in the registry: read as text, and written through the property, so a value from a file is checked and
        /// clamped exactly like one typed on the page. The log level stays each admin's own, and nothing secret is here.
        /// </summary>
        private static readonly KeyValuePair<string, Func<string>>[] Shared =
        {
            Pair(DevicesAtOnceValue, () => DevicesAtOnce.ToString(CultureInfo.InvariantCulture)),
            Pair(ConfirmAboveValue, () => ConfirmAbove.ToString(CultureInfo.InvariantCulture)),
            Pair(CheckReachableValue, () => CheckReachable ? "1" : "0"),
            Pair(ReachableSecondsValue, () => ReachableSeconds.ToString(CultureInfo.InvariantCulture)),
            Pair(LowDiskGBValue, () => LowDiskGB.ToString(CultureInfo.InvariantCulture)),
            Pair(LongUptimeDaysValue, () => LongUptimeDays.ToString(CultureInfo.InvariantCulture)),
            Pair(NotReportingDaysValue, () => NotReportingDays.ToString(CultureInfo.InvariantCulture)),
            Pair(BlueScreenDaysValue, () => BlueScreenDays.ToString(CultureInfo.InvariantCulture)),
            Pair(NotScanningDaysValue, () => NotScanningDays.ToString(CultureInfo.InvariantCulture)),
            Pair(WindowsBuildValue, () => WindowsBuild),
            Pair(BatteryWornPercentValue, () => BatteryWornPercent.ToString(CultureInfo.InvariantCulture)),
            Pair(OldProfileDaysValue, () => OldProfileDays.ToString(CultureInfo.InvariantCulture)),
            Pair(ADNotSeenDaysValue, () => ADNotSeenDays.ToString(CultureInfo.InvariantCulture)),
            Pair(ADMoveToValue, () => ADMoveTo ?? string.Empty),
            Pair(ReportServerUrlValue, () => ReportServerUrl ?? string.Empty),
        };

        private static KeyValuePair<string, Func<string>> Pair(string name, Func<string> read) => new KeyValuePair<string, Func<string>>(name, read);

        /// <summary>The root element of a settings file.</summary>
        public const string FileElement = "Layer8Settings";

        /// <summary>Writes every shared setting, as it is now, to an XML file another admin can import.</summary>
        public static void Export(string path)
        {
            XElement root = new XElement(FileElement, new XAttribute("version", 1),
                Shared.Select(each => new XElement("Setting", new XAttribute("name", each.Key), each.Value())));
            new XDocument(new XDeclaration("1.0", "utf-8", null), root).Save(path);
        }

        /// <summary>
        /// Reads a settings file and saves each setting in it that Layer8 knows. A value out of range is clamped as the
        /// page clamps it, and one that can't be read (not a number, not a Windows build) is left as it was. Returns
        /// one line for each setting: what changed, what stayed and why, and names in the file Layer8 doesn't know.
        /// Throws when the file isn't a Layer8 settings file. DTDs are refused (Utility.LoadXml).
        /// </summary>
        public static List<string> Import(string path)
        {
            XElement root = Utility.LoadXml(path);
            if (root.Name.LocalName != FileElement) throw new InvalidDataException(path + " isn't a Layer8 settings file (it has no " + FileElement + ").");
            List<string> lines = new List<string>();
            foreach (XElement setting in root.Elements("Setting"))
            {
                string name = (string)setting.Attribute("name") ?? string.Empty;
                string text = ((string)setting ?? string.Empty).Trim();
                KeyValuePair<string, Func<string>> known = Shared.FirstOrDefault(each => string.Equals(each.Key, name, StringComparison.OrdinalIgnoreCase));
                if (known.Key == null)
                {
                    lines.Add(name + ": not a setting this version of Layer8 knows, left out");
                    continue;
                }
                string before = known.Value();
                string problem = Apply(known.Key, text);
                string after = known.Value();
                if (problem != null) lines.Add(known.Key + ": " + problem + ", kept " + Shown(before));
                else if (before == after) lines.Add(known.Key + ": already " + Shown(after));
                else lines.Add(known.Key + ": " + Shown(before) + " to " + Shown(after) + (after != text ? " (the file has " + Shown(text) + ", out of range)" : string.Empty));
            }
            if (lines.Count == 0) lines.Add("The file has no settings in it");
            return lines;
        }

        private static string Shown(string value) => string.IsNullOrEmpty(value) ? "(none)" : value;

        /// <summary>Saves one setting from a file's text through its property. Null when saved, or why it wasn't.</summary>
        private static string Apply(string name, string text)
        {
            switch (name)
            {
                case WindowsBuildValue:
                    if (!TryParseWindowsBuild(text, out _)) return "\"" + text + "\" isn't a Windows build";
                    WindowsBuild = text;
                    return null;
                case ADMoveToValue:
                    ADMoveTo = text;
                    return null;
                case ReportServerUrlValue:
                    if (text.Length > 0 && !IsReportServerUrl(text)) return "\"" + text + "\" isn't an http or https address";
                    ReportServerUrl = text;
                    return null;
            }
            if (!int.TryParse(text, NumberStyles.Integer, CultureInfo.InvariantCulture, out int number)) return "\"" + text + "\" isn't a whole number";
            switch (name)
            {
                case DevicesAtOnceValue: DevicesAtOnce = number; break;
                case ConfirmAboveValue: ConfirmAbove = number; break;
                case CheckReachableValue:
                    if (number != 0 && number != 1) return "\"" + text + "\" isn't 0 or 1";
                    CheckReachable = number == 1;
                    break;
                case ReachableSecondsValue: ReachableSeconds = number; break;
                case LowDiskGBValue: LowDiskGB = number; break;
                case LongUptimeDaysValue: LongUptimeDays = number; break;
                case NotReportingDaysValue: NotReportingDays = number; break;
                case BlueScreenDaysValue: BlueScreenDays = number; break;
                case NotScanningDaysValue: NotScanningDays = number; break;
                case BatteryWornPercentValue: BatteryWornPercent = number; break;
                case OldProfileDaysValue: OldProfileDays = number; break;
                case ADNotSeenDaysValue: ADNotSeenDays = number; break;
                default: return "not saved";
            }
            return null;
        }

        /// <summary>A value in the settings key, or null if it's missing or the key can't be read.</summary>
        private static object ReadValue(string name)
        {
            try
            {
                using (RegistryKey key = Registry.CurrentUser.OpenSubKey(Layer8Log.RegistryKeyPath))
                {
                    return key?.GetValue(name);
                }
            }
            catch (Exception)
            {
                // No access to the key: use the default.
                return null;
            }
        }

        private static int ReadInt(string name, int fallback, int min, int max)
        {
            object value = ReadValue(name);

            int number;
            if (value is int dword)
            {
                number = dword;
            }
            else if (!(value is string text) || !int.TryParse(text.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out number))
            {
                return fallback;
            }
            return Clamp(number, min, max);
        }

        private static void WriteInt(string name, int value)
        {
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(Layer8Log.RegistryKeyPath))
            {
                key.SetValue(name, value, RegistryValueKind.DWord);
            }
        }

        private static int Clamp(int value, int min, int max)
        {
            return Math.Max(min, Math.Min(max, value));
        }
    }
}
