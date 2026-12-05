using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Management;
using System.Text.RegularExpressions;

namespace Layer8.Device
{
    /// <summary>
    /// Why Isn't It Patched?'s verdicts, in the order that picks a device's verdict: the first one the device, or any
    /// update it needs, has (approved Nov 30, 2026). In progress was added while writing the reader, for the client's
    /// states that are neither a failure nor a wait on the admin: installing, or waiting for the user to sign off.
    /// </summary>
    internal enum PatchVerdict
    {
        CantReach = 1,
        NoClient,
        UpdatesOff,
        NotScanning,
        RestartPending,
        ScanDisagrees,
        InstallFailed,
        WaitingForWindow,
        Content,
        InProgress,
        Overdue,
        NotDueYet,
        AvailableOnly,
        NotDeployed,
        Patched,
    }

    /// <summary>One reason, about the device or one update it needs.</summary>
    internal sealed class PatchReason
    {
        public PatchVerdict Verdict;
        /// <summary>The verdict's name, or a more exact one ("Client check failed").</summary>
        public string Name;
        /// <summary>What was found, and the menu item to use next when there is one.</summary>
        public string Text;
    }

    /// <summary>One update the device needs, with its reason.</summary>
    internal sealed class PatchUpdate
    {
        /// <summary>The update's GUID in lower case (the site's CI_UniqueID); offline, the site's CI_ID.</summary>
        public string Id;
        /// <summary>"KB5132061", or the title when it has no KB.</summary>
        public string Kb;
        public bool Deployed;
        /// <summary>Not deployed, and superseded or expired on the site: nobody would deploy it, so it isn't counted.</summary>
        public bool LeftOut;
        /// <summary>Its earliest deadline, on the device's clock.</summary>
        public DateTime? Deadline;
        public PatchReason Reason;
    }

    /// <summary>One device's answer: its verdict, why, and the updates behind it.</summary>
    internal sealed class PatchAnswer
    {
        public PatchVerdict Verdict;
        public string VerdictName;
        public string Why;
        /// <summary>Every reason found, highest first.</summary>
        public readonly List<PatchReason> Reasons = new List<PatchReason>();
        public readonly List<PatchUpdate> Updates = new List<PatchUpdate>();
        /// <summary>When the client last finished a scan, in local time. For the site's answer, the last scan the site heard about.</summary>
        public DateTime? LastScan;
        /// <summary>The earliest deadline among the deployed updates it needs, on the device's clock.</summary>
        public DateTime? Deadline;
        /// <summary>"Device" or "Site".</summary>
        public string Source;
        /// <summary>The site's answer only: the device's last policy request, in local time.</summary>
        public DateTime? AsOf;
        /// <summary>The site's answer only: why the device couldn't be read ("Offline: ...").</summary>
        public string Offline;
        /// <summary>What couldn't be read.</summary>
        public readonly List<string> Notes = new List<string>();
    }

    /// <summary>
    /// What the reader found on one device, before judging. Plain data, so the Library checks can make devices up.
    /// Times from the client's policy and its deployment agent are on the device's clock, whatever their marker says.
    /// </summary>
    internal sealed class PatchFacts
    {
        public bool NoClient;
        /// <summary>The client service's state (CcmExec's Win32_Service State: "Stopped", "Start Pending", ...) when it isn't running; null when it is.</summary>
        public string ClientService;
        /// <summary>Its start mode when it isn't running ("Auto", "Manual", "Disabled").</summary>
        public string ClientServiceStart;
        public bool UpdatesOff;
        /// <summary>The last finished scan, local time (ClientActions.LastUpdateScan).</summary>
        public DateTime? LastScan;
        /// <summary>The newest scan state message (TopicType 501): 3 completed, 4 pending retry, 5 failed, 6 completed with errors.</summary>
        public int? ScanState;
        public DateTime? ScanStateTime;
        public uint ScanError;
        /// <summary>"ConfigMgr; Windows Update", or null when no restart is pending.</summary>
        public string Restart;
        /// <summary>What the last scan says the device needs (the update store, Status Missing).</summary>
        public readonly List<NeededUpdate> Missing = new List<NeededUpdate>();
        /// <summary>The deployment agent's updates, by GUID: every update a deployment targets, installed or not.</summary>
        public readonly Dictionary<string, AgentUpdate> Agent = new Dictionary<string, AgentUpdate>(StringComparer.OrdinalIgnoreCase);
        /// <summary>The device's update deployments (its policy), by assignment ID.</summary>
        public readonly Dictionary<string, Deployment> Deployments = new Dictionary<string, Deployment>(StringComparer.OrdinalIgnoreCase);
        /// <summary>The hotfixes Windows lists, "KB5132061" to when (text), or null when not read.</summary>
        public Dictionary<string, string> InstalledKbs;
        /// <summary>The maintenance windows that apply to updates, on the device's clock.</summary>
        public readonly List<ServiceWindow> Windows = new List<ServiceWindow>();
        /// <summary>The device's clock now; null when not read (the console's clock stands in).</summary>
        public DateTime? DeviceNow;
        /// <summary>The site's details of the updates named, by GUID.</summary>
        public readonly Dictionary<string, SiteUpdate> Site = new Dictionary<string, SiteUpdate>(StringComparer.OrdinalIgnoreCase);
        public double? FreeGB;
        /// <summary>What couldn't be read.</summary>
        public readonly List<string> Notes = new List<string>();
        public int NotScanningDays = 14;
        public int LowDiskGB = 10;
        /// <summary>The console's clock, for the scan's age.</summary>
        public DateTime Now = DateTime.Now;
    }

    internal sealed class NeededUpdate
    {
        public string Id, Kb;
    }

    /// <summary>One update as the deployment agent has it (CCM_TargetedUpdateEx1, and CCM_SoftwareUpdate where it has a row).</summary>
    internal sealed class AgentUpdate
    {
        public string Id, Kb;
        /// <summary>CCM_SoftwareUpdate lists it as missing (ComplianceState 0): deployed, and not installed.</summary>
        public bool Missing;
        /// <summary>The client's job state (EvaluationState, the same numbers as UpdateStatus): 12 installed, 13 error, 14 waiting for a window.</summary>
        public int State;
        public uint Error;
        public int Percent;
        public readonly List<string> Assignments = new List<string>();
        /// <summary>The agent's own deadline, on the device's clock.</summary>
        public DateTime? Deadline;
    }

    internal sealed class Deployment
    {
        public string Id, Name;
        /// <summary>On the device's clock.</summary>
        public DateTime? Start, Deadline;
        public bool OverrideWindows;
    }

    internal sealed class ServiceWindow
    {
        public DateTime Start, End;
    }

    internal sealed class SiteUpdate
    {
        public string Kb;
        public bool Superseded, Expired, ContentProvisioned;
    }

    /// <summary>The site's record of an offline device.</summary>
    internal sealed class SitePatchFacts
    {
        public bool Found, IsClient;
        public int? ActiveStatus, CheckPass;
        /// <summary>Local time.</summary>
        public DateTime? LastPolicyRequest;
        /// <summary>The last software update scan the site heard about (SMS_UpdateScanStatus), local time; null if none.</summary>
        public DateTime? LastScan;
        public int NotScanningDays = 30;
        public readonly List<SiteRequired> Required = new List<SiteRequired>();
        public DateTime Now = DateTime.Now;
    }

    /// <summary>One update the site's last report from the device calls required (SMS_UpdateComplianceStatus Status 2).</summary>
    internal sealed class SiteRequired
    {
        public int CiId;
        public string Kb;
        /// <summary>The last install message's state (TopicType 402): 10 installed, 11 failed, 4 waiting for a window.</summary>
        public int? Enforcement;
        public uint Error;
        public bool Deployed;
        /// <summary>False when every deployment of it starts later.</summary>
        public bool Started = true;
        public DateTime? Deadline;
        /// <summary>
        /// True when the deadline, or a start not reached yet, comes from a deployment in the client's local time (not
        /// UTC): each device runs it on its own clock, and the console can only compare with its own.
        /// </summary>
        public bool DeadlineDeviceTime, StartDeviceTime;
        public bool Superseded, Expired;
        public bool? ContentProvisioned;
    }

    /// <summary>
    /// Why Isn't It Patched?: one verdict per device, with the reason and the evidence. It reads the client over WMI
    /// (about ten reads at 0.01 to 0.05 s each in the lab, Nov 30), and the site once a run for the updates it names.
    /// An offline device gets the site's record, labelled as the site's. Read-only: it starts no scan, evaluation,
    /// install or restart.
    /// </summary>
    internal static class PatchReader
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(PatchReader));
        private static readonly TimeSpan SlowStep = TimeSpan.FromSeconds(10);

        internal const string DeviceSource = "Device";
        internal const string SiteSource = "Site";

        private const string ScanCycle = "Client Cycles > Software Updates Scan Cycle";
        private const string EvaluationCycle = "Client Cycles > Software Updates Deployment Evaluation Cycle";
        private const string Restart = "Power and Users > Restart Computer";
        private const string RestartService = "Fix > Restart SMS Agent Host Service";

        private static readonly Regex GuidText = new Regex(@"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        private static readonly Regex Guids = new Regex(@"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        private static readonly Regex ExtensionError = new Regex(@"<ErrorCode>\s*(-?\d+)\s*</ErrorCode>", RegexOptions.CultureInvariant);

        // The client's content errors: the update never reached the device, so they're Content, not Install failed.
        private static readonly HashSet<uint> ContentErrors = new HashSet<uint>
        {
            0x87D00607,   // content not found
            0x87D01201,   // the console's catalog: not enough available space in cache, or the disk is full
            0x87D01202,   // the cache can't hold the content either (not seen in the lab)
            0x80070070,   // the disk is full
        };

        // The site's updates by GUID (null: the site doesn't have it), kept 10 minutes: a collection's devices mostly
        // need the same updates, so a run asks the site about each one once.
        private static readonly object siteLock = new object();
        private static readonly Dictionary<string, SiteUpdate> siteUpdates = new Dictionary<string, SiteUpdate>(StringComparer.OrdinalIgnoreCase);
        private static DateTime siteUpdatesRead = DateTime.MinValue;
        private static List<SiteDeployment> siteDeployments;
        private static DateTime siteDeploymentsRead = DateTime.MinValue;
        private static readonly TimeSpan SiteCacheAge = TimeSpan.FromMinutes(10);

        private sealed class SiteDeployment
        {
            public string Collection;
            public int[] Updates;
            /// <summary>On the console's clock when Utc; otherwise as typed, which each device reads on its own clock.</summary>
            public DateTime? Start, Deadline;
            public bool Utc;
        }

        /// <summary>
        /// One device's answer: from the device when it answers, from the site's record when it's offline, never mixed.
        /// With quickCheckMs above 0 the quick offline check (Layer8 Settings) runs first. A record without a ResourceID
        /// (0) has no site answer to fall back on.
        /// </summary>
        internal static PatchAnswer Read(string host, ConnectionManagerBase connection, int resourceId, int quickCheckMs = 0)
        {
            try
            {
                if (quickCheckMs > 0) ClientActions.EnsureReachable(host, quickCheckMs);
                return Judge(ReadDevice(host, connection));
            }
            catch (DeviceOfflineException offline) when (connection != null && resourceId > 0)
            {
                log.InfoFormat("Why isn't it patched on {0}: {1}; the site's record answers instead", host, offline.Message);
                PatchAnswer site = JudgeSite(ReadSite(connection, resourceId, host));
                site.Offline = offline.Message;
                return site;
            }
        }

        /// <summary>
        /// What the device says. Stops early when there's no client or software updates are off; reads the hotfix list,
        /// the clock, the maintenance windows and C: only when an update needs them.
        /// </summary>
        internal static PatchFacts ReadDevice(string host, ConnectionManagerBase connection)
        {
            Utility.ComputerName(host);   // a name with \ or .. in it would point somewhere else
            PatchFacts facts = new PatchFacts { NotScanningDays = Layer8Settings.NotScanningDays, LowDiskGB = Layer8Settings.LowDiskGB, Now = DateTime.Now };
            bool bothWindowTypes = false;
            try
            {
                // The service first, as the dashboard's Client column does: with CcmExec stopped, its WMI classes are still
                // there, so the reads below pass and the first method call fails. DEV02 on December 1: Windows started at
                // 06:22:52, its CcmExec (automatic, delayed start) at 06:25:00, and a run at 06:23:58 ended in
                // UnauthorizedAccessException from DetermineIfRebootPending, not a verdict.
                Timed(host, "Client service", () =>
                {
                    using (ManagementObject service = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, "cimv2"), "SELECT State, StartMode FROM Win32_Service WHERE Name = 'CcmExec'"))
                    {
                        if (service == null) facts.NoClient = true;
                        else if (!string.Equals(service["State"] as string, "Running", StringComparison.OrdinalIgnoreCase))
                        {
                            facts.ClientService = service["State"] as string ?? "Unknown";
                            facts.ClientServiceStart = service["StartMode"] as string;
                        }
                    }
                });
                if (facts.NoClient || facts.ClientService != null) return facts;
                Timed(host, "Client settings", () =>
                {
                    using (ManagementObject config = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, @"ccm\Policy\Machine\ActualConfig"),
                        "SELECT Enabled, ServiceWindowManagement FROM CCM_SoftwareUpdatesClientConfig"))
                    {
                        // No policy instance is the agent's own default: on.
                        facts.UpdatesOff = config != null && config["Enabled"] is bool enabled && !enabled;
                        bothWindowTypes = config != null && ClientActions.IsTrue(config["ServiceWindowManagement"]);
                    }
                });
                if (facts.UpdatesOff) return facts;
                facts.LastScan = Timed(host, "Last scan", () => ClientActions.LastUpdateScan(Utility.GetWMIScope(host, @"ccm\ScanAgent")));
            }
            catch (ManagementException ex) when (ClientActions.IsNoClient(ex))
            {
                facts.NoClient = true;
                return facts;
            }

            Timed(host, "Scan state", () => ReadScanState(host, facts));
            Timed(host, "Restart", () =>
            {
                List<string> reasons = new List<string>();
                ManagementScope registry = Utility.GetWMIScope(host, "default");
                string configMgr = ClientActions.ConfigMgrRestartReason(Utility.GetWMIScope(host, @"ccm\ClientSDK"), registry);
                if (configMgr != null) reasons.Add(configMgr);
                reasons.AddRange(ClientActions.WindowsRestartReasons(registry));
                facts.Restart = reasons.Count == 0 ? null : string.Join("; ", reasons);
            });
            Timed(host, "Update store", () => ReadStore(host, facts));
            Timed(host, "Deployed updates", () => ReadAgent(host, facts));

            if (facts.Agent.Count > 0)
            {
                Timed(host, "Clock and deployments", () => ReadClockAndDeployments(host, facts));
                Timed(host, "Maintenance windows", () => ReadWindows(host, facts, bothWindowTypes));
            }

            List<string> named = facts.Missing.Select(u => u.Id).Concat(facts.Agent.Values.Where(u => u.Missing).Select(u => u.Id)).ToList();
            if (named.Count > 0 && connection != null)
            {
                try
                {
                    Timed(host, "Site's updates", () => ReadSiteUpdates(connection, named, facts));
                }
                catch (Exception ex) when (ex is SmsException || ex is ManagementException || ex is InvalidOperationException)
                {
                    facts.Notes.Add("the site's update details couldn't be read: " + ex.Message);
                }
            }
            if (facts.Missing.Count > 0 || facts.Agent.Values.Any(u => u.Missing))
            {
                Timed(host, "Hotfixes", () => ReadHotfixes(host, facts));
                Timed(host, "C: free", () =>
                {
                    using (ManagementObject disk = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, "cimv2"), "SELECT FreeSpace FROM Win32_LogicalDisk WHERE DeviceID = 'C:'"))
                    {
                        if (disk?["FreeSpace"] != null) facts.FreeGB = Convert.ToDouble(disk["FreeSpace"], CultureInfo.InvariantCulture) / (1024 * 1024 * 1024);
                    }
                });
            }
            return facts;
        }

        /// <summary>The newest scan state message: the scan's own record of failing, which the scan history doesn't keep.</summary>
        private static void ReadScanState(string host, PatchFacts facts)
        {
            foreach (ManagementObject message in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\StateMsg"), "SELECT StateID, MessageTime, UserParameters FROM CCM_StateMsg WHERE TopicType = 501"))
            {
                using (message)
                {
                    // Marked +000 and really UTC, like the scan history: DEV01's "Scan completed" was 20:04:25, its scan's end.
                    DateTime? time = ClientActions.ToDateTime(message["MessageTime"]);
                    if (facts.ScanStateTime.HasValue && (!time.HasValue || time.Value <= facts.ScanStateTime.Value)) continue;
                    facts.ScanStateTime = time;
                    facts.ScanState = message["StateID"] == null ? (int?)null : Convert.ToInt32(message["StateID"], CultureInfo.InvariantCulture);
                    facts.ScanError = ScanErrorIn(message["UserParameters"]);
                }
            }
        }

        /// <summary>
        /// An error code among a scan state message's parameters: hex (0x8024...) or a negative number. The lab's
        /// scans all completed ("1;http://CM01.lab.internal:8530"), so a failure's parameters haven't been seen.
        /// </summary>
        internal static uint ScanErrorIn(object parameters)
        {
            IEnumerable<string> values = parameters is string[] array ? array : parameters is string text ? text.Split(';') : Enumerable.Empty<string>();
            foreach (string value in values.Select(v => v?.Trim()).Where(v => !string.IsNullOrEmpty(v)))
            {
                if (value.StartsWith("0x", StringComparison.OrdinalIgnoreCase) && uint.TryParse(value.Substring(2), NumberStyles.HexNumber, CultureInfo.InvariantCulture, out uint hex) && hex >= 0x80000000) return hex;
                if (int.TryParse(value, NumberStyles.Integer, CultureInfo.InvariantCulture, out int number) && number < 0) return unchecked((uint)number);
            }
            return 0;
        }

        private static void ReadStore(string host, PatchFacts facts)
        {
            foreach (ManagementObject update in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\SoftwareUpdates\UpdatesStore"), "SELECT UniqueId, Article, Title FROM CCM_UpdateStatus WHERE Status = 'Missing'"))
            {
                using (update)
                {
                    string id = ClientActions.UpdateGuid(update["UniqueId"] as string);
                    if (id == null || facts.Missing.Any(u => u.Id == id)) continue;
                    facts.Missing.Add(new NeededUpdate { Id = id, Kb = ClientActions.UpdateKey(update["Article"] as string, update["Title"] as string) });
                }
            }
        }

        /// <summary>
        /// The deployment agent's updates. CCM_TargetedUpdateEx1 has every targeted update, installed or not, with its
        /// deployments; CCM_SoftwareUpdate only the ones the agent would still act on (none on either lab client, Nov 30,
        /// while DEV01's scan called a deployed update missing), with the install state and error where it has them.
        /// </summary>
        private static void ReadAgent(string host, PatchFacts facts)
        {
            foreach (ManagementObject targeted in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\SoftwareUpdates\DeploymentAgent"),
                "SELECT UpdateId, RefAssignments, Deadline, UpdateStatus, PercentComplete, Reserved FROM CCM_TargetedUpdateEx1"))
            {
                using (targeted)
                {
                    string id = ClientActions.UpdateGuid(targeted["UpdateId"] as string);
                    if (id == null) continue;
                    AgentUpdate update = Agent(facts, id);
                    update.State = Number(targeted["UpdateStatus"]);
                    update.Percent = Number(targeted["PercentComplete"]);
                    update.Deadline = DeviceClock(targeted["Deadline"]);
                    Match error = ExtensionError.Match(targeted["Reserved"] as string ?? string.Empty);
                    if (error.Success && int.TryParse(error.Groups[1].Value, NumberStyles.Integer, CultureInfo.InvariantCulture, out int code)) update.Error = unchecked((uint)code);
                    object assignments = targeted["RefAssignments"];
                    string text = assignments is string[] list ? string.Join(";", list) : assignments as string;
                    foreach (Match assignment in Guids.Matches(text ?? string.Empty)) update.Assignments.Add(assignment.Value.ToLowerInvariant());
                }
            }
            foreach (ManagementObject software in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\ClientSDK"),
                "SELECT UpdateID, ArticleID, Name, EvaluationState, ErrorCode, PercentComplete, ComplianceState FROM CCM_SoftwareUpdate"))
            {
                using (software)
                {
                    string id = ClientActions.UpdateGuid(software["UpdateID"] as string);
                    if (id == null) continue;
                    AgentUpdate update = Agent(facts, id);
                    update.Kb = ClientActions.UpdateKey(software["ArticleID"] as string, software["Name"] as string);
                    update.Missing = Number(software["ComplianceState"]) == 0;
                    update.State = Number(software["EvaluationState"]);
                    uint error = unchecked((uint)Convert.ToInt64(software["ErrorCode"] ?? 0, CultureInfo.InvariantCulture));
                    if (error != 0) update.Error = error;
                    update.Percent = Number(software["PercentComplete"]);
                }
            }
        }

        private static AgentUpdate Agent(PatchFacts facts, string id)
        {
            if (!facts.Agent.TryGetValue(id, out AgentUpdate update)) facts.Agent[id] = update = new AgentUpdate { Id = id };
            return update;
        }

        /// <summary>
        /// The device's clock, and its update deployments. Deadlines are the device's local time ("+***") unless the
        /// deployment uses UTC, so both are compared with the device's own clock, not the console's.
        /// </summary>
        private static void ReadClockAndDeployments(string host, PatchFacts facts)
        {
            int offsetMinutes = 0;
            using (ManagementObject os = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, "cimv2"), "SELECT LocalDateTime, CurrentTimeZone FROM Win32_OperatingSystem"))
            {
                if (os != null)
                {
                    facts.DeviceNow = DeviceClock(os["LocalDateTime"]);
                    offsetMinutes = Number(os["CurrentTimeZone"]);
                }
            }
            foreach (ManagementObject assignment in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\Policy\Machine\ActualConfig"),
                "SELECT AssignmentID, AssignmentName, StartTime, EnforcementDeadline, UseGMTTimes, OverrideServiceWindows FROM CCM_UpdateCIAssignment"))
            {
                using (assignment)
                {
                    string id = Guids.Match(assignment["AssignmentID"] as string ?? string.Empty).Value.ToLowerInvariant();
                    if (id.Length == 0) continue;
                    bool utc = ClientActions.IsTrue(assignment["UseGMTTimes"]);
                    facts.Deployments[id] = new Deployment
                    {
                        Id = id,
                        Name = assignment["AssignmentName"] as string,
                        Start = Shift(DeviceClock(assignment["StartTime"]), utc, offsetMinutes),
                        Deadline = Shift(DeviceClock(assignment["EnforcementDeadline"]), utc, offsetMinutes),
                        OverrideWindows = ClientActions.IsTrue(assignment["OverrideServiceWindows"]),
                    };
                }
            }
        }

        private static DateTime? Shift(DateTime? clock, bool utc, int offsetMinutes) => clock.HasValue && utc ? clock.Value.AddMinutes(offsetMinutes) : clock;

        /// <summary>
        /// The maintenance windows that apply to updates (CCM_ServiceWindow): Software update windows (type 4) where
        /// there are any, otherwise All deployments windows (type 1); both when the client settings allow updates in
        /// either. Type 6 is Software Center's non-business hours, not an admin's window: the lab's clients have 8.
        /// </summary>
        private static void ReadWindows(string host, PatchFacts facts, bool bothTypes)
        {
            List<KeyValuePair<int, ServiceWindow>> windows = new List<KeyValuePair<int, ServiceWindow>>();
            foreach (ManagementObject window in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\ClientSDK"), "SELECT Type, StartTime, EndTime FROM CCM_ServiceWindow"))
            {
                using (window)
                {
                    int type = Number(window["Type"]);
                    DateTime? start = DeviceClock(window["StartTime"]), end = DeviceClock(window["EndTime"]);
                    if ((type == 1 || type == 4) && start.HasValue && end.HasValue && end.Value > start.Value)
                        windows.Add(new KeyValuePair<int, ServiceWindow>(type, new ServiceWindow { Start = start.Value, End = end.Value }));
                }
            }
            bool updateWindows = windows.Any(w => w.Key == 4);
            facts.Windows.AddRange(windows.Where(w => !updateWindows || bothTypes || w.Key == 4).Select(w => w.Value));
        }

        private static void ReadHotfixes(string host, PatchFacts facts)
        {
            Dictionary<string, string> kbs = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (ManagementObject fix in Utility.SearchWMIToList(Utility.GetWMIScope(host, "cimv2"), "SELECT HotFixID, InstalledOn FROM Win32_QuickFixEngineering"))
            {
                using (fix)
                {
                    string id = (fix["HotFixID"] as string)?.Trim();
                    if (!string.IsNullOrEmpty(id)) kbs[id] = (fix["InstalledOn"] as string)?.Trim();
                }
            }
            facts.InstalledKbs = kbs;
        }

        /// <summary>The site's details of the updates named: KB, superseded, expired, and whether a package has its content.</summary>
        private static void ReadSiteUpdates(ConnectionManagerBase connection, IEnumerable<string> ids, PatchFacts facts)
        {
            List<string> wanted = ids.Where(id => id != null && GuidText.IsMatch(id)).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            lock (siteLock)
            {
                if (DateTime.UtcNow - siteUpdatesRead > SiteCacheAge)
                {
                    siteUpdates.Clear();
                    siteUpdatesRead = DateTime.UtcNow;
                }
                List<string> unknown = wanted.Where(id => !siteUpdates.ContainsKey(id)).ToList();
                for (int i = 0; i < unknown.Count; i += 100)
                {
                    List<string> batch = unknown.Skip(i).Take(100).ToList();
                    Dictionary<string, SiteUpdate> found = new Dictionary<string, SiteUpdate>(StringComparer.OrdinalIgnoreCase);
                    // Each ID passed the GUID check above, so it can't carry a quote into the query.
                    string query = "SELECT CI_UniqueID, ArticleID, LocalizedDisplayName, IsSuperseded, IsExpired, IsContentProvisioned FROM SMS_SoftwareUpdate WHERE CI_UniqueID IN ("
                        + string.Join(", ", batch.Select(id => "'" + id + "'")) + ")";
                    using (IResultObject results = connection.QueryProcessor.ExecuteQuery(query))
                    {
                        foreach (IResultObject row in results)
                        {
                            string id = HealthCheck.SiteText(row, "CI_UniqueID");
                            if (id == null) continue;
                            found[id] = new SiteUpdate
                            {
                                Kb = ClientActions.UpdateKey(HealthCheck.SiteText(row, "ArticleID"), HealthCheck.SiteText(row, "LocalizedDisplayName")),
                                Superseded = Flag(row, "IsSuperseded"),
                                Expired = Flag(row, "IsExpired"),
                                ContentProvisioned = Flag(row, "IsContentProvisioned"),
                            };
                        }
                    }
                    // Only once the query worked: an update the site doesn't have is kept as null, so it isn't asked again.
                    foreach (string id in batch) siteUpdates[id] = found.TryGetValue(id, out SiteUpdate update) ? update : null;
                }
                foreach (string id in wanted)
                {
                    if (siteUpdates.TryGetValue(id, out SiteUpdate update) && update != null) facts.Site[id] = update;
                }
            }
        }

        /// <summary>The device's answer from what was read: every reason found, and the highest as its verdict.</summary>
        internal static PatchAnswer Judge(PatchFacts facts)
        {
            PatchAnswer answer = new PatchAnswer { Source = DeviceSource, LastScan = facts.LastScan };
            answer.Notes.AddRange(facts.Notes);
            if (facts.NoClient)
            {
                answer.Reasons.Add(Reason(PatchVerdict.NoClient, "No ConfigMgr client (or no software updates agent) answers on the device"));
                return Finish(answer);
            }
            if (facts.ClientService != null)
            {
                answer.Reasons.Add(Reason(PatchVerdict.NoClient, ClientServiceText(facts.ClientService, facts.ClientServiceStart)));
                return Finish(answer);
            }
            if (facts.UpdatesOff)
            {
                answer.Reasons.Add(Reason(PatchVerdict.UpdatesOff, "Client settings turn software updates off, so it never scans or installs them"));
                return Finish(answer);
            }

            string scanDate = facts.LastScan.HasValue ? facts.LastScan.Value.ToString("g", CultureInfo.CurrentCulture) : null;
            if (!facts.LastScan.HasValue)
            {
                answer.Reasons.Add(Reason(PatchVerdict.NotScanning, "It has never finished a software update scan: " + ScanCycle));
            }
            else
            {
                // A failure the scan history doesn't show: the newest state message, if it isn't older than the last finished scan.
                bool newer = facts.ScanStateTime.HasValue && facts.ScanStateTime.Value >= facts.LastScan.Value.AddMinutes(-1);
                if (newer && (facts.ScanState == 4 || facts.ScanState == 5 || facts.ScanState == 6))
                {
                    string state = facts.ScanState == 5 ? "failed" : facts.ScanState == 4 ? "is waiting to retry" : "completed with errors";
                    string error = facts.ScanError == 0 ? string.Empty : " (" + ErrorCodes.FormatAndDescribe(facts.ScanError) + ")";
                    answer.Reasons.Add(Reason(PatchVerdict.NotScanning, string.Format(CultureInfo.CurrentCulture, "Its last scan {0} on {1}{2}: WUAHandler.log on the device says why",
                        state, facts.ScanStateTime.Value.ToString("g", CultureInfo.CurrentCulture), error)));
                }
                int days = (int)(facts.Now - facts.LastScan.Value).TotalDays;
                if (days >= facts.NotScanningDays)
                    answer.Reasons.Add(Reason(PatchVerdict.NotScanning, string.Format(CultureInfo.CurrentCulture, "Its last scan finished {0}, {1}: {2}", scanDate, ADCleanup.Days(days) + " ago", ScanCycle)));
            }
            if (facts.Restart != null)
                answer.Reasons.Add(Reason(PatchVerdict.RestartPending, "It's waiting for a restart (" + facts.Restart + "): " + Restart));

            // What it needs: the last scan's list, then any deployed update the agent still has as missing that the scan didn't list.
            List<string> ids = facts.Missing.Select(u => u.Id).ToList();
            ids.AddRange(facts.Agent.Values.Where(u => u.Missing && !ids.Contains(u.Id, StringComparer.OrdinalIgnoreCase)).Select(u => u.Id));
            List<PatchUpdate> updates = new List<PatchUpdate>();
            foreach (string id in ids)
            {
                NeededUpdate scanned = facts.Missing.FirstOrDefault(u => string.Equals(u.Id, id, StringComparison.OrdinalIgnoreCase));
                facts.Agent.TryGetValue(id, out AgentUpdate agent);
                facts.Site.TryGetValue(id, out SiteUpdate site);
                PatchUpdate update = new PatchUpdate { Id = id, Kb = scanned?.Kb ?? agent?.Kb ?? site?.Kb ?? id, Deployed = agent != null };
                update.Reason = JudgeUpdate(facts, update, agent, site, scanDate);
                updates.Add(update);
            }
            foreach (PatchUpdate update in MergeByKb(updates))
            {
                answer.Updates.Add(update);
                if (!update.LeftOut) answer.Reasons.Add(update.Reason);
            }

            if (answer.Reasons.Any(r => r.Verdict == PatchVerdict.Content) && facts.FreeGB.HasValue && facts.FreeGB.Value < facts.LowDiskGB)
                answer.Reasons.Add(Reason(PatchVerdict.Content, string.Format(CultureInfo.CurrentCulture, "C: has {0:0.0} GB free, below Layer8 Settings' low disk ({1} GB)", facts.FreeGB.Value, facts.LowDiskGB)));

            if (answer.Reasons.Count == 0)
                answer.Reasons.Add(Reason(PatchVerdict.Patched, "Its last scan (" + scanDate + ") found nothing it needs"));
            List<DateTime> deadlines = answer.Updates.Where(u => u.Deployed && !u.LeftOut && u.Deadline.HasValue).Select(u => u.Deadline.Value).ToList();
            if (deadlines.Count > 0) answer.Deadline = deadlines.Min();
            return Finish(answer);
        }

        /// <summary>One needed update's reason, from the most to the least telling.</summary>
        private static PatchReason JudgeUpdate(PatchFacts facts, PatchUpdate update, AgentUpdate agent, SiteUpdate site, string scanDate)
        {
            string kb = update.Kb;
            // Windows already has it: the scan is behind (DEV01, Nov 30: KB5132061 installed Nov 14, missing per the Nov 28 scan).
            if (facts.InstalledKbs != null && kb.StartsWith("KB", StringComparison.OrdinalIgnoreCase) && facts.InstalledKbs.TryGetValue(kb, out string installedOn))
                return Reason(PatchVerdict.ScanDisagrees, string.Format(CultureInfo.CurrentCulture, "{0}: the last scan ({1}) says it's missing, but Windows lists it as installed{2}: {3}",
                    kb, scanDate ?? "never", string.IsNullOrEmpty(installedOn) ? string.Empty : " on " + installedOn, ScanCycle));

            if (agent == null)
            {
                if (site != null && (site.Superseded || site.Expired))
                {
                    update.LeftOut = true;
                    return Reason(PatchVerdict.NotDeployed, kb + ": not deployed, and " + (site.Expired ? "expired" : "superseded") + " on the site");
                }
                return Reason(PatchVerdict.NotDeployed, kb + ": the last scan says it's needed, and no deployment targets it");
            }

            update.Deadline = Deadline(facts, agent);
            int state = agent.State;
            if (state == 12)
                return Reason(PatchVerdict.ScanDisagrees, string.Format(CultureInfo.CurrentCulture, "{0}: the client installed it, but the last scan ({1}) still says it's missing: {2}", kb, scanDate ?? "never", ScanCycle));
            if (state == 8 || state == 9 || state == 10)
                return Reason(PatchVerdict.RestartPending, kb + ": installed, waiting for a restart: " + Restart);
            if (state == 13 || state == 21)
            {
                if (ContentErrors.Contains(agent.Error)) return Reason(PatchVerdict.Content, kb + ": " + ErrorCodes.FormatAndDescribe(agent.Error));
                string error = agent.Error == 0 ? "no error code" : ErrorCodes.FormatAndDescribe(agent.Error);
                return Reason(PatchVerdict.InstallFailed, kb + (state == 21 ? ": failed, and the client will retry: " : ": failed: ") + error);
            }
            if (state == 14)
                return Reason(PatchVerdict.WaitingForWindow, kb + ": waiting for a maintenance window" + NextWindow(facts));
            if (state == 4 || state == 5)
                return Reason(PatchVerdict.Content, string.Format(CultureInfo.CurrentCulture, "{0}: downloading, {1}%", kb, agent.Percent));
            if (state > 1)
                return Reason(PatchVerdict.InProgress, kb + ": " + JobState(state));

            // Nothing started yet.
            if (site != null && !site.ContentProvisioned)
                return Reason(PatchVerdict.Content, kb + ": its content isn't in any deployment package, so no client can download it");
            List<Deployment> deployments = agent.Assignments.Select(a => facts.Deployments.TryGetValue(a, out Deployment d) ? d : null).Where(d => d != null).ToList();
            DateTime now = facts.DeviceNow ?? facts.Now;
            if (deployments.Count > 0 && deployments.All(d => d.Start.HasValue && d.Start.Value > now))
                return Reason(PatchVerdict.NotDueYet, string.Format(CultureInfo.CurrentCulture, "{0}: its deployment starts {1} (device time)", kb, deployments.Min(d => d.Start.Value).ToString("g", CultureInfo.CurrentCulture)));
            if (!update.Deadline.HasValue)
                return Reason(PatchVerdict.AvailableOnly, kb + ": deployed as available (no deadline), so it waits for someone to install it from Software Center");
            string deadline = update.Deadline.Value.ToString("g", CultureInfo.CurrentCulture);
            if (update.Deadline.Value > now)
                return Reason(PatchVerdict.NotDueYet, kb + ": deadline " + deadline + " (device time)");

            bool windowsApply = facts.Windows.Count > 0 && !deployments.Any(d => d.OverrideWindows);
            if (windowsApply && !facts.Windows.Any(w => w.Start <= now && now < w.End))
                return Reason(PatchVerdict.WaitingForWindow, kb + ": deadline passed " + deadline + " (device time)" + NextWindow(facts));
            return Reason(PatchVerdict.Overdue, kb + ": deadline passed " + deadline + " (device time), and the client hasn't started it: " + EvaluationCycle);
        }

        /// <summary>
        /// One row per KB. The update store can list one KB under two update IDs (DEV01's KB5132061 on Nov 30: one deployed,
        /// one not), as List Missing Updates found before. The KB counts as deployed if any of its IDs is, and keeps the
        /// highest reason any of them has. Updates without a KB stay one row each.
        /// </summary>
        internal static List<PatchUpdate> MergeByKb(List<PatchUpdate> updates)
        {
            List<PatchUpdate> merged = new List<PatchUpdate>();
            foreach (IGrouping<string, PatchUpdate> group in updates.GroupBy(u => u.Kb != null && u.Kb.StartsWith("KB", StringComparison.OrdinalIgnoreCase) ? u.Kb.ToUpperInvariant() : "id:" + u.Id))
            {
                PatchUpdate best = group.Where(u => !u.LeftOut).OrderBy(u => (int)u.Reason.Verdict).ThenByDescending(u => u.Deployed).FirstOrDefault() ?? group.First();
                List<DateTime> deadlines = group.Where(u => u.Deployed && u.Deadline.HasValue).Select(u => u.Deadline.Value).ToList();
                merged.Add(new PatchUpdate
                {
                    Id = best.Id,
                    Kb = best.Kb,
                    Deployed = group.Any(u => u.Deployed),
                    LeftOut = group.All(u => u.LeftOut),
                    Deadline = deadlines.Count == 0 ? (DateTime?)null : deadlines.Min(),
                    Reason = best.Reason,
                });
            }
            return merged;
        }

        /// <summary>Its earliest deadline: its deployments' (the device's policy), or the agent's own when no policy says.</summary>
        private static DateTime? Deadline(PatchFacts facts, AgentUpdate agent)
        {
            List<DateTime> deadlines = agent.Assignments
                .Select(a => facts.Deployments.TryGetValue(a, out Deployment d) ? d.Deadline : null)
                .Where(d => d.HasValue).Select(d => d.Value).ToList();
            if (deadlines.Count > 0) return deadlines.Min();
            return agent.Assignments.Any(a => facts.Deployments.ContainsKey(a)) ? null : agent.Deadline;
        }

        private static string NextWindow(PatchFacts facts)
        {
            DateTime now = facts.DeviceNow ?? facts.Now;
            List<DateTime> starts = facts.Windows.Where(w => w.Start > now).Select(w => w.Start).ToList();
            if (starts.Count > 0) return "; next window " + starts.Min().ToString("g", CultureInfo.CurrentCulture) + " (device time)";
            return facts.Windows.Count == 0 ? string.Empty : "; no window ahead";
        }

        /// <summary>The client's job states that are neither done, failed nor waiting on the admin (CCM_SoftwareUpdate's EvaluationState).</summary>
        private static string JobState(int state)
        {
            switch (state)
            {
                case 2: return "submitted for install";
                case 3: return "the client is checking it";
                case 6: return "waiting to install";
                case 7: return "installing";
                case 11: return "checking the install";
                case 15: return "waiting for someone to sign in";
                case 16: return "waiting for the user to sign off";
                case 17: return "waiting for the user to sign in, to install";
                case 18: return "waiting for the user to reconnect";
                case 19: return "waiting for the user to sign off, to restart";
                case 20: return "waiting for another update";
                case 22: return "waiting for presentation mode to end";
                case 23: return "waiting for an orchestrator";
                default: return "client state " + state.ToString(CultureInfo.InvariantCulture);
            }
        }

        /// <summary>
        /// The site's record of an offline device: its client, the updates its last report called required with each
        /// one's last install message, the deployments that target its collections, and its last scan as the site heard
        /// about it (SMS_UpdateScanStatus, the data behind v_UpdateScanStatus and the built-in scan reports).
        /// </summary>
        internal static SitePatchFacts ReadSite(ConnectionManagerBase connection, int resourceId, string host)
        {
            SitePatchFacts facts = new SitePatchFacts { Now = DateTime.Now, NotScanningDays = Layer8Settings.NotScanningDays };
            string id = resourceId.ToString(CultureInfo.InvariantCulture);
            Timed(host, "Site record", () =>
            {
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT IsClient, ClientActiveStatus, ClientCheckPass, LastPolicyRequest FROM SMS_CombinedDeviceResources WHERE ResourceID = " + id))
                {
                    foreach (IResultObject device in results)
                    {
                        facts.Found = true;
                        facts.IsClient = Flag(device, "IsClient");
                        facts.ActiveStatus = Int(device, "ClientActiveStatus");
                        facts.CheckPass = Int(device, "ClientCheckPass");
                        facts.LastPolicyRequest = HealthCheck.SiteUtc(device, "LastPolicyRequest")?.ToLocalTime();
                    }
                }
            });
            if (!facts.Found || !facts.IsClient) return facts;

            Timed(host, "Site scan", () =>
            {
                // One row per update source; the newest counts. Like the site's other status times, it comes back in UTC.
                try
                {
                    using (IResultObject results = connection.QueryProcessor.ExecuteQuery("SELECT LastScanTime FROM SMS_UpdateScanStatus WHERE ResourceID = " + id))
                    {
                        foreach (IResultObject row in results)
                        {
                            DateTime? scan = HealthCheck.SiteUtc(row, "LastScanTime")?.ToLocalTime();
                            if (scan.HasValue && (!facts.LastScan.HasValue || scan.Value > facts.LastScan.Value)) facts.LastScan = scan;
                        }
                    }
                }
                catch (Exception ex) when (ex is SmsException || ex is ManagementException || ex is InvalidOperationException)
                {
                    // An extra, not the answer: without it the Last scan column says Unknown, as before.
                    log.InfoFormat("Why isn't it patched on {0}: couldn't read the site's scan status: {1}", host, ex.Message);
                }
            });

            Timed(host, "Site compliance", () =>
            {
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT CI_ID, ArticleID, LocalizedDisplayName, LastEnforcementMessageID FROM SMS_UpdateComplianceStatus WHERE MachineID = " + id + " AND Status = 2"))
                {
                    foreach (IResultObject row in results)
                    {
                        int ci = Int(row, "CI_ID") ?? 0;
                        string article = HealthCheck.SiteText(row, "ArticleID"), title = HealthCheck.SiteText(row, "LocalizedDisplayName");
                        facts.Required.Add(new SiteRequired
                        {
                            CiId = ci,
                            // LAB's CI 16778193 comes with neither (Nov 30): its ID is something an admin can look up.
                            Kb = article == null && title == null ? "CI " + ci.ToString(CultureInfo.InvariantCulture) : ClientActions.UpdateKey(article, title),
                            Enforcement = Int(row, "LastEnforcementMessageID"),
                        });
                    }
                }
                if (facts.Required.Count == 0) return;
                // The provider's SMS_UpdateComplianceStatus has no error code (only the database's view does), so a
                // failed update gets its deployment's last error for the device instead.
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT StatusErrorCode FROM SMS_SUMDeploymentAssetDetails WHERE ResourceID = " + id))
                {
                    foreach (IResultObject row in results)
                    {
                        uint error = unchecked((uint)(Int(row, "StatusErrorCode") ?? 0));
                        if (error == 0) continue;
                        foreach (SiteRequired update in facts.Required.Where(u => u.Error == 0)) update.Error = error;
                        break;
                    }
                }
            });
            if (facts.Required.Count == 0) return facts;

            Timed(host, "Site deployments", () =>
            {
                HashSet<string> collections = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery("SELECT CollectionID FROM SMS_FullCollectionMembership WHERE ResourceID = " + id))
                {
                    foreach (IResultObject row in results)
                    {
                        string collection = HealthCheck.SiteText(row, "CollectionID");
                        if (collection != null) collections.Add(collection);
                    }
                }
                foreach (SiteDeployment deployment in SiteDeployments(connection).Where(d => d.Collection != null && collections.Contains(d.Collection)))
                {
                    foreach (SiteRequired update in facts.Required.Where(u => deployment.Updates.Contains(u.CiId)))
                    {
                        bool first = !update.Deployed;
                        update.Deployed = true;
                        if (deployment.Deadline.HasValue && (!update.Deadline.HasValue || deployment.Deadline.Value < update.Deadline.Value))
                        {
                            update.Deadline = deployment.Deadline;
                            update.DeadlineDeviceTime = !deployment.Utc;
                        }
                        bool started = !deployment.Start.HasValue || deployment.Start.Value <= facts.Now;
                        if (!started && !deployment.Utc) update.StartDeviceTime = true;
                        update.Started = first ? started : update.Started || started;
                    }
                }
                string ids = string.Join(", ", facts.Required.Select(u => u.CiId.ToString(CultureInfo.InvariantCulture)));
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT CI_ID, IsSuperseded, IsExpired, IsContentProvisioned FROM SMS_SoftwareUpdate WHERE CI_ID IN (" + ids + ")"))
                {
                    foreach (IResultObject row in results)
                    {
                        int ci = Int(row, "CI_ID") ?? 0;
                        foreach (SiteRequired update in facts.Required.Where(u => u.CiId == ci))
                        {
                            update.Superseded = Flag(row, "IsSuperseded");
                            update.Expired = Flag(row, "IsExpired");
                            update.ContentProvisioned = Flag(row, "IsContentProvisioned");
                        }
                    }
                }
            });
            return facts;
        }

        /// <summary>
        /// The site's update deployments, from both kinds: update groups (SMS_UpdateGroupAssignment) and updates deployed
        /// on their own (SMS_UpdatesAssignment, the lab's only one on Nov 30). Kept 10 minutes, like the updates.
        /// </summary>
        private static List<SiteDeployment> SiteDeployments(ConnectionManagerBase connection)
        {
            lock (siteLock)
            {
                if (siteDeployments != null && DateTime.UtcNow - siteDeploymentsRead <= SiteCacheAge) return siteDeployments;
                List<SiteDeployment> deployments = new List<SiteDeployment>();
                foreach (string className in new[] { "SMS_UpdateGroupAssignment", "SMS_UpdatesAssignment" })
                {
                    using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                        "SELECT TargetCollectionID, AssignedCIs, StartTime, EnforcementDeadline, UseGMTTimes FROM " + className))
                    {
                        foreach (IResultObject row in results)
                        {
                            bool utc = Flag(row, "UseGMTTimes");
                            deployments.Add(new SiteDeployment
                            {
                                Collection = HealthCheck.SiteText(row, "TargetCollectionID"),
                                Updates = row["AssignedCIs"].ObjectValue == null ? new int[0] : row["AssignedCIs"].IntegerArrayValue,
                                Start = SiteDeploymentTime(row["StartTime"].ObjectValue == null ? (DateTime?)null : row["StartTime"].DateTimeValue, utc),
                                Deadline = SiteDeploymentTime(row["EnforcementDeadline"].ObjectValue == null ? (DateTime?)null : row["EnforcementDeadline"].DateTimeValue, utc),
                                Utc = utc,
                            });
                        }
                    }
                }
                siteDeployments = deployments;
                siteDeploymentsRead = DateTime.UtcNow;
                return deployments;
            }
        }

        /// <summary>
        /// A deployment's start or deadline as the site hands it back, unmarked. With UTC times (UseGMTTimes) it's UTC, and
        /// goes onto the console's clock as HealthCheck.SiteUtc's times do: read as local time, it was up to 6 hours off in
        /// Omaha. Without, it's the time as typed, which every device reads on its own clock: kept as is.
        /// </summary>
        internal static DateTime? SiteDeploymentTime(DateTime? raw, bool utc)
        {
            if (!raw.HasValue || raw.Value.Year < 2000) return null;
            return utc ? DateTime.SpecifyKind(raw.Value, DateTimeKind.Utc).ToLocalTime() : DateTime.SpecifyKind(raw.Value, DateTimeKind.Local);
        }

        /// <summary>
        /// The site's answer for an offline device: always Can't reach, with the site's own best reason in Why. Its last
        /// install message (TopicType 402) says how far each required update got.
        /// </summary>
        internal static PatchAnswer JudgeSite(SitePatchFacts facts)
        {
            PatchAnswer site = new PatchAnswer { Source = SiteSource, AsOf = facts.LastPolicyRequest, LastScan = facts.LastScan };
            if (!facts.Found || !facts.IsClient)
                site.Reasons.Add(Reason(PatchVerdict.NoClient, "the site has no client for it"));
            else if (facts.CheckPass == 2)
                site.Reasons.Add(new PatchReason { Verdict = PatchVerdict.NoClient, Name = "Client check failed", Text = "its client's last health check failed" });
            else if (facts.ActiveStatus == 0)
                site.Reasons.Add(new PatchReason { Verdict = PatchVerdict.NoClient, Name = "Client inactive", Text = "the site counts its client as inactive" });
            else
            {
                List<PatchUpdate> updates = new List<PatchUpdate>();
                foreach (SiteRequired required in facts.Required)
                {
                    PatchUpdate update = new PatchUpdate { Id = required.CiId.ToString(CultureInfo.InvariantCulture), Kb = required.Kb, Deployed = required.Deployed, Deadline = required.Deployed ? required.Deadline : null };
                    update.Reason = JudgeSiteUpdate(facts, required, update);
                    updates.Add(update);
                }
                foreach (PatchUpdate update in MergeByKb(updates))
                {
                    site.Updates.Add(update);
                    if (!update.LeftOut) site.Reasons.Add(update.Reason);
                }
                if (facts.LastScan.HasValue)
                {
                    int days = (int)(facts.Now - facts.LastScan.Value).TotalDays;
                    if (days >= facts.NotScanningDays)
                        site.Reasons.Add(Reason(PatchVerdict.NotScanning, string.Format(CultureInfo.CurrentCulture, "its last scan finished {0}, {1}",
                            facts.LastScan.Value.ToString("g", CultureInfo.CurrentCulture), ADCleanup.Days(days) + " ago")));
                }
                if (site.Reasons.Count == 0) site.Reasons.Add(Reason(PatchVerdict.Patched, "its last report needs nothing"));
            }
            Finish(site);
            List<DateTime> deadlines = site.Updates.Where(u => u.Deployed && !u.LeftOut && u.Deadline.HasValue).Select(u => u.Deadline.Value).ToList();
            if (deadlines.Count > 0) site.Deadline = deadlines.Min();

            // The site's best reason goes into Why; the verdict itself is that the device couldn't be asked.
            string asOf = facts.LastPolicyRequest.HasValue ? " (as of " + facts.LastPolicyRequest.Value.ToString("g", CultureInfo.CurrentCulture) + ")" : string.Empty;
            site.Why = "The site's last word" + asOf + ": " + site.VerdictName + ", " + site.Why;
            site.Reasons.Insert(0, Reason(PatchVerdict.CantReach, site.Why));
            site.Verdict = PatchVerdict.CantReach;
            site.VerdictName = Name(PatchVerdict.CantReach);
            return site;
        }

        /// <summary>After a time from a deployment in the client's local time, which the console can only read on its own clock.</summary>
        internal const string DeviceTimeNote = " (the device's local time; compared with this computer's clock)";

        private static PatchReason JudgeSiteUpdate(SitePatchFacts facts, SiteRequired required, PatchUpdate update)
        {
            string kb = required.Kb;
            if (!required.Deployed)
            {
                if (required.Superseded || required.Expired)
                {
                    update.LeftOut = true;
                    return Reason(PatchVerdict.NotDeployed, kb + ": not deployed, and " + (required.Expired ? "expired" : "superseded"));
                }
                return Reason(PatchVerdict.NotDeployed, kb + ": required, and no deployment targets it");
            }
            string error = required.Error == 0 ? string.Empty : ": " + ErrorCodes.FormatAndDescribe(required.Error);
            switch (required.Enforcement ?? 0)
            {
                case 10: return Reason(PatchVerdict.ScanDisagrees, kb + ": its last install message says installed, but its last scan says required");
                case 5:
                case 9: return Reason(PatchVerdict.RestartPending, kb + ": waiting for a restart");
                case 6:
                case 11: return Reason(PatchVerdict.InstallFailed, kb + ": failed to install" + (error.Length > 0 ? error : ", no error code"));
                case 4: return Reason(PatchVerdict.WaitingForWindow, kb + ": waiting for a maintenance window");
                case 14: return Reason(PatchVerdict.Content, kb + ": failed to download" + error);
                case 2:
                case 12:
                case 13: return Reason(PatchVerdict.Content, kb + ": " + (required.Enforcement == 13 ? "downloaded, not yet installed" : "waiting for its content"));
                case 1:
                case 3:
                case 7:
                case 8: return Reason(PatchVerdict.InProgress, kb + ": " + (required.Enforcement == 8 ? "installing" : required.Enforcement == 7 ? "pending installation" : required.Enforcement == 3 ? "waiting for another installation" : "install started"));
            }
            if (required.ContentProvisioned == false) return Reason(PatchVerdict.Content, kb + ": its content isn't in any deployment package");
            if (!required.Started) return Reason(PatchVerdict.NotDueYet, kb + ": its deployment hasn't started yet" + (required.StartDeviceTime ? DeviceTimeNote : string.Empty));
            if (!required.Deadline.HasValue) return Reason(PatchVerdict.AvailableOnly, kb + ": deployed as available (no deadline)");
            string deadline = required.Deadline.Value.ToString("g", CultureInfo.CurrentCulture) + (required.DeadlineDeviceTime ? DeviceTimeNote : string.Empty);
            if (required.Deadline.Value > facts.Now) return Reason(PatchVerdict.NotDueYet, kb + ": deadline " + deadline);
            return Reason(PatchVerdict.Overdue, kb + ": deadline passed " + deadline + ", and no install has started");
        }

        /// <summary>
        /// Puts the reasons highest first, and makes the highest the verdict. Why is its text, "(+N more)" for other
        /// updates with the same verdict, and the other verdicts found, with how many of each.
        /// </summary>
        private static PatchAnswer Finish(PatchAnswer answer)
        {
            List<PatchReason> sorted = answer.Reasons.Select((r, i) => new { r, i }).OrderBy(x => (int)x.r.Verdict).ThenBy(x => x.i).Select(x => x.r).ToList();
            answer.Reasons.Clear();
            answer.Reasons.AddRange(sorted);
            PatchReason top = sorted[0];
            answer.Verdict = top.Verdict;
            answer.VerdictName = top.Name;
            int same = sorted.Count(r => r.Verdict == top.Verdict) - 1;
            string why = top.Text + (same > 0 ? string.Format(CultureInfo.CurrentCulture, " (+{0} more)", same) : string.Empty);
            List<string> others = sorted.Where(r => r.Verdict != top.Verdict).GroupBy(r => r.Verdict)
                .Select(g => g.Count() == 1 ? Name(g.Key) : string.Format(CultureInfo.CurrentCulture, "{0} ({1})", Name(g.Key), g.Count())).ToList();
            answer.Why = others.Count == 0 ? why : why + "; also: " + string.Join(", ", others);
            return answer;
        }

        /// <summary>One device's answer as columns that sort and export like Quick Status's.</summary>
        internal static DeviceColumns Columns(PatchAnswer answer)
        {
            bool site = answer.Source == SiteSource;
            DeviceColumns columns = new DeviceColumns { Status = site ? answer.Offline ?? "Offline" : "Online" };
            columns.Add("Verdict", answer.VerdictName, (int)answer.Verdict);
            columns.Add("Why", answer.Why);
            int deployed = answer.Updates.Count(u => u.Deployed && !u.LeftOut), notDeployed = answer.Updates.Count(u => !u.Deployed && !u.LeftOut), leftOut = answer.Updates.Count(u => u.LeftOut);
            columns.Add("Missing", MissingText(deployed, notDeployed, leftOut), deployed + notDeployed);
            columns.Add("Deadline (device time)", answer.Deadline?.ToString("g", CultureInfo.CurrentCulture), answer.Deadline.HasValue ? (IComparable)answer.Deadline.Value : null);
            columns.Add("Last scan", site ? (answer.LastScan.HasValue ? answer.LastScan.Value.ToString("g", CultureInfo.CurrentCulture) + " (site)" : "Unknown (offline)")
                : answer.LastScan?.ToString("g", CultureInfo.CurrentCulture) ?? (answer.Verdict <= PatchVerdict.UpdatesOff ? null : "Never"),
                answer.LastScan.HasValue ? (IComparable)answer.LastScan.Value : null);
            columns.Add("Source", SourceText(answer));
            columns.Summary = columns.Status + "; " + string.Join("; ", columns.Cells.Where(c => c.Text.Length > 0).Select(c => c.Column + ": " + c.Text));
            return columns;
        }

        internal static string MissingText(int deployed, int notDeployed, int leftOut)
        {
            string text = deployed + notDeployed == 0 ? "None" : string.Format(CultureInfo.CurrentCulture, "{0} deployed, {1} not deployed", deployed, notDeployed);
            return leftOut == 0 ? text : text + string.Format(CultureInfo.CurrentCulture, " (+{0} superseded or expired, left out)", leftOut);
        }

        private static string SourceText(PatchAnswer answer)
        {
            string source = answer.Source == SiteSource && answer.AsOf.HasValue ? "Site as of " + answer.AsOf.Value.ToString("g", CultureInfo.CurrentCulture) : answer.Source;
            return answer.Notes.Count == 0 ? source : source + "; " + string.Join("; ", answer.Notes);
        }

        internal static string Name(PatchVerdict verdict)
        {
            switch (verdict)
            {
                case PatchVerdict.CantReach: return "Can't reach";
                case PatchVerdict.NoClient: return "No client";
                case PatchVerdict.UpdatesOff: return "Updates turned off";
                case PatchVerdict.NotScanning: return "Not scanning";
                case PatchVerdict.RestartPending: return "Restart pending";
                case PatchVerdict.ScanDisagrees: return "Scan disagrees with Windows";
                case PatchVerdict.InstallFailed: return "Install failed";
                case PatchVerdict.WaitingForWindow: return "Waiting for a maintenance window";
                case PatchVerdict.Content: return "Content";
                case PatchVerdict.InProgress: return "In progress";
                case PatchVerdict.Overdue: return "Overdue, not started";
                case PatchVerdict.NotDueYet: return "Not due yet";
                case PatchVerdict.AvailableOnly: return "Available only";
                case PatchVerdict.NotDeployed: return "Not deployed";
                default: return "Patched";
            }
        }

        private static PatchReason Reason(PatchVerdict verdict, string text) => new PatchReason { Verdict = verdict, Name = Name(verdict), Text = text };

        /// <summary>
        /// A client whose service isn't running, and what to do. Restart SMS Agent Host Service starts a stopped service
        /// and leaves any other state alone (ClientActions.RestartServiceAsync), so only a stopped one is pointed at it.
        /// CcmExec starts late on purpose (automatic, delayed start): DEV02's came up 2 minutes after Windows (December 1).
        /// </summary>
        internal static string ClientServiceText(string state, string startMode)
        {
            const string service = "Its ConfigMgr client service (SMS Agent Host) ";
            if (string.Equals(state, "Stopped", StringComparison.OrdinalIgnoreCase))
            {
                if (string.Equals(startMode, "Disabled", StringComparison.OrdinalIgnoreCase))
                    return service + "is stopped and disabled, so nothing starts it: set it back to Automatic (Delayed Start), then " + RestartService;
                return service + "is stopped, so it can't scan or install: " + RestartService + " (or, if Windows has just started, ask again in a few minutes: it starts late on purpose)";
            }
            if (string.Equals(state, "Start Pending", StringComparison.OrdinalIgnoreCase)) return service + "is still starting: ask again in a minute";
            if (string.Equals(state, "Stop Pending", StringComparison.OrdinalIgnoreCase)) return service + "is stopping: ask again in a minute";
            return service + "isn't running (" + state + ")";
        }

        /// <summary>
        /// A client time as the device's clock shows it: the digits, whatever the marker. The client marks its policy's
        /// times "+***" and its agent's and service windows' "+000", but both are local: DEV01's agent wrote "no deadline"
        /// as 19691231180000+000, which is 1970 UTC on a clock 6 hours behind. Null for none (before 2000).
        /// </summary>
        internal static DateTime? DeviceClock(object dmtf)
        {
            string text = dmtf as string;
            if (text == null || text.Length < 14) return null;
            if (!DateTime.TryParseExact(text.Substring(0, 14), "yyyyMMddHHmmss", CultureInfo.InvariantCulture, DateTimeStyles.None, out DateTime clock)) return null;
            return clock.Year >= 2000 ? clock : (DateTime?)null;
        }

        private static int Number(object value)
        {
            if (value == null) return 0;
            try
            {
                return Convert.ToInt32(value, CultureInfo.InvariantCulture);
            }
            catch (Exception ex) when (ex is FormatException || ex is OverflowException || ex is InvalidCastException)
            {
                return 0;
            }
        }

        private static bool Flag(IResultObject row, string property) => row[property].ObjectValue != null && row[property].BooleanValue;

        private static int? Int(IResultObject row, string property) => row[property].ObjectValue == null ? (int?)null : row[property].IntegerValue;

        private static T Timed<T>(string host, string step, Func<T> read)
        {
            Stopwatch watch = Stopwatch.StartNew();
            try
            {
                return read();
            }
            finally
            {
                LogTime(host, step, watch.Elapsed);
            }
        }

        private static void Timed(string host, string step, Action read) => Timed(host, step, () => { read(); return true; });

        /// <summary>How long one step took on one device: every step at Debug, and at Info when it's slow.</summary>
        private static void LogTime(string host, string step, TimeSpan took)
        {
            if (took >= SlowStep)
                log.InfoFormat("Why isn't it patched on {0}: {1} took {2:0.0} seconds", host, step, took.TotalSeconds);
            else if (log.IsDebugEnabled)
                log.DebugFormat("Why isn't it patched on {0}: {1} took {2} ms", host, step, (long)took.TotalMilliseconds);
        }
    }
}
