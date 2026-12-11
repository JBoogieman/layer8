using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Management;

namespace Layer8.Device
{
    /// <summary>
    /// System Information's Client Settings tab (1.5): what the device's ConfigMgr client actually got, from its own
    /// policy (root\ccm\Policy\Machine\ActualConfig), one row per setting, with the client setting that gave it. "Which
    /// client setting won?" is worked out on the site the way ConfigMgr does: of the custom device settings deployed to
    /// a collection the device is in, the one with the lowest priority number that configures the area wins, otherwise
    /// Default Client Settings. Read-only: queries on the device and the site.
    /// </summary>
    internal sealed class ClientSettingsReader
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(ClientSettingsReader));
        private const string ActualConfig = @"ccm\Policy\Machine\ActualConfig";
        internal const string DefaultSettings = "Default Client Settings";

        private readonly ConnectionManagerBase site;
        private readonly int resourceId;

        public ClientSettingsReader(ConnectionManagerBase site, int resourceId)
        {
            this.site = site;
            this.resourceId = resourceId;
        }

        /// <summary>One area of the client settings: its name as the console's settings dialog has it, and its class on the site.</summary>
        internal sealed class Area
        {
            public Area(string name, string siteClass)
            {
                Name = name;
                SiteClass = siteClass;
            }

            public string Name { get; }
            public string SiteClass { get; }
        }

        // The areas the tab shows, in the console's order, with the SMS Provider class each custom setting carries in
        // its AgentConfigurations when it configures that area (the classes under SMS_ClientAgentConfig_BaseClass on
        // CM01, Dec 9). Client cache settings are SMS_WinPEPeerCacheConfig, the peer cache class, which holds the cache size too.
        internal static readonly Area ClientPolicy = new Area("Client Policy", "SMS_PolicyAgentConfig");
        internal static readonly Area ComputerAgent = new Area("Computer Agent", "SMS_ConfigMgrClientAgentConfig");
        internal static readonly Area Restart = new Area("Computer Restart", "SMS_ClientRestartAgentConfig");
        internal static readonly Area Updates = new Area("Software Updates", "SMS_SoftwareUpdatesAgentConfig");
        internal static readonly Area SoftwareCenter = new Area("Software Center", "SMS_SoftwareCenterConfig");
        internal static readonly Area Hardware = new Area("Hardware Inventory", "SMS_HardwareInventoryAgentConfig");
        internal static readonly Area Software = new Area("Software Inventory", "SMS_SoftwareInventoryAgentConfig");
        internal static readonly Area RemoteTools = new Area("Remote Tools", "SMS_RemoteToolsAgentConfig");
        internal static readonly Area Power = new Area("Power Management", "SMS_PowerAgentConfig");
        internal static readonly Area Cache = new Area("Client Cache Settings", "SMS_WinPEPeerCacheConfig");
        internal static readonly Area EndpointProtection = new Area("Endpoint Protection", "SMS_EndpointProtectionAgentConfig");
        internal static readonly Area Bits = new Area("Background Intelligent Transfer", "SMS_BITS2Config");
        internal static readonly Area Compliance = new Area("Compliance Settings", "SMS_DCMAgentConfig");
        internal static readonly Area Metering = new Area("Software Metering", "SMS_SoftwareMeteringAgentConfig");

        // The client's schedules (CCM_Scheduler_ScheduledMessage), by the IDs its client actions use.
        private const string PolicySchedule = "{00000000-0000-0000-0000-000000000021}";
        private const string HardwareSchedule = "{00000000-0000-0000-0000-000000000001}";
        private const string SoftwareSchedule = "{00000000-0000-0000-0000-000000000002}";
        private const string ScanSchedule = "{00000000-0000-0000-0000-000000000113}";
        private const string ReevaluationSchedule = "{00000000-0000-0000-0000-000000000108}";

        /// <summary>The note on a device without the ConfigMgr client, such as a site server.</summary>
        internal const string NoClient = "this device doesn't have the ConfigMgr client";

        public InfoTable Read(string host)
        {
            InfoTable table = new InfoTable("Area", "Setting", "Value", "From");
            ManagementScope policy;
            try
            {
                policy = Utility.GetWMIScope(host, ActualConfig);
            }
            catch (ManagementException ex) when (ClientActions.IsNoClient(ex))
            {
                table.Note = NoClient;
                return table;
            }

            Dictionary<string, ManagementBaseObject> config = new Dictionary<string, ManagementBaseObject>(StringComparer.OrdinalIgnoreCase);
            Dictionary<string, string[]> schedules = new Dictionary<string, string[]>(StringComparer.OrdinalIgnoreCase);
            try
            {
                foreach (string name in new[] { "CCM_ClientAgentConfig", "CCM_RebootSettings", "CCM_SoftwareUpdatesClientConfig", "CCM_SoftwareCenterClientConfig",
                                                "CCM_HardwareInventoryClientConfig", "CCM_SoftwareInventoryClientConfig", "CCM_RemoteToolsConfig",
                                                "CCM_PowerManagementClientConfig", "CCM_SuperPeerClientConfig", "CCM_EndpointProtectionClientConfig",
                                                "CCM_Service_BITS2Configuration", "CCM_ConfigurationManagementClientConfig", "CCM_SoftwareMeteringClientConfig" })
                {
                    List<ManagementObject> found;
                    try
                    {
                        found = SystemInfoReader.Query(policy, "SELECT * FROM " + name);
                    }
                    catch (ManagementException ex) when (ClientActions.IsNoClient(ex))
                    {
                        // A site server without the client has part of root\ccm from its management point, but not
                        // the client's own policy classes. Any other class missing just leaves its rows blank.
                        if (name == "CCM_ClientAgentConfig")
                        {
                            table.Note = NoClient;
                            return table;
                        }
                        log.Warn("Client Settings: " + host + " has no " + name, ex);
                        continue;
                    }
                    for (int i = 1; i < found.Count; i++) found[i].Dispose();
                    if (found.Count > 0) config[name] = found[0];
                }
                foreach (ManagementObject schedule in SystemInfoReader.Query(policy, "SELECT ScheduledMessageID, Triggers FROM CCM_Scheduler_ScheduledMessage"))
                {
                    using (schedule)
                    {
                        string id = schedule["ScheduledMessageID"] as string;
                        if (id != null) schedules[id] = schedule["Triggers"] as string[] ?? new string[0];
                    }
                }

                List<Row> rows = Rows(config, schedules, CacheSize(host));
                List<string> notes = new List<string>();
                SiteAnswer answer = ReadSite(host, notes);
                foreach (Row row in rows)
                {
                    string from = row.From ?? (answer == null ? "-" : answer.Winner(row.Area));
                    table.Add(row.Area.Name, row.Setting, row.Value, from);
                }

                string stale = answer == null ? null : StaleNote(host, answer);
                if (stale != null) notes.Insert(0, stale);
                notes.Add("device settings only: user settings and co-managed workloads aren't shown");
                table.Note = string.Join("; ", notes);
                return table;
            }
            finally
            {
                foreach (ManagementBaseObject instance in config.Values) instance.Dispose();
            }
        }

        /// <summary>One row before its From is known.</summary>
        internal sealed class Row
        {
            public Area Area;
            public string Setting, Value;
            /// <summary>Set only where the value doesn't come from client settings at all.</summary>
            public string From;
        }

        /// <summary>From on the cache size when client settings don't configure it: the client keeps its own.</summary>
        internal const string ClientsOwn = "The client (not set by client settings)";

        /// <summary>The rows, from the client's policy instances and schedules. An area the client has no policy for shows "Not set".</summary>
        internal static List<Row> Rows(IDictionary<string, ManagementBaseObject> config, IDictionary<string, string[]> schedules, double? cacheMB)
        {
            List<Row> rows = new List<Row>();
            void Add(Area area, string setting, string value) => rows.Add(new Row { Area = area, Setting = setting, Value = value ?? "Not set" });
            object Get(string cls, string property) => config.TryGetValue(cls, out ManagementBaseObject o) ? o[property] : null;
            string Schedule(string id) => schedules.TryGetValue(id, out string[] triggers) ? ScheduleText(triggers) : null;

            Add(ClientPolicy, "Polling interval", Schedule(PolicySchedule));

            Add(ComputerAgent, "Organization name", Text(Get("CCM_ClientAgentConfig", "BrandingTitle")) ?? (config.ContainsKey("CCM_ClientAgentConfig") ? "(none)" : null));
            Add(ComputerAgent, "Reminder before a deadline, over 24 hours", Seconds(Get("CCM_ClientAgentConfig", "ReminderInterval")));
            Add(ComputerAgent, "Reminder before a deadline, under 24 hours", Seconds(Get("CCM_ClientAgentConfig", "DayReminderInterval")));
            Add(ComputerAgent, "Reminder before a deadline, under 1 hour", Seconds(Get("CCM_ClientAgentConfig", "HourReminderInterval")));

            Add(Restart, "Restart countdown", Seconds(Get("CCM_RebootSettings", "RebootCountdown")));
            Add(Restart, "Final countdown window (can't be hidden)", Seconds(Get("CCM_RebootSettings", "RebootCountdownFinalWindow")));

            Add(Updates, "Enabled", YesNo(Get("CCM_SoftwareUpdatesClientConfig", "Enabled")));
            Add(Updates, "Scan schedule", Schedule(ScanSchedule));
            Add(Updates, "Deployment re-evaluation", Schedule(ReevaluationSchedule));
            Add(Updates, "Express installation files", YesNo(Get("CCM_SoftwareUpdatesClientConfig", "EnableExpressUpdates")));
            Add(Updates, "Third-party updates", YesNo(Get("CCM_SoftwareUpdatesClientConfig", "EnableThirdPartyUpdates")));

            Add(SoftwareCenter, "Company name", Text(Get("CCM_SoftwareCenterClientConfig", "SCBrandingString")) ?? (config.ContainsKey("CCM_SoftwareCenterClientConfig") ? "(none)" : null));

            Add(Hardware, "Enabled", YesNo(Get("CCM_HardwareInventoryClientConfig", "Enabled")));
            Add(Hardware, "Schedule", Schedule(HardwareSchedule));
            Add(Software, "Enabled", YesNo(Get("CCM_SoftwareInventoryClientConfig", "Enabled")));
            Add(Software, "Schedule", Schedule(SoftwareSchedule));

            Add(RemoteTools, "Remote Control enabled", YesNo(Get("CCM_RemoteToolsConfig", "Enabled")));
            Add(RemoteTools, "Asks the user for permission", YesNo(Get("CCM_RemoteToolsConfig", "PermissionRequired")));
            Add(RemoteTools, "Manages Remote Desktop settings", YesNo(Get("CCM_RemoteToolsConfig", "ManageTS")));

            Add(Power, "Enabled", YesNo(Get("CCM_PowerManagementClientConfig", "Enabled")));
            Add(Power, "Users can opt out", YesNo(Get("CCM_PowerManagementClientConfig", "AllowUserToOptOutFromPowerPlan")));
            Add(Power, "Wake-up proxy", YesNo(Get("CCM_PowerManagementClientConfig", "EnableWakeupProxy")));

            // With Configure client cache size off, the size is whatever the client was installed or last set with.
            object configured = Get("CCM_SuperPeerClientConfig", "ConfigureCacheSize");
            Add(Cache, "Cache size", cacheMB.HasValue ? cacheMB.Value.ToString("N0", CultureInfo.CurrentCulture) + " MB" : null);
            if (configured != null && !ClientActions.IsTrue(configured)) rows[rows.Count - 1].From = ClientsOwn;
            Add(Cache, "Configure client cache size", YesNo(configured));
            Add(Cache, "Peer cache source", YesNo(Get("CCM_SuperPeerClientConfig", "CanBeSuperPeer")));

            Add(EndpointProtection, "Managed by ConfigMgr", YesNo(Get("CCM_EndpointProtectionClientConfig", "EnableEP")));

            object limited = Get("CCM_Service_BITS2Configuration", "EnableBitsMaxBandwidth");
            Add(Bits, "Bandwidth limited", YesNo(limited));
            if (ClientActions.IsTrue(limited))
            {
                Add(Bits, "Limited window", string.Format(CultureInfo.CurrentCulture, "{0}:00 to {1}:00",
                    Get("CCM_Service_BITS2Configuration", "MaxBandwidthValidFrom"), Get("CCM_Service_BITS2Configuration", "MaxBandwidthValidTo")));
                Add(Bits, "Rate in the window", Kbps(Get("CCM_Service_BITS2Configuration", "MaxTransferRateOnSchedule")));
                Add(Bits, "Rate outside it", Kbps(Get("CCM_Service_BITS2Configuration", "MaxTransferRateOffSchedule")));
            }

            Add(Compliance, "Enabled", YesNo(Get("CCM_ConfigurationManagementClientConfig", "Enabled")));
            Add(Metering, "Enabled", YesNo(Get("CCM_SoftwareMeteringClientConfig", "Enabled")));
            return rows;
        }

        /// <summary>The cache's size in MB, from the client's own cache settings (root\ccm\SoftMgmtAgent).</summary>
        private static double? CacheSize(string host)
        {
            try
            {
                using (ManagementObject cache = SystemInfoReader.First(Utility.GetWMIScope(host, @"ccm\SoftMgmtAgent"), "SELECT Size FROM CacheConfig"))
                {
                    return cache?["Size"] == null ? (double?)null : Convert.ToDouble(cache["Size"], CultureInfo.InvariantCulture);
                }
            }
            catch (ManagementException ex)
            {
                log.Warn("Client Settings: couldn't read " + host + "'s cache size", ex);
                return null;
            }
        }

        private static string Text(object value)
        {
            string text = (value as string)?.Trim();
            return string.IsNullOrEmpty(text) ? null : text;
        }

        internal static string YesNo(object value)
        {
            if (value == null) return null;
            if (value is bool flag) return flag ? "Yes" : "No";
            string text = Convert.ToString(value, CultureInfo.InvariantCulture)?.Trim();
            if (string.Equals(text, "true", StringComparison.OrdinalIgnoreCase) || text == "1") return "Yes";
            if (string.Equals(text, "false", StringComparison.OrdinalIgnoreCase) || text == "0") return "No";
            return text;
        }

        private static string Kbps(object value) => value == null ? null : Convert.ToString(value, CultureInfo.CurrentCulture) + " Kbps";

        /// <summary>"90 minutes", "4 hours", "2 days" from a number of seconds.</summary>
        internal static string Seconds(object value)
        {
            if (value == null) return null;
            double seconds;
            try
            {
                seconds = Convert.ToDouble(value, CultureInfo.InvariantCulture);
            }
            catch (Exception ex) when (ex is FormatException || ex is InvalidCastException)
            {
                return Convert.ToString(value, CultureInfo.InvariantCulture);
            }
            return Span(TimeSpan.FromSeconds(seconds));
        }

        internal static string Span(TimeSpan span)
        {
            if (span.TotalMinutes < 1) return Plural((int)span.TotalSeconds, "second");
            if (span.TotalDays >= 1 && span.TotalHours % 24 == 0) return Plural((int)span.TotalDays, "day");
            if (span.TotalHours >= 1 && span.TotalMinutes % 60 == 0) return Plural((int)span.TotalHours, "hour");
            return Plural((int)span.TotalMinutes, "minute");
        }

        private static string Plural(int count, string noun) => count.ToString("N0", CultureInfo.CurrentCulture) + " " + (count == 1 ? noun : noun + "s");

        /// <summary>
        /// A client schedule in words, from CCM_Scheduler_ScheduledMessage's Triggers: "SimpleInterval;Minutes=60" or
        /// "SMSSchedule;ScheduleString=0001200000100038" (ConfigMgr's schedule token).
        /// </summary>
        internal static string ScheduleText(string[] triggers)
        {
            if (triggers == null || triggers.Length == 0) return null;
            List<string> parts = new List<string>();
            foreach (string trigger in triggers)
            {
                Dictionary<string, string> fields = trigger.Split(';').Skip(1).Select(f => f.Split(new[] { '=' }, 2)).Where(f => f.Length == 2)
                                                          .GroupBy(f => f[0].Trim(), StringComparer.OrdinalIgnoreCase).ToDictionary(g => g.Key, g => g.First()[1].Trim(), StringComparer.OrdinalIgnoreCase);
                string kind = trigger.Split(';')[0].Trim();
                if (kind.Equals("SimpleInterval", StringComparison.OrdinalIgnoreCase) && fields.TryGetValue("Minutes", out string minutes)
                    && int.TryParse(minutes, NumberStyles.Integer, CultureInfo.InvariantCulture, out int m))
                {
                    parts.Add("Every " + Span(TimeSpan.FromMinutes(m)));
                }
                else if (kind.Equals("SMSSchedule", StringComparison.OrdinalIgnoreCase) && fields.TryGetValue("ScheduleString", out string token))
                {
                    parts.Add(ScheduleToken(token));
                }
                else
                {
                    parts.Add(trigger);
                }
            }
            return string.Join("; ", parts);
        }

        private static readonly string[] WeekDays = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" };
        private static readonly string[] WeekOrder = { "last", "first", "second", "third", "fourth" };

        /// <summary>
        /// ConfigMgr's 16-digit schedule token in words. The low 32 bits hold the kind (bits 19-21) and its fields; the
        /// high ones the start, which a recurring client schedule doesn't need to be read. One token can hold
        /// several schedules (16 digits each); only the first is read.
        /// </summary>
        internal static string ScheduleToken(string token)
        {
            if (string.IsNullOrEmpty(token) || token.Length < 16 || !ulong.TryParse(token.Substring(0, 16), NumberStyles.HexNumber, CultureInfo.InvariantCulture, out ulong value)) return token;
            uint low = (uint)(value & 0xFFFFFFFF);
            switch ((low >> 19) & 0x7)
            {
                case 1:
                    return "Once";
                case 2:
                    int minutes = (int)((low >> 13) & 0x3F), hours = (int)((low >> 8) & 0x1F), days = (int)((low >> 3) & 0x1F);
                    TimeSpan every = new TimeSpan(days, hours, minutes, 0);
                    return every > TimeSpan.Zero ? "Every " + Span(every) : "Every " + token;
                case 3:
                    int day = (int)((low >> 16) & 0x7), weeks = (int)((low >> 13) & 0x7);
                    string dayName = day >= 1 && day <= 7 ? WeekDays[day - 1] : "?";
                    return weeks <= 1 ? "Weekly on " + dayName : "Every " + weeks + " weeks on " + dayName;
                case 4:
                    int weekDay = (int)((low >> 16) & 0x7), months = (int)((low >> 12) & 0xF), order = (int)((low >> 9) & 0x7);
                    string which = order < WeekOrder.Length ? WeekOrder[order] : "?";
                    return string.Format(CultureInfo.InvariantCulture, "The {0} {1} of every {2}", which, weekDay >= 1 && weekDay <= 7 ? WeekDays[weekDay - 1] : "?", months <= 1 ? "month" : months + " months");
                case 5:
                    int date = (int)((low >> 14) & 0x1F), forMonths = (int)((low >> 10) & 0xF);
                    string dateText = date == 0 ? "last day" : "day " + date;
                    return string.Format(CultureInfo.InvariantCulture, "On the {0} of every {1}", dateText, forMonths <= 1 ? "month" : forMonths + " months");
                default:
                    return token;
            }
        }

        // --- Which setting won ---------------------------------------------------------------------------------------

        /// <summary>A custom device setting deployed to one of the device's collections.</summary>
        internal sealed class Deployed
        {
            public string Name;
            public uint Priority;
            public DateTime? ChangedUtc;
            public readonly HashSet<string> Areas = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        }

        /// <summary>The site's answer for the device: its deployed custom settings and when Default Client Settings last changed.</summary>
        internal sealed class SiteAnswer
        {
            public readonly List<Deployed> Settings = new List<Deployed>();
            public DateTime? DefaultChangedUtc;

            /// <summary>The setting that wins an area: the lowest priority number that configures it, else the default.</summary>
            public string Winner(Area area) => WinningSetting(area)?.Name ?? DefaultSettings;

            public Deployed WinningSetting(Area area) => Settings.Where(s => s.Areas.Contains(area.SiteClass)).OrderBy(s => s.Priority).FirstOrDefault();
        }

        /// <summary>Reads the site's side, or returns null (From shows "-") when there's no site connection or it can't be read.</summary>
        private SiteAnswer ReadSite(string host, List<string> notes)
        {
            if (site == null || resourceId <= 0)
            {
                notes.Add("From needs the site: open this from the device's menu");
                return null;
            }
            try
            {
                SiteAnswer answer = new SiteAnswer();
                HashSet<string> collections = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                using (IResultObject members = site.QueryProcessor.ExecuteQuery("SELECT CollectionID FROM SMS_FullCollectionMembership WHERE ResourceID = " + resourceId.ToString(CultureInfo.InvariantCulture)))
                {
                    foreach (IResultObject member in members) collections.Add(member["CollectionID"].StringValue);
                }

                HashSet<string> settingIds = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                using (IResultObject assignments = site.QueryProcessor.ExecuteQuery("SELECT ClientSettingsID, CollectionID FROM SMS_ClientSettingsAssignment"))
                {
                    foreach (IResultObject assignment in assignments)
                    {
                        if (collections.Contains(assignment["CollectionID"].StringValue)) settingIds.Add(assignment["ClientSettingsID"].StringValue);
                    }
                }

                foreach (string id in settingIds)
                {
                    // Digits only: it becomes part of a query.
                    if (!uint.TryParse(id, NumberStyles.None, CultureInfo.InvariantCulture, out uint number)) continue;
                    using (IResultObject found = site.QueryProcessor.ExecuteQuery("SELECT * FROM SMS_ClientSettings WHERE SettingsID = " + number.ToString(CultureInfo.InvariantCulture)))
                    {
                        foreach (IResultObject setting in found)
                        {
                            // Type 1 is device settings, 2 user settings, which this tab doesn't show.
                            if (setting["Type"].IntegerValue != 1) continue;
                            if (setting["Enabled"].ObjectValue != null && !setting["Enabled"].BooleanValue) continue;
                            setting.Get();   // AgentConfigurations is lazy
                            Deployed deployed = new Deployed
                            {
                                Name = HealthCheck.SiteText(setting, "Name") ?? id,
                                Priority = (uint)setting["Priority"].IntegerValue,
                                ChangedUtc = HealthCheck.SiteUtc(setting, "DateModified"),
                            };
                            foreach (IResultObject agent in setting.GetArrayItems("AgentConfigurations")) deployed.Areas.Add(agent.ObjectClass);
                            answer.Settings.Add(deployed);
                        }
                    }
                }

                using (IResultObject defaults = site.QueryProcessor.ExecuteQuery("SELECT * FROM SMS_ClientSettingsDefault"))
                {
                    foreach (IResultObject setting in defaults) answer.DefaultChangedUtc = HealthCheck.SiteUtc(setting, "DateModified");
                }
                return answer;
            }
            catch (Exception ex) when (ex is SmsException || ex is ManagementException || ex is InvalidOperationException)
            {
                log.Warn("Client Settings: couldn't read the site's client settings for " + host, ex);
                notes.Add("couldn't read the site's client settings, so From shows -");
                return null;
            }
        }

        /// <summary>
        /// "Older than the site's" when a setting the device gets changed after the client last asked for policy: the
        /// client's last machine policy request (CCM_Scheduler_History) against each winning setting's last change.
        /// </summary>
        private static string StaleNote(string host, SiteAnswer answer)
        {
            DateTime? asked = LastPolicyRequest(host);
            if (!asked.HasValue) return null;
            DateTime askedUtc = asked.Value.ToUniversalTime();
            List<(string Name, DateTime Changed)> changes = answer.Settings.Where(s => s.ChangedUtc.HasValue).Select(s => (s.Name, s.ChangedUtc.Value)).ToList();
            if (answer.DefaultChangedUtc.HasValue) changes.Add((DefaultSettings, answer.DefaultChangedUtc.Value));
            var newer = changes.Where(c => c.Changed > askedUtc).OrderByDescending(c => c.Changed).FirstOrDefault();
            return newer.Name == null ? null : StaleText(asked.Value, newer.Name, newer.Changed.ToLocalTime());
        }

        internal static string StaleText(DateTime askedLocal, string setting, DateTime changedLocal)
        {
            return string.Format(CultureInfo.CurrentCulture,
                "older than the site's: the client last asked for policy at {0:g}, and {1} changed at {2:g}. Run Machine Policy (Client Actions) to bring it in",
                askedLocal, setting, changedLocal);
        }

        /// <summary>When the client last ran its machine policy request, or null when it can't be read.</summary>
        private static DateTime? LastPolicyRequest(string host)
        {
            try
            {
                using (ManagementObject history = SystemInfoReader.First(Utility.GetWMIScope(host, @"ccm\Scheduler"),
                    "SELECT LastTriggerTime FROM CCM_Scheduler_History WHERE ScheduleID = '" + PolicySchedule + "' AND UserSID = 'Machine'"))
                {
                    return ClientActions.ToDateTime(history?["LastTriggerTime"]);
                }
            }
            catch (ManagementException ex)
            {
                log.Warn("Client Settings: couldn't read " + host + "'s last policy request", ex);
                return null;
            }
        }
    }
}
