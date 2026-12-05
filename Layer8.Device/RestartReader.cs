using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Management;
using System.Runtime.InteropServices;
using System.Threading;

namespace Layer8.Device
{
    /// <summary>The ConfigMgr client's own restart state (DetermineIfRebootPending, and its RebootData key).</summary>
    internal sealed class ConfigMgrRestart
    {
        public bool Hard;
        /// <summary>The final countdown is running (InGracePeriod).</summary>
        public bool InGracePeriod;
        /// <summary>When the client restarts the device on its own, on the device's clock; null for no deadline.</summary>
        public DateTime? Deadline;
        /// <summary>The deadline from RebootData's RebootBy, on the device's clock (null when it isn't there or is 0).</summary>
        public DateTime? RebootBy;
        /// <summary>The deadline from DetermineIfRebootPending's RebootDeadline, read as the device's clock (1.4.0).</summary>
        public DateTime? WmiDeadline;
    }

    /// <summary>One device's answer to Check Pending Restart.</summary>
    internal sealed class RestartAnswer
    {
        /// <summary>Null when the site doesn't know.</summary>
        public bool? Pending;
        /// <summary>Every source that says so, in plain words ("ConfigMgr", "Windows Update", "Pending file renames (3)").</summary>
        public readonly List<string> Reasons = new List<string>();
        /// <summary>ConfigMgr's state; null when the client isn't waiting on a restart, or for the site's answer.</summary>
        public ConfigMgrRestart ConfigMgr;
        /// <summary>The updates and apps the client says are waiting on the restart.</summary>
        public readonly List<string> WaitingOn = new List<string>();
        public TimeSpan? Uptime;
        /// <summary>Null when not read (the site's answer).</summary>
        public List<string> SignedIn;
        /// <summary>The next maintenance window a restart can happen in; null when not read.</summary>
        public string NextWindow;
        /// <summary>"Device" or "Site".</summary>
        public string Source = RestartReader.DeviceSource;
        /// <summary>The site's answer only: when the site last heard from the device, local time.</summary>
        public DateTime? AsOf;
        /// <summary>The site's answer only: why the device couldn't be read.</summary>
        public string Offline;
        /// <summary>What couldn't be read.</summary>
        public readonly List<string> Notes = new List<string>();
    }

    /// <summary>
    /// Check Pending Restart: whether a device is waiting on a restart, every reason, what's waiting, when ConfigMgr
    /// restarts it, and what's in the way. Read-only: it restarts nothing and writes nothing. An offline device gets the
    /// site's last-known flags (SMS_CombinedDeviceResources.ClientState, the console's own Pending Restart column).
    /// </summary>
    internal static class RestartReader
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(RestartReader));

        internal const string DeviceSource = "Device";
        internal const string SiteSource = "Site";
        private const uint HKEY_LOCAL_MACHINE = 0x80000002;
        private const int RpcServerUnavailable = unchecked((int)0x800706BA);

        private const string RebootDataKey = @"SOFTWARE\Microsoft\SMS\Mobile Client\Reboot Management\RebootData";
        private const string TimeZoneKey = @"SYSTEM\CurrentControlSet\Control\TimeZoneInformation";
        private const string ServicingKey = @"SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing";
        private const string WindowsUpdateKey = @"SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update";
        private const string SessionManagerKey = @"SYSTEM\CurrentControlSet\Control\Session Manager";
        private const string NetlogonKey = @"SYSTEM\CurrentControlSet\Services\Netlogon";

        // The client's evaluation states that wait on a restart (CCM_SoftwareUpdate and CCM_Application share them):
        // 8 pending soft restart, 9 pending hard restart, 10 waiting for restart.
        private static readonly int[] RestartStates = { 8, 9, 10 };

        /// <summary>
        /// One device's answer: from the device when it answers, from the site's record when it's offline, never mixed.
        /// With quickCheckMs above 0 the quick offline check (Layer8 Settings) runs first. A record without a ResourceID
        /// (0) has no site answer to fall back on.
        /// </summary>
        internal static RestartAnswer Read(string host, ConnectionManagerBase connection, int resourceId, int quickCheckMs = 0)
        {
            try
            {
                if (quickCheckMs > 0) ClientActions.EnsureReachable(host, quickCheckMs);
                return ReadDevice(host);
            }
            catch (DeviceOfflineException offline) when (connection != null && resourceId > 0)
            {
                return FromSite(host, connection, resourceId, offline.Message);
            }
            catch (COMException rpc) when (rpc.ErrorCode == RpcServerUnavailable && connection != null && resourceId > 0 && !ClientActions.AnswersAtAll(host))
            {
                // With the quick check off, an offline device ends here: the same words the progress window uses.
                return FromSite(host, connection, resourceId, "Offline, or its firewall blocks WMI (RPC server unavailable)");
            }
        }

        private static RestartAnswer FromSite(string host, ConnectionManagerBase connection, int resourceId, string offline)
        {
            log.InfoFormat("Check pending restart on {0}: {1}; the site's record answers instead", host, offline);
            RestartAnswer site = ReadSite(connection, resourceId);
            site.Offline = offline;
            return site;
        }

        /// <summary>
        /// What the device says. ConfigMgr's own answer comes first and isn't caught, so a device without a client says
        /// "No ConfigMgr client found" and a stopped client service says so (DeviceProgressDialog.DescribeFailure), as
        /// before. The rest is context: a read that fails is noted and the answer still comes back.
        /// </summary>
        internal static RestartAnswer ReadDevice(string host)
        {
            Utility.ComputerName(host);
            RestartAnswer answer = new RestartAnswer();
            ManagementScope clientSdk = Utility.GetWMIScope(host, @"ccm\ClientSDK");
            ManagementScope registry = Utility.GetWMIScope(host, "default");

            answer.ConfigMgr = ReadConfigMgr(clientSdk, registry);
            if (answer.ConfigMgr != null) answer.Reasons.Add("ConfigMgr");
            answer.Reasons.AddRange(WindowsReasons(registry, true));
            answer.Pending = answer.Reasons.Count > 0;

            ManagementScope cimv2 = null;
            Context(answer, host, "uptime and sign-ins", () =>
            {
                cimv2 = Utility.GetWMIScope(host, "cimv2");
                // The boot time first, as the dashboard does: the uptime counter took 43 s the first time on the site server.
                answer.Uptime = ClientActions.Uptime(cimv2, counterFirst: false);
                answer.SignedIn = ClientActions.SignedInUsers(cimv2);
            });
            if (answer.Pending == true)
            {
                Context(answer, host, "updates waiting", () => answer.WaitingOn.AddRange(WaitingUpdates(clientSdk)));
                Context(answer, host, "apps waiting", () => answer.WaitingOn.AddRange(WaitingApps(clientSdk)));
                Context(answer, host, "maintenance windows", () => answer.NextWindow = NextWindow(clientSdk, cimv2 ?? Utility.GetWMIScope(host, "cimv2")));
            }
            return answer;
        }

        private static void Context(RestartAnswer answer, string host, string what, Action read)
        {
            try
            {
                read();
            }
            catch (Exception ex) when (ex is ManagementException || ex is COMException || ex is UnauthorizedAccessException || ex is InvalidOperationException)
            {
                log.InfoFormat("Check pending restart on {0}: couldn't read the {1}: {2}", host, what, ex.Message);
                answer.Notes.Add(what);
            }
        }

        /// <summary>
        /// The client's restart state, or null when it isn't waiting on one. The deadline comes from RebootData's RebootBy
        /// when it's there, and from DetermineIfRebootPending's RebootDeadline otherwise (registry null: WMI only).
        /// </summary>
        internal static ConfigMgrRestart ReadConfigMgr(ManagementScope clientSdk, ManagementScope registry)
        {
            using (ManagementClass utilities = new ManagementClass(clientSdk, new ManagementPath("CCM_ClientUtilities"), null))
            using (ManagementBaseObject outParams = utilities.InvokeMethod("DetermineIfRebootPending", null, null))
            {
                if (!ClientActions.IsTrue(outParams["RebootPending"]) && !ClientActions.IsTrue(outParams["IsHardRebootPending"])) return null;
                ConfigMgrRestart restart = new ConfigMgrRestart
                {
                    Hard = ClientActions.IsTrue(outParams["IsHardRebootPending"]),
                    InGracePeriod = ClientActions.IsTrue(Optional(outParams, "InGracePeriod")),
                    // Marked +000 but read on the device's clock (1.4.0's guess). Kept as the fallback, and logged next to
                    // RebootBy below so the two can be compared.
                    WmiDeadline = PatchReader.DeviceClock(outParams["RebootDeadline"]),
                };
                string host = clientSdk.Path.Server;
                if (registry != null)
                {
                    try
                    {
                        restart.RebootBy = RebootBy(registry, host, outParams["RebootDeadline"] as string, restart.WmiDeadline);
                    }
                    catch (Exception ex) when (ex is ManagementException || ex is COMException || ex is UnauthorizedAccessException)
                    {
                        log.InfoFormat("Restart deadline on {0}: couldn't read RebootData: {1}", host, ex.Message);
                    }
                }
                restart.Deadline = restart.RebootBy ?? restart.WmiDeadline;
                return restart;
            }
        }

        /// <summary>An output the client may not have (older clients): null when it isn't there.</summary>
        private static object Optional(ManagementBaseObject outParams, string name)
        {
            foreach (PropertyData property in outParams.Properties)
                if (string.Equals(property.Name, name, StringComparison.OrdinalIgnoreCase)) return property.Value;
            return null;
        }

        /// <summary>
        /// RebootData's RebootBy on the device's clock. RebootBy is a Unix time (seconds since 1970): with RebootValueInUTC
        /// 1 it's UTC, and goes onto the device's clock through its ActiveTimeBias (UTC = local + bias); without, its digits
        /// are already the device's clock. 0 is no deadline; -1 is "now, with the grace period". Null for none.
        /// </summary>
        private static DateTime? RebootBy(ManagementScope registry, string host, string wmiRaw, DateTime? wmiDeadline)
        {
            long? rebootBy = RegistryNumber(registry, RebootDataKey, "RebootBy");
            long? inUtc = RegistryNumber(registry, RebootDataKey, "RebootValueInUTC");
            long? bias = RegistryNumber(registry, TimeZoneKey, "ActiveTimeBias");
            DateTime? deadline = RebootByClock(rebootBy, inUtc, bias);
            // Every time, so a test run settles which of the two is right (the 1.4.0 "+000" question).
            log.InfoFormat("Restart deadline on {0}: RebootBy {1}, RebootValueInUTC {2}, ActiveTimeBias {3} -> {4}; RebootDeadline '{5}' -> {6}",
                host, rebootBy?.ToString(CultureInfo.InvariantCulture) ?? "none", inUtc?.ToString(CultureInfo.InvariantCulture) ?? "none",
                bias?.ToString(CultureInfo.InvariantCulture) ?? "none", deadline?.ToString("s", CultureInfo.InvariantCulture) ?? "none",
                wmiRaw ?? string.Empty, wmiDeadline?.ToString("s", CultureInfo.InvariantCulture) ?? "none");
            return deadline;
        }

        /// <summary>The rule above, on plain numbers, so the Library checks can make values up.</summary>
        internal static DateTime? RebootByClock(long? rebootBy, long? inUtc, long? bias)
        {
            if (!rebootBy.HasValue || rebootBy.Value <= 0 || rebootBy.Value > 253402300799) return null;
            DateTime stamp = DateTimeOffset.FromUnixTimeSeconds(rebootBy.Value).DateTime;   // unspecified kind
            if (inUtc != 1) return stamp.Year >= 2000 ? stamp : (DateTime?)null;
            if (!bias.HasValue) return null;
            // ActiveTimeBias is a DWORD holding a signed number of minutes: east of UTC it's negative.
            int minutes = unchecked((int)(uint)bias.Value);
            DateTime clock = stamp.AddMinutes(-minutes);
            return clock.Year >= 2000 ? clock : (DateTime?)null;
        }

        /// <summary>The ConfigMgr reason in the words the dashboard and Why Isn't It Patched? use.</summary>
        internal static string ConfigMgrText(ConfigMgrRestart restart)
        {
            if (restart == null) return null;
            string reason = restart.Hard ? "ConfigMgr (hard restart)" : "ConfigMgr";
            if (restart.Deadline.HasValue) reason += ", deadline " + restart.Deadline.Value.ToString("g");
            return reason;
        }

        /// <summary>
        /// Windows' own restart flags, read through WMI's registry provider (root\default) in the 64-bit view. The first
        /// two ("Windows servicing", "Windows Update") are the dashboard's; everything adds pending file renames, a
        /// computer rename and a domain join, which Check Pending Restart shows and the dashboard's tile doesn't count.
        /// </summary>
        internal static List<string> WindowsReasons(ManagementScope registryScope, bool everything)
        {
            List<string> reasons = new List<string>();
            using (ManagementClass registry = new ManagementClass(registryScope, new ManagementPath("StdRegProv"), null))
            {
                List<string> servicing = SubKeys(registry, ServicingKey);
                if (Has(servicing, "RebootPending") || (everything && (Has(servicing, "RebootInProgress") || Has(servicing, "PackagesPending"))))
                    reasons.Add("Windows servicing");
                if (Has(SubKeys(registry, WindowsUpdateKey), "RebootRequired"))
                    reasons.Add("Windows Update");
                if (!everything) return reasons;

                int renames = FileRenames(registry, "PendingFileRenameOperations") + FileRenames(registry, "PendingFileRenameOperations2");
                if (renames > 0) reasons.Add(string.Format(CultureInfo.CurrentCulture, "Pending file renames ({0})", renames));

                string active = StringValue(registry, @"SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName", "ComputerName");
                string next = StringValue(registry, @"SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName", "ComputerName");
                if (!string.IsNullOrEmpty(active) && !string.IsNullOrEmpty(next) && !string.Equals(active, next, StringComparison.OrdinalIgnoreCase))
                    reasons.Add(string.Format(CultureInfo.CurrentCulture, "Computer rename ({0} to {1})", active, next));

                List<string> netlogon = SubKeys(registry, NetlogonKey);
                if (Has(netlogon, "JoinDomain") || Has(netlogon, "AvoidSpnSet")) reasons.Add("Domain join");
            }
            return reasons;
        }

        /// <summary>The updates waiting on a restart, as KB numbers.</summary>
        private static List<string> WaitingUpdates(ManagementScope clientSdk)
        {
            List<string> waiting = new List<string>();
            foreach (ManagementObject update in Utility.SearchWMIToList(clientSdk, "SELECT ArticleID, Name, EvaluationState FROM CCM_SoftwareUpdate"))
            {
                using (update)
                {
                    if (!RestartStates.Contains(Number(update["EvaluationState"]))) continue;
                    string key = ClientActions.UpdateKey(update["ArticleID"] as string, update["Name"] as string);
                    if (!waiting.Contains(key, StringComparer.OrdinalIgnoreCase)) waiting.Add(key);
                }
            }
            return waiting;
        }

        /// <summary>
        /// The apps waiting on a restart, by name. Every app is read and filtered here: CCM_Application's provider doesn't
        /// take every WHERE clause.
        /// </summary>
        private static List<string> WaitingApps(ManagementScope clientSdk)
        {
            List<string> waiting = new List<string>();
            foreach (ManagementObject app in Utility.SearchWMIToList(clientSdk, "SELECT Name, EvaluationState FROM CCM_Application"))
            {
                using (app)
                {
                    if (!RestartStates.Contains(Number(app["EvaluationState"]))) continue;
                    string name = (app["Name"] as string)?.Trim();
                    if (!string.IsNullOrEmpty(name) && !waiting.Contains(name, StringComparer.OrdinalIgnoreCase)) waiting.Add(name);
                }
            }
            return waiting;
        }

        /// <summary>
        /// The next maintenance window a restart can happen in: All deployments (1), Restart (3) and Software updates (4)
        /// windows, on the device's clock. Type 6 is Software Center's business hours, not an admin's window.
        /// </summary>
        private static string NextWindow(ManagementScope clientSdk, ManagementScope cimv2)
        {
            DateTime now;
            using (ManagementObject os = Utility.GetFirstWMIInstance(cimv2, "SELECT LocalDateTime FROM Win32_OperatingSystem"))
            {
                now = PatchReader.DeviceClock(os?["LocalDateTime"]) ?? DateTime.Now;
            }
            List<KeyValuePair<DateTime, DateTime>> windows = new List<KeyValuePair<DateTime, DateTime>>();
            foreach (ManagementObject window in Utility.SearchWMIToList(clientSdk, "SELECT Type, StartTime, EndTime FROM CCM_ServiceWindow"))
            {
                using (window)
                {
                    int type = Number(window["Type"]);
                    DateTime? start = PatchReader.DeviceClock(window["StartTime"]), end = PatchReader.DeviceClock(window["EndTime"]);
                    if ((type == 1 || type == 3 || type == 4) && start.HasValue && end.HasValue && end.Value > start.Value)
                        windows.Add(new KeyValuePair<DateTime, DateTime>(start.Value, end.Value));
                }
            }
            return WindowText(windows, now);
        }

        /// <summary>The Next window column's words for a device's windows and its clock.</summary>
        internal static string WindowText(IList<KeyValuePair<DateTime, DateTime>> windows, DateTime now)
        {
            if (windows.Count == 0) return "Any time (no maintenance windows)";
            KeyValuePair<DateTime, DateTime> open = windows.Where(w => w.Key <= now && w.Value > now).OrderByDescending(w => w.Value).FirstOrDefault();
            if (open.Value > now) return "Open now, until " + open.Value.ToString("g");
            KeyValuePair<DateTime, DateTime> next = windows.Where(w => w.Key > now).OrderBy(w => w.Key).FirstOrDefault();
            return next.Key > now ? next.Key.ToString("g") : "None ahead";
        }

        /// <summary>
        /// The site's last-known answer: ClientState from SMS_CombinedDeviceResources, as of the last time the site heard
        /// from the device. It doesn't know a deadline, what's waiting, who's signed in or the uptime.
        /// </summary>
        internal static RestartAnswer ReadSite(ConnectionManagerBase connection, int resourceId)
        {
            Dictionary<int, SiteContact> contact = HealthCheck.ReadSiteContact(connection, new[] { resourceId }, Layer8Settings.NotReportingDays, CancellationToken.None);
            contact.TryGetValue(resourceId, out SiteContact site);
            return SiteAnswer(site);
        }

        /// <summary>The site's answer from its record (null for none), so the Library checks can make records up.</summary>
        internal static RestartAnswer SiteAnswer(SiteContact site)
        {
            RestartAnswer answer = new RestartAnswer { Source = SiteSource };
            if (site == null)
            {
                answer.Notes.Add("the site has no record of it");
                return answer;
            }
            answer.AsOf = site.LastSeen?.ToLocalTime();
            if (!site.RestartFlags.HasValue)
            {
                answer.Notes.Add("the site doesn't know");
                return answer;
            }
            answer.Pending = site.RestartFlags.Value != 0;
            if (answer.Pending == true) answer.Reasons.AddRange(HealthCheck.RestartText(site.RestartFlags.Value).Split(new[] { "; " }, StringSplitOptions.None));
            return answer;
        }

        /// <summary>One device's answer as columns that sort and export like Quick Status's.</summary>
        internal static DeviceColumns Columns(RestartAnswer answer)
        {
            bool site = answer.Source == SiteSource;
            ConfigMgrRestart configMgr = answer.ConfigMgr;
            DeviceColumns columns = new DeviceColumns { Status = site ? answer.Offline ?? "Offline" : "Online" };
            // Pending file renames on their own are often an installer's leftovers (DEV01 had 9,155 on Dec 5, with nothing
            // else waiting), so they don't make a plain Yes, as they don't count on the dashboard.
            bool renamesOnly = answer.Pending == true && answer.Reasons.TrueForAll(r => r.StartsWith("Pending file renames", StringComparison.Ordinal));
            string pending = answer.Pending == null ? "Unknown" : answer.Pending == false ? "No" : renamesOnly ? "File renames only" : "Yes";
            columns.Add("Pending", pending, answer.Pending == null ? 1 : answer.Pending == false ? 0 : renamesOnly ? 2 : 3);
            columns.Add("Reasons", answer.Pending == null ? (answer.Notes.FirstOrDefault() is string note ? Capitalize(note) : null) : answer.Reasons.Count == 0 ? "None" : string.Join("; ", answer.Reasons));
            columns.Add("Type", configMgr == null ? null : configMgr.Hard ? "Hard" : "Soft");
            string deadline = configMgr?.Deadline?.ToString("g");
            if (configMgr != null && configMgr.InGracePeriod) deadline = deadline == null ? "Countdown running" : deadline + " (countdown running)";
            columns.Add("Deadline (device time)", deadline, configMgr?.Deadline);
            columns.Add("Waiting on", answer.WaitingOn.Count == 0 ? null : string.Join(", ", answer.WaitingOn), answer.WaitingOn.Count == 0 ? (IComparable)null : answer.WaitingOn.Count);
            columns.Add("Up", answer.Uptime.HasValue ? ClientActions.FormatUptime(answer.Uptime.Value) : null, answer.Uptime);
            columns.Add("Signed in", answer.SignedIn == null ? null : answer.SignedIn.Count == 0 ? "Nobody" : string.Join(", ", answer.SignedIn));
            columns.Add("Next window", answer.NextWindow);
            columns.Add("Source", site ? (answer.AsOf.HasValue ? "Site as of " + answer.AsOf.Value.ToString("g", CultureInfo.CurrentCulture) : "Site") : DeviceSource);
            columns.Summary = Summary(answer, columns.Status);
            return columns;
        }

        /// <summary>
        /// The whole answer in one line, for one device and the log: "Restart pending: ConfigMgr (hard restart), deadline
        /// ...; Windows Update; waiting on KB...; up 3d 2h; signed in: LAB\justin; next window: ...", or "No restart pending".
        /// </summary>
        internal static string Summary(RestartAnswer answer, string status)
        {
            bool site = answer.Source == SiteSource;
            List<string> parts = new List<string>();
            if (answer.Pending == null) parts.Add("Restart pending: unknown (" + (answer.Notes.FirstOrDefault() ?? "not read") + ")");
            else if (answer.Pending == false) parts.Add("No restart pending");
            else
            {
                string configMgr = ConfigMgrText(answer.ConfigMgr);
                if (configMgr != null && answer.ConfigMgr.InGracePeriod) configMgr += " (countdown running)";
                bool renamesOnly = answer.Reasons.TrueForAll(r => r.StartsWith("Pending file renames", StringComparison.Ordinal));
                parts.Add((renamesOnly ? "Only file renames pending: " : "Restart pending: ") + string.Join("; ", answer.Reasons.Select(r => r == "ConfigMgr" && configMgr != null ? configMgr : r)));
                if (answer.WaitingOn.Count > 0) parts.Add("waiting on " + string.Join(", ", answer.WaitingOn));
            }
            if (answer.Uptime.HasValue) parts.Add("up " + ClientActions.FormatUptime(answer.Uptime.Value));
            if (answer.SignedIn != null) parts.Add(answer.SignedIn.Count == 0 ? "nobody signed in" : "signed in: " + string.Join(", ", answer.SignedIn));
            if (answer.NextWindow != null) parts.Add("next window: " + answer.NextWindow);
            if (site) parts.Insert(0, status + "; the site's record" + (answer.AsOf.HasValue ? " as of " + answer.AsOf.Value.ToString("g", CultureInfo.CurrentCulture) : string.Empty));
            return string.Join("; ", parts);
        }

        private static string Capitalize(string text) => string.IsNullOrEmpty(text) ? text : char.ToUpper(text[0], CultureInfo.CurrentCulture) + text.Substring(1);

        // --- Registry reads, in the 64-bit view -------------------------------------------------------------------------
        // The console is 32-bit, and without the context WMI's registry provider answered from the 32-bit view
        // (WOW6432Node): on the lab's clients Component Based Servicing had 2 of its 14 subkeys there.

        /// <summary>Whether a key has the subkey. The regression script asks this about every subkey Windows has.</summary>
        internal static bool HasSubKey(ManagementClass registry, string keyPath, string subKey) => Has(SubKeys(registry, keyPath), subKey);

        private static bool Has(List<string> names, string name) => names.Exists(n => string.Equals(n, name, StringComparison.OrdinalIgnoreCase));

        /// <summary>A key's subkeys; empty when the key isn't there.</summary>
        private static List<string> SubKeys(ManagementClass registry, string keyPath)
        {
            using (ManagementBaseObject outParams = Call(registry, "EnumKey", keyPath, null))
            {
                return new List<string>(outParams["sNames"] as string[] ?? new string[0]);
            }
        }

        private static string StringValue(ManagementClass registry, string keyPath, string name)
        {
            using (ManagementBaseObject outParams = Call(registry, "GetStringValue", keyPath, name))
            {
                return Convert.ToUInt32(outParams["ReturnValue"] ?? 1u, CultureInfo.InvariantCulture) == 0 ? outParams["sValue"] as string : null;
            }
        }

        /// <summary>How many files a PendingFileRenameOperations value holds: pairs of source and target, so the sources.</summary>
        private static int FileRenames(ManagementClass registry, string name)
        {
            using (ManagementBaseObject outParams = Call(registry, "GetMultiStringValue", SessionManagerKey, name))
            {
                if (Convert.ToUInt32(outParams["ReturnValue"] ?? 1u, CultureInfo.InvariantCulture) != 0) return 0;
                return CountRenames(outParams["sValue"] as string[]);
            }
        }

        /// <summary>The sources in a PendingFileRenameOperations list (every other entry, from the first).</summary>
        internal static int CountRenames(string[] entries)
        {
            if (entries == null) return 0;
            int count = 0;
            for (int i = 0; i < entries.Length; i += 2)
                if (!string.IsNullOrWhiteSpace(entries[i])) count++;
            return count;
        }

        /// <summary>A number from the registry, whatever type it was written as (QWORD, DWORD or text); null when missing.</summary>
        private static long? RegistryNumber(ManagementScope registryScope, string keyPath, string name)
        {
            using (ManagementClass registry = new ManagementClass(registryScope, new ManagementPath("StdRegProv"), null))
            {
                foreach (string method in new[] { "GetQWORDValue", "GetDWORDValue", "GetStringValue" })
                {
                    using (ManagementBaseObject outParams = Call(registry, method, keyPath, name))
                    {
                        if (Convert.ToUInt32(outParams["ReturnValue"] ?? 1u, CultureInfo.InvariantCulture) != 0) continue;
                        object value = method == "GetStringValue" ? outParams["sValue"] : outParams["uValue"];
                        if (value is string text)
                        {
                            if (long.TryParse(text.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out long parsed)) return parsed;
                            continue;
                        }
                        if (value is ulong big) return unchecked((long)big);
                        if (value != null) return Convert.ToInt64(value, CultureInfo.InvariantCulture);
                    }
                }
            }
            return null;
        }

        private static ManagementBaseObject Call(ManagementClass registry, string method, string keyPath, string valueName)
        {
            InvokeMethodOptions options = new InvokeMethodOptions { Context = Utility.Provider64Context() };
            using (ManagementBaseObject inParams = registry.GetMethodParameters(method))
            {
                inParams["hDefKey"] = HKEY_LOCAL_MACHINE;
                inParams["sSubKeyName"] = keyPath;
                if (valueName != null) inParams["sValueName"] = valueName;
                return registry.InvokeMethod(method, inParams, options);
            }
        }

        private static int Number(object value)
        {
            if (value == null) return -1;
            try
            {
                return Convert.ToInt32(value, CultureInfo.InvariantCulture);
            }
            catch (Exception ex) when (ex is FormatException || ex is OverflowException || ex is InvalidCastException)
            {
                return -1;
            }
        }
    }
}
