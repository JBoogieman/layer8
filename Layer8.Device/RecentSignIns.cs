using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Diagnostics.Eventing.Reader;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Management;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text.RegularExpressions;

namespace Layer8.Device
{
    /// <summary>
    /// One person on Recent Sign-ins: who, how (at the keyboard or over Remote Desktop, and from where), when they
    /// last signed in and were last seen, and how much (sign-ins and days active) since the answer's Since.
    /// </summary>
    internal sealed class SignInPerson
    {
        /// <summary>DOMAIN\name, as Windows wrote it. A local account's domain is the device's name.</summary>
        public string User;
        public bool LocalAccount;
        public bool Keyboard, RemoteDesktop;
        /// <summary>The Remote Desktop clients they came from, most recent first.</summary>
        public readonly List<string> Addresses = new List<string>();
        public DateTime? LastSignIn, LastSeen;
        public int SignIns, DaysActive;
        /// <summary>
        /// Only for someone the logs don't reach: when Windows last loaded their profile. Never shown as a sign-in,
        /// because remoting loads profiles too.
        /// </summary>
        public DateTime? ProfileLoaded;
        /// <summary>Where the row came from: the logs it was read from, "Profile", or one of the site's records.</summary>
        public string Source;
        /// <summary>The site's answer only: user device affinity names them.</summary>
        public bool Affinity;

        public string How => Keyboard && RemoteDesktop ? "Keyboard and Remote Desktop" : Keyboard ? "Keyboard" : RemoteDesktop ? "Remote Desktop" : null;
    }

    /// <summary>One device's answer: its people, how far back it reaches, and where it came from.</summary>
    internal sealed class SignInAnswer
    {
        public readonly List<SignInPerson> People = new List<SignInPerson>();
        /// <summary>
        /// How far back the answer reaches: the earliest event read from the log the sign-ins came from. Null for the
        /// site's answer, which has no such thing.
        /// </summary>
        public DateTime? Since;
        /// <summary>"Device" (its event logs), "Device (WMI)" (its Security log over WMI) or "Site".</summary>
        public string Source;
        /// <summary>The site's answer only: the site's last heartbeat from the device (LastDDR), in local time.</summary>
        public DateTime? AsOf;
        /// <summary>The site's answer only: why the device's own records couldn't be read ("Offline: ...").</summary>
        public string Offline;
        /// <summary>What couldn't be read, and anything else the answer should say ("Security log: access denied, so no unlocks").</summary>
        public readonly List<string> Notes = new List<string>();
    }

    /// <summary>One event about a person, already sorted: a sign-in, or only a sign that they were there.</summary>
    internal sealed class SignInEvent
    {
        /// <param name="address">
        /// What the event says about how: LOCAL for the keyboard, a client's address for Remote Desktop ("-" when a
        /// Remote Desktop sign-in doesn't give one), or null when the event doesn't say.
        /// </param>
        public SignInEvent(DateTime time, string user, bool signIn, string address, string log)
        {
            Time = time;
            User = user;
            SignIn = signIn;
            Log = log;
            address = address?.Trim();
            if (string.Equals(address, "LOCAL", StringComparison.OrdinalIgnoreCase))
            {
                Remote = false;
            }
            else if (!string.IsNullOrEmpty(address))
            {
                Remote = true;
                Address = address == "-" ? null : address;
            }
        }

        public DateTime Time { get; }
        public string User { get; }
        public bool SignIn { get; }
        /// <summary>True for Remote Desktop, false for the keyboard, null when the event doesn't say.</summary>
        public bool? Remote { get; }
        public string Address { get; }
        /// <summary>The log it came from, for the person's Source.</summary>
        public string Log { get; }
    }

    /// <summary>The fields of one 4624 ("An account was successfully logged on") that the rules use.</summary>
    internal sealed class LogonRecord
    {
        public DateTime Time;
        public string Sid, User, LogonProcess, Address, VirtualAccount;
        public ulong LogonId, LinkedLogonId;
        public int LogonType;

        /// <summary>
        /// A 4624's fields by position, as the event log reader (EventRecord.Properties) or WMI (InsertionStrings) gives
        /// them. Positions 0 to 21 never move. Version 3 (28 fields) adds RemoteCredentialGuard at 22, which pushes
        /// VirtualAccount and TargetLinkedLogonId from 24 and 25 (version 2, 27 fields) to 25 and 26: the
        /// Security-Auditing provider's manifest on DEV01, and every sign-in on both lab clients was version 3. Versions
        /// before Windows 10 don't have them at all: null.
        /// </summary>
        internal static LogonRecord From4624(DateTime time, object[] fields)
        {
            if (fields == null || fields.Length < 27) return null;
            int tail = fields.Length >= 28 ? 25 : 24;
            string domain = Text(fields[6]), name = Text(fields[5]);
            return new LogonRecord
            {
                Time = time,
                Sid = Text(fields[4]),
                User = string.IsNullOrEmpty(domain) ? name : domain + "\\" + name,
                LogonId = Id(fields[7]),
                LogonType = (int)Math.Min(Id(fields[8]), int.MaxValue),
                // Padded with spaces in the event ("User32 "), and cut to 8 characters ("Negotiat").
                LogonProcess = Text(fields[9]),
                Address = Text(fields[18]),
                VirtualAccount = Text(fields[tail]),
                LinkedLogonId = Id(fields[tail + 1]),
            };
        }

        /// <summary>A field as text, trimmed; null when it's empty. The event log reader gives a SID as an object.</summary>
        internal static string Text(object value)
        {
            if (value is SecurityIdentifier sid) return sid.Value;
            string text = Convert.ToString(value, CultureInfo.InvariantCulture)?.Trim();
            return string.IsNullOrEmpty(text) ? null : text;
        }

        /// <summary>
        /// A number field: the event log reader gives a number, WMI gives text, and logon IDs come as hex
        /// ("0x5825a5"). 0 when it isn't one.
        /// </summary>
        internal static ulong Id(object value)
        {
            if (value == null) return 0;
            if (value is string text)
            {
                text = text.Trim();
                if (text.StartsWith("0x", StringComparison.OrdinalIgnoreCase))
                    return ulong.TryParse(text.Substring(2), NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out ulong hex) ? hex : 0;
                return ulong.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out ulong number) ? number : 0;
            }
            try
            {
                return Convert.ToUInt64(value, CultureInfo.InvariantCulture);
            }
            catch (Exception ex) when (ex is FormatException || ex is InvalidCastException || ex is OverflowException)
            {
                return 0;
            }
        }
    }

    /// <summary>
    /// Recent Sign-ins' reader: who signed in to a device, how, when last, and how much. Read-only: it reads two event
    /// logs, the registry and the site, and changes nothing anywhere.
    ///
    /// An online device answers from its own records, read through its event log service (what Get-WinEvent
    /// -ComputerName uses), which filters on the device:
    ///   1. The session log (TerminalServices-LocalSessionManager/Operational): sign-ins (21), sign-outs (23),
    ///      disconnects (24) and reconnects (25), at the keyboard or over Remote Desktop with the client's address.
    ///      No auditing needed, and it reaches furthest: back to setup on DEV02.
    ///   2. The Security log: people's unlocks (4624 type 7), the only sign of someone coming back to a keyboard
    ///      session. Its sign-ins are used only when the session log can't be read, so nothing is counted twice.
    ///   3. ProfileList: for people whose last profile load is older than the logs reach.
    /// The event log service's own port is checked first (EventLogPortAnswers): when it doesn't answer but the device
    /// does, the Security log comes over WMI instead (slower, no session log). An offline device gets the site's record, labelled as the site's.
    /// </summary>
    internal static class SignInReader
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(SignInReader));
        /// <summary>A step slower than this is logged with its time at Info, as the Health Dashboard does.</summary>
        private static readonly TimeSpan SlowStep = TimeSpan.FromSeconds(10);

        internal const string SessionLog = "Microsoft-Windows-TerminalServices-LocalSessionManager/Operational";
        private const string SecurityLog = "Security";
        private const string ProfileListKey = @"SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList";

        // People's sign-ins and unlocks, filtered on the device: types 2 (keyboard), 7 (unlock), 10 (Remote Desktop)
        // and 11 (keyboard, cached credentials), with VirtualAccount No (%%1843), which drops Windows' own DWM-* and
        // UMFD-* sessions. 8 events in 0.4 s on DEV02 and 51 in 0.9 s on DEV01, where all four sign-in events over
        // WMI took 12 to 14 s. The event log's XPath has no starts-with, so the SID check is in FromSecurityLog.
        private const string PeopleLogons = "*[System[EventID=4624]] and *[EventData[(Data[@Name='LogonType']='2' or Data[@Name='LogonType']='7' or "
                                          + "Data[@Name='LogonType']='10' or Data[@Name='LogonType']='11') and Data[@Name='VirtualAccount']='%%1843']]";

        // Sign-outs of the same kinds, read only when the Security log supplies the sign-ins (see EndedAtOnce).
        private const string PeopleLogoffs = "*[System[EventID=4634]] and *[EventData[Data[@Name='LogonType']='2' or Data[@Name='LogonType']='10' or Data[@Name='LogonType']='11']]";

        /// <summary>VirtualAccount No, as the event stores it (Yes is %%1842).</summary>
        private const string VirtualAccountNo = "%%1843";

        // Where an answer or a row came from, as the columns and the tab show it.
        internal const string SiteSource = "Site";
        private const string LastUserSource = "Site: last keyboard sign-in";
        private const string AffinitySource = "Site: user device affinity";

        // Domain and local accounts, the only people. Windows' own sessions have S-1-5-90- (DWM) and S-1-5-96- (UMFD)
        // SIDs. Digits only, since a ProfileList SID becomes part of a WMI path.
        private static readonly Regex AccountSid = new Regex(@"^S-1-5-21(-\d+)+\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        // Windows setup's temporary account: DESKTOP-VK8SRNF\defaultuser0 signed in during DEV02's setup (Nov 8).
        private static readonly Regex SetupAccount = new Regex(@"^defaultuser\d+\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        /// <summary>
        /// One device's sign-ins: from the device when it answers, from the site's record when it's offline. The two
        /// are never mixed. With quickCheckMs above 0 the quick offline check (Layer8 Settings) runs first, so an
        /// offline device gets the site's answer in a second or two instead of after the event log service gives up.
        /// A record without a ResourceID (0) has no site answer to fall back on: offline stays offline.
        /// </summary>
        internal static SignInAnswer Read(string host, ConnectionManagerBase connection, int resourceId, int quickCheckMs = 0)
        {
            try
            {
                if (quickCheckMs > 0) ClientActions.EnsureReachable(host, quickCheckMs);
                return ReadDevice(host);
            }
            catch (DeviceOfflineException offline) when (connection != null && resourceId > 0)
            {
                log.InfoFormat("Recent sign-ins on {0}: {1}; the site's record answers instead", host, offline.Message);
                SignInAnswer site = ReadSite(connection, resourceId, host);
                site.Offline = offline.Message;
                return site;
            }
        }

        /// <summary>
        /// The device's own answer. Throws DeviceOfflineException when nothing on the device answers, and an error
        /// when it answers but none of its sign-in records can be read (access denied, say).
        /// </summary>
        internal static SignInAnswer ReadDevice(string host)
        {
            Utility.ComputerName(host);   // a name with \ or .. in it would point somewhere else
            Collected found;
            int limitSeconds = Layer8Settings.ReachableSeconds;
            List<int> ports = null;
            bool? portAnswers = Timed(host, "Event log port", () => EventLogPortAnswers(host, limitSeconds * 1000, out ports));
            if (portAnswers == false)
            {
                // Its firewall lets WMI through but not the event log service (Windows Firewall's "Remote Event Log
                // Management" rules are off by default): straight to WMI, without ever opening that connection.
                string why = string.Format(CultureInfo.InvariantCulture, "the event log service didn't answer on port {0} within {1} s", string.Join(", ", ports), limitSeconds);
                log.InfoFormat("Recent sign-ins on {0}: {1}; reading the Security log over WMI", host, why);
                found = ReadOverWmi(host);
                found.Notes.Add(why + ", so " + OverWmi);
            }
            else
            {
                try
                {
                    found = ReadEventLogs(host);
                }
                catch (EventLogException ex) when (ex.GetType() == typeof(EventLogException))
                {
                    // The event log service didn't answer at all (RPC server unavailable, say), where its port couldn't
                    // be checked first: the device is off, or its firewall blocks that route. A device that answers
                    // anything at all is on, so WMI gets a try. One that doesn't is off, and saying so now saves
                    // waiting out WMI's timeout as well.
                    string why = Why(ex);
                    if (!ClientActions.AnswersAtAll(host)) throw new DeviceOfflineException("Offline: the event log service didn't answer (" + why + ")");
                    log.InfoFormat("Recent sign-ins on {0}: the event log service didn't answer ({1}); reading the Security log over WMI", host, why);
                    found = ReadOverWmi(host);
                    found.Notes.Add("the event log service didn't answer (" + why + "), so " + OverWmi);
                }
            }

            SignInAnswer answer = new SignInAnswer { Source = found.Source, Since = found.Since };
            answer.Notes.AddRange(found.Notes);
            answer.People.AddRange(Summarize(host, found.Events));
            AddProfiles(host, answer, found.Names);
            if (log.IsDebugEnabled)
                log.DebugFormat("Recent sign-ins on {0}: {1} from {2}, since {3}{4}", host, Count(answer.People.Count, "person", "people"), answer.Source,
                    answer.Since.HasValue ? answer.Since.Value.ToString("g", CultureInfo.CurrentCulture) : "(no events)",
                    answer.Notes.Count == 0 ? string.Empty : "; " + string.Join("; ", answer.Notes));
            return answer;
        }

        /// <summary>
        /// Whether the device's event log service answers on its own port, asked before any event log connection is
        /// opened: the process the EventLog service runs in (Win32_Service), the ports that process listens on
        /// (MSFT_NetTCPConnection, Windows 8 and Server 2012 on), and a connect to them, as the quick offline check
        /// connects to 135 and 445. Why: in one process, Windows' event log API makes every remote read wait while one
        /// connection hangs on a device whose firewall drops that port, and blocked devices queue. Probe, Nov 30: DEV02
        /// alone 0.03 s; started a second after CM01 (135 answers, the event log port doesn't) it took 20 s and ended
        /// 6 ms after CM01's 21 s timeout; behind two CM01 sessions, 40 s. Asking first took 0.16 to 0.33 s on DEV01
        /// and DEV02 (ports 49667 and 49669 answered), and CM01's 49666 gave up at the 2 s limit. Null when it can't
        /// tell (the lookup failed or found no port): then the event log service is tried as before.
        /// </summary>
        internal static bool? EventLogPortAnswers(string host, int timeoutMs, out List<int> ports)
        {
            ports = new List<int>();
            try
            {
                uint processId = 0;
                foreach (ManagementObject service in SystemInfoReader.Query(Utility.GetWMIScope(host, "cimv2"), "SELECT ProcessId FROM Win32_Service WHERE Name = 'EventLog'"))
                {
                    using (service) processId = Convert.ToUInt32(service["ProcessId"], CultureInfo.InvariantCulture);
                }
                if (processId == 0) return null;
                string listening = "SELECT LocalPort FROM MSFT_NetTCPConnection WHERE State = 2 AND OwningProcess = " + processId.ToString(CultureInfo.InvariantCulture);
                foreach (ManagementObject connection in SystemInfoReader.Query(Utility.GetWMIScope(host, "StandardCimv2"), listening))
                {
                    using (connection)
                    {
                        int port = Convert.ToInt32(connection["LocalPort"], CultureInfo.InvariantCulture);
                        if (port > 0 && !ports.Contains(port)) ports.Add(port);
                    }
                }
                if (ports.Count == 0) return null;
                return ClientActions.AnyPortAnswers(ClientActions.Resolve(host), ports.ToArray(), timeoutMs);
            }
            catch (Exception ex) when (ex is ManagementException || ex is COMException || ex is UnauthorizedAccessException || ex is DeviceOfflineException)
            {
                if (log.IsDebugEnabled) log.DebugFormat("Recent sign-ins on {0}: couldn't check the event log service's port ({1}); trying it", host, ex.Message.Trim());
                return null;
            }
        }

        /// <summary>What the device's records gave, before it's summed up per person.</summary>
        private sealed class Collected
        {
            public Collected(string source)
            {
                Source = source;
            }

            public string Source { get; }
            public DateTime? Since;
            public readonly List<SignInEvent> Events = new List<SignInEvent>();
            /// <summary>SID to DOMAIN\name, from the Security log: names for ProfileList's SIDs without asking the device.</summary>
            public readonly Dictionary<string, string> Names = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            public readonly List<string> Notes = new List<string>();
        }

        /// <summary>
        /// The session log and the Security log, through the device's event log service. An error that means the
        /// service didn't answer at all (a plain EventLogException) goes back to ReadDevice; a log that answers with
        /// an error (access denied, not there) becomes a note.
        /// </summary>
        private static Collected ReadEventLogs(string host)
        {
            Collected found = new Collected("Device");
            using (EventLogSession session = new EventLogSession(host))
            {
                // The session log first: it's small, so it's also the quickest way to learn whether the device's event
                // log service answers at all.
                List<SignInEvent> sessionEvents = new List<SignInEvent>();
                DateTime? sessionSince = null;
                Exception sessionError = null;
                try
                {
                    sessionSince = Timed(host, "Session log", () => ReadSessionLog(session, sessionEvents));
                    if (!sessionSince.HasValue) found.Notes.Add("the session log is empty, so the sign-ins are the Security log's");
                }
                catch (Exception ex) when (IsLogError(ex))
                {
                    sessionError = ex;
                    found.Notes.Add("session log: " + Why(ex) + ", so the sign-ins are the Security log's");
                    log.Warn(string.Format("Recent sign-ins on {0}: couldn't read the session log", host), ex);
                }
                bool sessionSignIns = sessionSince.HasValue;

                List<LogonRecord> logons = new List<LogonRecord>();
                Dictionary<ulong, DateTime> logoffs = new Dictionary<ulong, DateTime>();
                DateTime? securitySince = null;
                try
                {
                    securitySince = Timed(host, "Security log", () => ReadSecurityLog(session, logons, logoffs, !sessionSignIns));
                }
                catch (Exception ex) when (IsLogError(ex) || (sessionSignIns && ex is EventLogException))
                {
                    if (!sessionSignIns) throw NeitherLog(host, sessionError, ex);
                    found.Notes.Add("Security log: " + Why(ex) + ", so no unlocks");
                    log.Warn(string.Format("Recent sign-ins on {0}: couldn't read the Security log", host), ex);
                }

                found.Events.AddRange(sessionEvents);
                found.Events.AddRange(FromSecurityLog(logons, logoffs, !sessionSignIns, found.Names, "Security log"));
                found.Since = sessionSignIns ? sessionSince : securitySince;
            }
            return found;
        }

        /// <summary>
        /// The session log's events for people (sign-ins 21, sign-outs 23, disconnects 24, reconnects 25), added to
        /// events. Returns how far back it reaches: the earliest time in it, or null when it's empty. The earliest of
        /// every record, so every record is read (DEV01: 596 in 0.26 s, against its 189 sign-in events in 0.08 s; DEV02:
        /// 156 against 16): a clock that went back during setup leaves records out of order. DEV01's first record
        /// says 20:42:15 on Oct 28, its 42nd 18:51:30 (an event 54), and its first sign-in event 18:51:32; reading the
        /// first record and the sign-in events only put Since 2 s late (the regression script's own read found it,
        /// Nov 30). DEV02's first says 14:42 on Nov 8, later ones 13:11.
        /// </summary>
        private static DateTime? ReadSessionLog(EventLogSession session, List<SignInEvent> events)
        {
            DateTime? since = null;
            foreach (EventRecord record in Records(session, SessionLog, "*"))
            {
                using (record)
                {
                    if (!record.TimeCreated.HasValue) continue;
                    DateTime time = record.TimeCreated.Value;
                    if (!since.HasValue || time < since.Value) since = time;
                    if (record.Id != 21 && record.Id != 23 && record.Id != 24 && record.Id != 25) continue;
                    // User (DOMAIN\name), SessionID, and for 21, 24 and 25 Address: LOCAL at the keyboard, otherwise the
                    // Remote Desktop client's address.
                    IList<EventProperty> data = record.Properties;
                    string user = data.Count > 0 ? (data[0].Value as string)?.Trim() : null;
                    if (!IsPerson(user)) continue;
                    string address = data.Count > 2 ? data[2].Value as string : null;
                    switch (record.Id)
                    {
                        case 21:
                            events.Add(new SignInEvent(time, user, true, address, "Session log"));
                            break;
                        case 25:
                            // Reconnected: they're back, and the address says from where (a hand-over between two
                            // Remote Desktop clients is a 24 and a 25 in the same second).
                            events.Add(new SignInEvent(time, user, false, address, "Session log"));
                            break;
                        default:
                            // 23 signed out, 24 disconnected: they were there, and that's all it says.
                            events.Add(new SignInEvent(time, user, false, null, "Session log"));
                            break;
                    }
                }
            }
            return since;
        }

        /// <summary>
        /// The Security log's people (sign-ins and unlocks), and when withLogoffs their sign-outs, by logon ID. Returns
        /// how far back it reaches, or null when it's empty.
        /// </summary>
        private static DateTime? ReadSecurityLog(EventLogSession session, List<LogonRecord> logons, Dictionary<ulong, DateTime> logoffs, bool withLogoffs)
        {
            DateTime? since = OldestEvent(session, SecurityLog);
            if (!since.HasValue) return null;
            foreach (EventRecord record in Records(session, SecurityLog, PeopleLogons))
            {
                using (record)
                {
                    if (!record.TimeCreated.HasValue) continue;
                    DateTime time = record.TimeCreated.Value;
                    if (time < since.Value) since = time;
                    LogonRecord logon = LogonRecord.From4624(time, Values(record));
                    if (logon != null) logons.Add(logon);
                }
            }
            if (withLogoffs)
            {
                foreach (EventRecord record in Records(session, SecurityLog, PeopleLogoffs))
                {
                    using (record)
                    {
                        if (record.TimeCreated.HasValue) AddLogoff(logoffs, Values(record), record.TimeCreated.Value);
                    }
                }
            }
            return since;
        }

        /// <summary>
        /// How many days of the Security log come over WMI. Its time grows with the events it carries, every service's
        /// sign-in included (Nov 30): DEV02's whole log, 20 days and 14,102 events, took 13.7 s, and its last 14 days
        /// 8.1 s; DEV01's, 16 days, 12.9 s and 11.6 s. A Security log at Windows' default 20 MB reaches 2 to 3 weeks
        /// anyway. The event log service's route reads all of both logs: under a second a device.
        /// </summary>
        internal const int WmiDays = 14;

        /// <summary>The note on an answer read over WMI.</summary>
        internal static readonly string OverWmi = string.Format(CultureInfo.InvariantCulture,
            "the last {0} days of the Security log came over WMI, without the session log", WmiDays);

        /// <summary>
        /// The Security log's last WmiDays days over WMI, for a device whose event log service doesn't answer from
        /// outside. WQL can't look inside an event's fields, so every sign-in and sign-out in them comes over the
        /// network and FromSecurityLog's rules sort them here. Win32_NTLogEvent only reads the classic logs, so
        /// there's no session log this way.
        /// </summary>
        private static Collected ReadOverWmi(string host)
        {
            Collected found = new Collected("Device (WMI)");
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            List<LogonRecord> logons = new List<LogonRecord>();
            Dictionary<ulong, DateTime> logoffs = new Dictionary<ulong, DateTime>();
            string from = ManagementDateTimeConverter.ToDmtfDateTime(DateTime.Now.AddDays(-WmiDays));
            Timed(host, "Security log over WMI", () =>
            {
                foreach (ManagementObject entry in SystemInfoReader.Query(cimv2,
                    "SELECT EventCode, InsertionStrings, TimeGenerated FROM Win32_NTLogEvent WHERE Logfile = 'Security' AND (EventCode = 4624 OR EventCode = 4634) "
                    + "AND TimeGenerated >= '" + from + "'"))
                {
                    using (entry)
                    {
                        DateTime? time = ClientActions.ToDateTime(entry["TimeGenerated"]);
                        string[] fields = entry["InsertionStrings"] as string[];
                        if (!time.HasValue || fields == null) continue;
                        // Services sign in all the time, so the oldest of these is about where the log, or the
                        // WmiDays read, starts.
                        if (!found.Since.HasValue || time.Value < found.Since.Value) found.Since = time;
                        if (Convert.ToInt32(entry["EventCode"], CultureInfo.InvariantCulture) == 4624)
                            logons.Add(LogonRecord.From4624(time.Value, fields));
                        else
                            AddLogoff(logoffs, fields, time.Value);
                    }
                }
            });
            found.Events.AddRange(FromSecurityLog(logons, logoffs, true, found.Names, "Security log over WMI"));
            return found;
        }

        /// <summary>
        /// The Security log's people as events, by the rules the lab's logs showed (Nov 30). Kept: S-1-5-21- SIDs that
        /// aren't virtual accounts, logged by User32. One of each split-token pair. Unlocks (type 7) always, as a sign
        /// someone was there; sign-ins (2, 10, 11) only when signIns, and not the ones with no session behind them.
        /// names gets each kept SID's DOMAIN\name.
        /// </summary>
        internal static List<SignInEvent> FromSecurityLog(IEnumerable<LogonRecord> logons, IDictionary<ulong, DateTime> logoffs, bool signIns,
                                                          IDictionary<string, string> names, string logName)
        {
            List<SignInEvent> events = new List<SignInEvent>();
            HashSet<ulong> kept = new HashSet<ulong>();
            foreach (LogonRecord logon in logons.Where(l => l != null).OrderBy(l => l.Time))
            {
                // People only. The XPath already asks for VirtualAccount No, but WMI can't, so it's checked here too.
                if (!IsAccountSid(logon.Sid) || logon.VirtualAccount != VirtualAccountNo) continue;
                // An unlock is logged twice in the same second, by User32 (svchost.exe) and by lsass.exe ("Negotiat"):
                // keep User32's. A person's sign-in at the keyboard or over Remote Desktop is User32's too.
                if (!string.Equals(logon.LogonProcess, "User32", StringComparison.OrdinalIgnoreCase)) continue;
                if (!IsPerson(logon.User)) continue;
                // UAC's split token: an admin's sign-in (other than the built-in Administrator's) is two logons in the
                // same second, linked to each other. Keep the first; the second names the first as its linked logon.
                if (logon.LinkedLogonId != 0 && kept.Contains(logon.LinkedLogonId)) continue;
                kept.Add(logon.LogonId);
                if (names != null) names[logon.Sid] = logon.User;

                if (logon.LogonType == 7)
                {
                    // Unlocked: they came back. At the keyboard this is the only sign of it; the session log doesn't see it.
                    events.Add(new SignInEvent(logon.Time, logon.User, false, null, logName));
                }
                else if (signIns && !EndedAtOnce(logon, logoffs))
                {
                    string address = logon.LogonType == 10 ? logon.Address ?? "-" : "LOCAL";
                    events.Add(new SignInEvent(logon.Time, logon.User, true, address, logName));
                }
            }
            return events;
        }

        /// <summary>
        /// A sign-in with no session behind it: it and its linked half both signed out within a second. DEV02 had one on
        /// Nov 20 at 15:15:37: both halves out within 9 ms, from the same process as a real sign-in (svchost.exe), and
        /// nothing in the session log.
        /// </summary>
        internal static bool EndedAtOnce(LogonRecord logon, IDictionary<ulong, DateTime> logoffs)
        {
            return Ended(logon.LogonId) && (logon.LinkedLogonId == 0 || Ended(logon.LinkedLogonId));

            bool Ended(ulong id) => logoffs != null && logoffs.TryGetValue(id, out DateTime off) && Math.Abs((off - logon.Time).TotalSeconds) <= 1;
        }

        /// <summary>A 4634's logon ID (field 3) and when it signed out; the first sign-out wins.</summary>
        internal static void AddLogoff(IDictionary<ulong, DateTime> logoffs, object[] fields, DateTime time)
        {
            if (fields == null || fields.Length < 4) return;
            ulong id = LogonRecord.Id(fields[3]);
            if (id != 0 && !logoffs.ContainsKey(id)) logoffs[id] = time;
        }

        /// <summary>
        /// Each person's events summed up, the most recently seen first. Last sign-in is the latest sign-in, last seen
        /// the latest of anything. Days active counts local dates with anything at all, so a keyboard session left
        /// unlocked for days counts once (known, and accepted in the design).
        /// </summary>
        internal static List<SignInPerson> Summarize(string host, IEnumerable<SignInEvent> events)
        {
            List<SignInPerson> people = new List<SignInPerson>();
            foreach (IGrouping<string, SignInEvent> group in events.GroupBy(e => e.User, StringComparer.OrdinalIgnoreCase))
            {
                List<SignInEvent> mine = group.OrderBy(e => e.Time).ToList();
                SignInPerson person = new SignInPerson { User = mine[mine.Count - 1].User, LocalAccount = IsLocalAccount(host, group.Key) };
                Dictionary<string, DateTime> addresses = new Dictionary<string, DateTime>(StringComparer.OrdinalIgnoreCase);
                foreach (SignInEvent e in mine)
                {
                    person.LastSeen = e.Time;
                    if (e.SignIn)
                    {
                        person.SignIns++;
                        person.LastSignIn = e.Time;
                    }
                    if (e.Remote == false) person.Keyboard = true;
                    if (e.Remote == true)
                    {
                        person.RemoteDesktop = true;
                        if (e.Address != null) addresses[e.Address] = e.Time;
                    }
                }
                person.Addresses.AddRange(addresses.OrderByDescending(a => a.Value).Select(a => a.Key));
                person.DaysActive = mine.Select(e => e.Time.Date).Distinct().Count();
                person.Source = string.Join(", ", mine.Select(e => e.Log).Distinct().OrderBy(l => l, StringComparer.Ordinal));
                people.Add(person);
            }
            return people.OrderByDescending(p => p.LastSeen).ToList();
        }

        /// <summary>
        /// People the logs don't reach: profiles Windows last loaded before Since, from ProfileList's
        /// LocalProfileLoadTime (kept for every profile with no time limit, and to the second the same as the Security
        /// log on both lab clients). A load inside the logs' reach is left out: a sign-in then would be in the logs, so
        /// it was something else, like remoting (LAB\Administrator's on DEV02, Nov 13). Read in the 64-bit view.
        /// </summary>
        private static void AddProfiles(string host, SignInAnswer answer, IDictionary<string, string> names)
        {
            if (!answer.Since.HasValue) return;
            try
            {
                Timed(host, "Profile list", () =>
                {
                    ManagementScope registryScope = Utility.GetWMIScope(host, "default");
                    string[] sids;
                    using (ManagementClass registry = new ManagementClass(registryScope, new ManagementPath("StdRegProv"), null))
                    {
                        InvokeMethodOptions options = new InvokeMethodOptions { Context = Utility.Provider64Context() };
                        sids = SystemInfoReader.EnumKey(registry, options, ProfileListKey) ?? new string[0];
                    }
                    foreach (string sid in sids.Where(IsAccountSid))
                    {
                        string key = ProfileListKey + "\\" + sid;
                        DateTime? loaded = FileTime(SystemInfoReader.RegistryValue(registryScope, "GetDWORDValue", key, "LocalProfileLoadTimeHigh"),
                                                    SystemInfoReader.RegistryValue(registryScope, "GetDWORDValue", key, "LocalProfileLoadTimeLow"));
                        if (!loaded.HasValue || loaded.Value >= answer.Since.Value) continue;
                        string user = names.TryGetValue(sid, out string known) ? known : ProfileUser(host, registryScope, key, sid);
                        if (!IsPerson(user) || answer.People.Any(p => string.Equals(p.User, user, StringComparison.OrdinalIgnoreCase))) continue;
                        answer.People.Add(new SignInPerson { User = user, LocalAccount = IsLocalAccount(host, user), ProfileLoaded = loaded, Source = "Profile" });
                    }
                });
            }
            catch (Exception ex) when (ex is ManagementException || ex is COMException || ex is UnauthorizedAccessException)
            {
                answer.Notes.Add("profile list: " + Why(ex));
                log.Warn(string.Format("Recent sign-ins on {0}: couldn't read the profile list", host), ex);
            }
        }

        /// <summary>
        /// A profile's owner: asked of the device first, so its local accounts resolve (the console's own lookup can't
        /// name DEV02\labadmin), then of the console's side. The folder name when neither knows the SID (a deleted account).
        /// </summary>
        private static string ProfileUser(string host, ManagementScope registryScope, string key, string sid)
        {
            string name = SystemInfoReader.DeviceAccountName(host, sid);
            if (!string.Equals(name, sid, StringComparison.OrdinalIgnoreCase)) return name;
            string folder = SystemInfoReader.RegistryValue(registryScope, "GetExpandedStringValue", key, "ProfileImagePath") as string;
            return string.IsNullOrEmpty(folder) ? sid : Path.GetFileName(folder.TrimEnd('\\'));
        }

        /// <summary>A FILETIME kept as two DWORDs (high and low), in local time. Null when either is missing, or it's 0.</summary>
        internal static DateTime? FileTime(object high, object low)
        {
            if (high == null || low == null) return null;
            ulong ticks = ((ulong)Convert.ToUInt32(high, CultureInfo.InvariantCulture) << 32) | Convert.ToUInt32(low, CultureInfo.InvariantCulture);
            if (ticks == 0 || ticks > (ulong)DateTime.MaxValue.ToFileTimeUtc()) return null;
            return DateTime.FromFileTimeUtc((long)ticks).ToLocalTime();
        }

        /// <summary>
        /// What the site knows, for a device that's offline. Its last user is the last name used at the keyboard's
        /// sign-in box (Winlogon's DefaultUserName), so it never sees Remote Desktop and can be old: a month on DEV01
        /// (Nov 30). User device affinity comes from usage, and lumps every local account as "device\local_users".
        /// Both are as of the site's last heartbeat from the device (LastDDR).
        /// </summary>
        internal static SignInAnswer ReadSite(ConnectionManagerBase connection, int resourceId, string host)
        {
            SignInAnswer answer = new SignInAnswer { Source = SiteSource };
            string id = resourceId.ToString(CultureInfo.InvariantCulture);
            Timed(host, "Site record", () =>
            {
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT UserName, UserDomainName, LastLogonUser, LastDDR FROM SMS_CombinedDeviceResources WHERE ResourceID = " + id))
                {
                    foreach (IResultObject device in results)
                    {
                        answer.AsOf = HealthCheck.SiteUtc(device, "LastDDR")?.ToLocalTime();
                        string name = HealthCheck.SiteText(device, "LastLogonUser") ?? HealthCheck.SiteText(device, "UserName");
                        if (name == null) continue;
                        // UserDomainName is the device's name when Winlogon had no domain: DEV01\labadmin, a local account.
                        string domain = HealthCheck.SiteText(device, "UserDomainName");
                        string user = domain == null || name.Contains("\\") ? name : domain + "\\" + name;
                        answer.People.Add(new SignInPerson { User = user, LocalAccount = IsLocalAccount(host, user), Keyboard = true, Source = LastUserSource });
                    }
                }
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT UniqueUserName FROM SMS_UserMachineRelationship WHERE ResourceID = " + id + " AND IsActive = 1"))
                {
                    foreach (IResultObject relationship in results)
                    {
                        string user = HealthCheck.SiteText(relationship, "UniqueUserName");
                        if (user == null) continue;
                        SignInPerson same = answer.People.FirstOrDefault(p => string.Equals(p.User, user, StringComparison.OrdinalIgnoreCase));
                        if (same != null)
                        {
                            same.Source += ", user device affinity";
                            same.Affinity = true;
                            continue;
                        }
                        // The client's one name for every local account: DEV02 has no account called local_users. The
                        // row's name already says local, so it isn't tagged "local account" as well.
                        bool localAccounts = user.EndsWith("\\local_users", StringComparison.OrdinalIgnoreCase);
                        answer.People.Add(new SignInPerson { User = localAccounts ? "Local accounts" : user, Affinity = true, Source = AffinitySource });
                    }
                }
            });
            return answer;
        }

        /// <summary>
        /// One device's answer as Recent Sign-ins' columns, which sort and export like Quick Status's. The last person is
        /// the one seen last; someone known only from a profile load has no "last seen", so never is. The site's last
        /// person is its last keyboard user, and How says the site can't see Remote Desktop.
        /// </summary>
        internal static DeviceColumns Columns(SignInAnswer answer)
        {
            bool site = answer.Source == SiteSource;
            SignInPerson last = site ? answer.People.FirstOrDefault(p => p.Keyboard) : answer.People.FirstOrDefault(p => p.LastSeen.HasValue);
            DeviceColumns columns = new DeviceColumns { Status = site ? answer.Offline ?? "Offline" : "Online" };
            columns.Add("Last person", last == null ? "Nobody" : Label(last));
            columns.Add("Last seen", last?.LastSeen?.ToString("g", CultureInfo.CurrentCulture), last?.LastSeen != null ? (IComparable)last.LastSeen.Value : null);
            columns.Add("How", last == null ? null : HowText(last));
            columns.Add("Others", ClientActions.Summarize(answer.People.Where(p => p != last).Select(Tagged).ToList()));
            columns.Add("Since", answer.Since?.ToString("d", CultureInfo.CurrentCulture), answer.Since.HasValue ? (IComparable)answer.Since.Value : null);
            columns.Add("Source", SourceText(answer));
            columns.Summary = columns.Status + "; " + string.Join("; ", columns.Cells.Where(c => c.Text.Length > 0).Select(c => c.Column + ": " + c.Text));
            return columns;
        }

        /// <summary>
        /// One device's answer as System Information's Sign-ins tab: a row per person, each figure in its own column.
        /// The note (the status line) says how far back it reaches and anything that couldn't be read.
        /// </summary>
        internal static InfoTable Table(SignInAnswer answer)
        {
            InfoTable table = new InfoTable("User", "How", "Last sign-in", "Last seen", "Sign-ins", "Days active", "From", "Source");
            bool site = answer.Source == SiteSource;
            foreach (SignInPerson person in answer.People)
            {
                // Counts only mean something for people read from the logs: a profile load or a site record has none.
                bool counted = !site && !person.ProfileLoaded.HasValue;
                table.Add(Label(person), HowText(person), DateCell(person.LastSignIn), DateCell(person.LastSeen),
                    counted ? new InfoCell(person.SignIns.ToString(CultureInfo.CurrentCulture), person.SignIns) : new InfoCell(null),
                    counted ? new InfoCell(person.DaysActive.ToString(CultureInfo.CurrentCulture), person.DaysActive) : new InfoCell(null),
                    string.Join(", ", person.Addresses), person.Source);
            }
            List<string> note = new List<string>();
            if (site)
                note.Add((answer.Offline ?? "Offline") + ". " + SourceText(answer) + ", which sees the keyboard only");
            else
                note.Add(answer.Since.HasValue ? "back to " + answer.Since.Value.ToString("g", CultureInfo.CurrentCulture) + ", as far as the device's logs reach" : "the device's logs are empty");
            note.AddRange(answer.Notes);
            table.Note = string.Join("; ", note);
            return table;
        }

        /// <summary>The person's name, and "(local account)" for one of the device's own.</summary>
        private static string Label(SignInPerson person) => person.LocalAccount ? person.User + " (local account)" : person.User;

        /// <summary>The name with what kind of answer it is, for the Others column, where there's no How or Source beside it.</summary>
        private static string Tagged(SignInPerson person)
        {
            List<string> tags = new List<string>();
            if (person.LocalAccount) tags.Add("local account");
            if (person.ProfileLoaded.HasValue) tags.Add("profile loaded " + person.ProfileLoaded.Value.ToString("d", CultureInfo.CurrentCulture));
            if (person.Affinity) tags.Add("user device affinity");
            return tags.Count == 0 ? person.User : person.User + " (" + string.Join(", ", tags) + ")";
        }

        /// <summary>
        /// How they came in: keyboard, Remote Desktop, or both, with the Remote Desktop clients' addresses. A profile load
        /// says so instead, and the site's last user says it's keyboard only. Null when the logs don't say (a session
        /// that started before they reach).
        /// </summary>
        private static string HowText(SignInPerson person)
        {
            if (person.Source != null && person.Source.StartsWith(LastUserSource, StringComparison.Ordinal)) return "Keyboard (the site can't see Remote Desktop)";
            if (person.ProfileLoaded.HasValue) return "Profile loaded " + person.ProfileLoaded.Value.ToString("g", CultureInfo.CurrentCulture);
            if (person.How == null) return null;
            return person.Addresses.Count == 0 ? person.How : person.How + " from " + string.Join(", ", person.Addresses);
        }

        /// <summary>"Device", "Device (WMI)" with what couldn't be read, or "Site as of" its last heartbeat from the device.</summary>
        private static string SourceText(SignInAnswer answer)
        {
            if (answer.Source == SiteSource)
                return answer.AsOf.HasValue ? "Site as of " + answer.AsOf.Value.ToString("g", CultureInfo.CurrentCulture) : "Site";
            return answer.Notes.Count == 0 ? answer.Source : answer.Source + "; " + string.Join("; ", answer.Notes);
        }

        private static InfoCell DateCell(DateTime? value) =>
            value.HasValue ? new InfoCell(value.Value.ToString("g", CultureInfo.CurrentCulture), value.Value) : new InfoCell(null);

        /// <summary>A person, not Windows: a name, not a computer account (name$), not setup's defaultuser0.</summary>
        internal static bool IsPerson(string user)
        {
            if (string.IsNullOrWhiteSpace(user)) return false;
            string name = user.Substring(user.IndexOf('\\') + 1).Trim();
            return name.Length > 0 && !name.EndsWith("$", StringComparison.Ordinal) && !SetupAccount.IsMatch(name);
        }

        internal static bool IsAccountSid(string sid) => sid != null && AccountSid.IsMatch(sid);

        /// <summary>A local account of the device: its domain is the device's name.</summary>
        internal static bool IsLocalAccount(string host, string user)
        {
            int slash = user?.IndexOf('\\') ?? -1;
            if (slash <= 0 || string.IsNullOrEmpty(host)) return false;
            return string.Equals(user.Substring(0, slash), host.Split('.')[0], StringComparison.OrdinalIgnoreCase);
        }

        /// <summary>Every event in a log that matches the XPath, oldest first. The caller disposes each.</summary>
        private static IEnumerable<EventRecord> Records(EventLogSession session, string logName, string xpath)
        {
            EventLogQuery query = new EventLogQuery(logName, PathType.LogName, xpath) { Session = session };
            using (EventLogReader reader = new EventLogReader(query))
            {
                for (EventRecord record = reader.ReadEvent(); record != null; record = reader.ReadEvent())
                {
                    yield return record;
                }
            }
        }

        /// <summary>When the log's first record was written, or null when the log is empty.</summary>
        private static DateTime? OldestEvent(EventLogSession session, string logName)
        {
            EventLogQuery query = new EventLogQuery(logName, PathType.LogName) { Session = session };
            using (EventLogReader reader = new EventLogReader(query) { BatchSize = 1 })
            using (EventRecord first = reader.ReadEvent())
            {
                return first?.TimeCreated;
            }
        }

        private static object[] Values(EventRecord record) => record.Properties.Select(p => p.Value).ToArray();

        /// <summary>
        /// A log that answered with an error of its own (access denied, not on the device, a bad read), as opposed to
        /// the event log service not answering at all, which is a plain EventLogException.
        /// </summary>
        private static bool IsLogError(Exception ex) => ex is UnauthorizedAccessException || (ex is EventLogException && ex.GetType() != typeof(EventLogException));

        private static string Why(Exception ex)
        {
            if (ex is UnauthorizedAccessException || (ex is ManagementException denied && denied.ErrorCode == ManagementStatus.AccessDenied)) return "access denied";
            if (ex is EventLogNotFoundException) return "not on the device";
            return ex.Message.Trim().TrimEnd('.');
        }

        /// <summary>Neither log could give the sign-ins. Access denied stays an access-denied error, so it's reported as one.</summary>
        private static Exception NeitherLog(string host, Exception sessionError, Exception securityError)
        {
            string text = string.Format("Couldn't read {0}'s sign-ins. Session log: {1}. Security log: {2}.", host,
                sessionError == null ? "empty" : Why(sessionError), Why(securityError));
            return securityError is UnauthorizedAccessException ? new UnauthorizedAccessException(text, securityError) : (Exception)new InvalidOperationException(text, securityError);
        }

        private static string Count(int count, string one, string many) => count + " " + (count == 1 ? one : many);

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
                log.InfoFormat("Recent sign-ins on {0}: {1} took {2:0.0} seconds", host, step, took.TotalSeconds);
            else if (log.IsDebugEnabled)
                log.DebugFormat("Recent sign-ins on {0}: {1} took {2} ms", host, step, (long)took.TotalMilliseconds);
        }
    }
}
