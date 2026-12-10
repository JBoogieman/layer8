using System;
using System.Collections.Generic;
using System.Diagnostics.Eventing.Reader;
using System.Globalization;
using System.Linq;
using System.Management;

namespace Layer8.Device
{
    /// <summary>
    /// System Information's Events tab (1.5): the device's errors and warnings from its System and Application logs,
    /// newest first: the first thing admins remote in to read. Through the device's event log service, with the
    /// level and time filtered on the device (the way Recent Sign-ins reads), or over WMI when the device's firewall
    /// blocks that service. "Critical only" narrows it to what "why did it crash" needs. Read-only.
    /// </summary>
    internal sealed class EventReader
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(EventReader));

        /// <summary>The range drop-down, and the hours each choice reads.</summary>
        internal static readonly string[] RangeNames = { "Last 24 hours", "Last 3 days", "Last 7 days" };
        internal static readonly int[] RangeHours = { 24, 72, 168 };

        internal static readonly string[] Logs = { "System", "Application" };

        /// <summary>The most rows the tab shows; the status line says when it stopped there.</summary>
        internal const int MaxRows = 2000;

        /// <summary>The most rows per log over WMI, which brings every event's text over the network and is slower.</summary>
        internal const int MaxWmiRowsPerLog = 500;

        /// <summary>Set from the tab's drop-down and tick, read once at the start of each read.</summary>
        public volatile int Hours = 24;
        public volatile bool CriticalOnly;

        /// <summary>One event, as either route reads it.</summary>
        internal sealed class Entry
        {
            public DateTime Utc;
            public int Level;   // 1 critical, 2 error, 3 warning
            public string Log, Source, Message;
            public long Id;
        }

        public InfoTable Read(string host)
        {
            int hours = Hours;
            bool criticalOnly = CriticalOnly;
            Utility.ComputerName(host);
            RestartSchedule.DeviceClock clock = RestartSchedule.ReadClock(host);

            List<string> notes = new List<string>();
            List<Entry> entries;
            int limitSeconds = Layer8Settings.ReachableSeconds;
            bool? portAnswers = SignInReader.EventLogPortAnswers(host, limitSeconds * 1000, out List<int> ports);
            if (portAnswers == false)
            {
                log.InfoFormat("Events on {0}: the event log service didn't answer on port {1}; reading over WMI", host, string.Join(", ", ports));
                entries = ReadOverWmi(host, hours, criticalOnly, notes);
                notes.Add("read over WMI, slower: the event log service didn't answer on its port (Windows Firewall's Remote Event Log Management rules)");
            }
            else
            {
                try
                {
                    entries = ReadEventLogs(host, hours, criticalOnly, notes);
                }
                catch (EventLogException ex) when (ex.GetType() == typeof(EventLogException))
                {
                    // The event log service didn't answer at all: WMI, when the device answers anything.
                    if (!ClientActions.AnswersAtAll(host)) throw new DeviceOfflineException("Offline: the event log service didn't answer (" + ex.Message.Trim() + ")");
                    log.InfoFormat("Events on {0}: the event log service didn't answer ({1}); reading over WMI", host, ex.Message.Trim());
                    entries = ReadOverWmi(host, hours, criticalOnly, notes);
                    notes.Add("read over WMI, slower: the event log service didn't answer");
                }
            }

            List<Entry> newest = entries.OrderByDescending(e => e.Utc).ToList();
            bool cut = newest.Count > MaxRows;
            if (cut) newest = newest.Take(MaxRows).ToList();

            InfoTable table = new InfoTable("Time", "Level", "Log", "Source", "Event ID", "Message");
            foreach (Entry entry in newest)
            {
                DateTime deviceTime = clock != null ? entry.Utc + clock.Offset : entry.Utc.ToLocalTime();
                InfoCell time = new InfoCell(deviceTime.ToString("g", CultureInfo.CurrentCulture), entry.Utc);
                InfoCell[] row = table.Add(time, new InfoCell(LevelName(entry.Level), entry.Level), entry.Log, entry.Source,
                                           new InfoCell(entry.Id.ToString(CultureInfo.InvariantCulture), entry.Id), InfoCell.Long(entry.Message));
                table.SetTip(row, string.Format(CultureInfo.CurrentCulture, "Your time: {0:g}\n\n{1}", entry.Utc.ToLocalTime(), Tip(entry.Message)));
            }

            if (clock == null) notes.Add("times are your clock's: the device's clock couldn't be read");
            else if (clock.Offset != TimeZoneInfo.Local.GetUtcOffset(DateTime.Now)) notes.Add("times are the device's clock; hover a row for yours");
            if (cut) notes.Add(string.Format(CultureInfo.CurrentCulture, "stopped at the newest {0:N0}", MaxRows));
            notes.Add("full text in the tooltip and in Copy");
            table.Note = string.Join("; ", notes);
            return table;
        }

        internal static string LevelName(int level)
        {
            switch (level)
            {
                case 1: return "Critical";
                case 2: return "Error";
                case 3: return "Warning";
                default: return "Level " + level.ToString(CultureInfo.InvariantCulture);
            }
        }

        /// <summary>A tooltip can't show a whole page: the first 1,000 characters.</summary>
        private static string Tip(string message)
        {
            if (string.IsNullOrEmpty(message)) return string.Empty;
            return message.Length <= 1000 ? message : message.Substring(0, 1000) + "...";
        }

        // Events that say why a device crashed, hung or lost data, besides everything Windows itself calls Critical:
        // Kernel-Power 41 (it restarted without shutting down cleanly), BugCheck 1001 (a blue screen; written by
        // WER-SystemErrorReporting on newer Windows), EventLog 6008 (the shutdown before was unexpected), disk 7, 11,
        // 51 and 153 (bad blocks, controller errors, paging errors, retried I/O) and Ntfs 55 (file system corruption).
        private static readonly (string Source, long Id)[] CrashEvents =
        {
            ("Microsoft-Windows-Kernel-Power", 41), ("BugCheck", 1001), ("Microsoft-Windows-WER-SystemErrorReporting", 1001), ("EventLog", 6008),
            ("disk", 7), ("disk", 11), ("disk", 51), ("disk", 153), ("Ntfs", 55), ("Microsoft-Windows-Ntfs", 55),
        };

        /// <summary>Whether Critical only keeps an event.</summary>
        internal static bool IsCritical(int level, string source, long id)
        {
            return level == 1 || CrashEvents.Any(c => c.Id == id && string.Equals(c.Source, source, StringComparison.OrdinalIgnoreCase));
        }

        /// <summary>The event log XPath: errors and warnings (or the critical ones) in the last hours, filtered on the device.</summary>
        internal static string XPath(int hours, bool criticalOnly)
        {
            long ms = (long)hours * 3600 * 1000;
            string time = "TimeCreated[timediff(@SystemTime) <= " + ms.ToString(CultureInfo.InvariantCulture) + "]";
            if (!criticalOnly) return "*[System[(Level=1 or Level=2 or Level=3) and " + time + "]]";
            IEnumerable<string> crashes = CrashEvents.Select(c => string.Format(CultureInfo.InvariantCulture, "(Provider[@Name='{0}'] and EventID={1})", c.Source, c.Id));
            return "*[System[(Level=1 or " + string.Join(" or ", crashes) + ") and " + time + "]]";
        }

        private static List<Entry> ReadEventLogs(string host, int hours, bool criticalOnly, List<string> notes)
        {
            List<Entry> entries = new List<Entry>();
            string xpath = XPath(hours, criticalOnly);
            int unformatted = 0;
            Exception lastError = null;
            int failed = 0;
            using (EventLogSession session = new EventLogSession(host))
            {
                foreach (string logName in Logs)
                {
                    int count = 0;
                    try
                    {
                        EventLogQuery query = new EventLogQuery(logName, PathType.LogName, xpath) { Session = session, ReverseDirection = true };
                        using (EventLogReader reader = new EventLogReader(query))
                        {
                            for (EventRecord record = reader.ReadEvent(); record != null && count < MaxRows + 1; record = reader.ReadEvent())
                            {
                                using (record)
                                {
                                    if (!record.TimeCreated.HasValue) continue;
                                    string message = Message(record, out bool formatted);
                                    if (!formatted) unformatted++;
                                    entries.Add(new Entry
                                    {
                                        Utc = record.TimeCreated.Value.ToUniversalTime(),
                                        Level = record.Level ?? 0,
                                        Log = logName,
                                        Source = record.ProviderName,
                                        Id = record.Id,
                                        Message = message,
                                    });
                                    count++;
                                }
                            }
                        }
                    }
                    catch (Exception ex) when (ex is UnauthorizedAccessException || (ex is EventLogException && ex.GetType() != typeof(EventLogException)))
                    {
                        // One log answering with an error of its own (access denied, say) still leaves the other.
                        lastError = ex;
                        failed++;
                        notes.Add(logName + " log: " + (ex is UnauthorizedAccessException ? "access denied" : ex.Message.Trim().TrimEnd('.')));
                        log.Warn(string.Format("Events on {0}: couldn't read the {1} log", host, logName), ex);
                    }
                }
            }
            if (failed == Logs.Length) throw lastError is UnauthorizedAccessException
                ? new UnauthorizedAccessException("Couldn't read the System or Application log: " + lastError.Message, lastError)
                : (Exception)new InvalidOperationException("Couldn't read the System or Application log: " + lastError.Message.Trim(), lastError);
            if (unformatted > 0)
            {
                notes.Add(string.Format(CultureInfo.CurrentCulture, "{0} message(s) show the event's raw values: this PC doesn't have their publisher's message text, as Event Viewer would show it", unformatted));
            }
            return entries;
        }

        /// <summary>
        /// The event's message. Windows words it from the publisher's message file; when this PC can't (the publisher
        /// isn't installed here), the event's own values, which is what Event Viewer shows then too.
        /// </summary>
        private static string Message(EventRecord record, out bool formatted)
        {
            try
            {
                string text = record.FormatDescription();
                if (!string.IsNullOrWhiteSpace(text))
                {
                    formatted = true;
                    return text.Trim();
                }
            }
            catch (EventLogException)
            {
                // No message text for it here.
            }
            formatted = false;
            return string.Join("; ", record.Properties.Select(p => Convert.ToString(p.Value, CultureInfo.InvariantCulture)).Where(v => !string.IsNullOrWhiteSpace(v)));
        }

        /// <summary>
        /// Win32_NTLogEvent for a device whose event log service can't be reached. WQL filters by type and time on the
        /// device; it brings each event's text with it, so it stops at MaxWmiRowsPerLog per log (newest first).
        /// Windows Critical events come over WMI as errors, so Critical only keeps the known crash events among them.
        /// </summary>
        private static List<Entry> ReadOverWmi(string host, int hours, bool criticalOnly, List<string> notes)
        {
            List<Entry> entries = new List<Entry>();
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            string from = ManagementDateTimeConverter.ToDmtfDateTime(DateTime.Now.AddHours(-hours));
            foreach (string logName in Logs)
            {
                string wql = "SELECT EventCode, SourceName, EventType, Message, InsertionStrings, TimeGenerated FROM Win32_NTLogEvent WHERE Logfile = '" + logName
                           + "' AND (EventType = 1 OR EventType = 2) AND TimeGenerated >= '" + from + "'";
                EnumerationOptions options = new EnumerationOptions { Timeout = SystemInfoReader.QueryTimeout, ReturnImmediately = true, Rewindable = false };
                int count = 0;
                bool stopped = false;
                using (ManagementObjectSearcher searcher = new ManagementObjectSearcher(cimv2, new ObjectQuery(wql), options))
                using (ManagementObjectCollection found = searcher.Get())
                {
                    foreach (ManagementObject entry in found)
                    {
                        using (entry)
                        {
                            if (count >= MaxWmiRowsPerLog)
                            {
                                stopped = true;
                                break;
                            }
                            DateTime? time = ClientActions.ToDateTime(entry["TimeGenerated"]);
                            if (!time.HasValue) continue;
                            int level = Convert.ToInt32(entry["EventType"] ?? 0, CultureInfo.InvariantCulture) == 2 ? 3 : 2;
                            string source = entry["SourceName"] as string;
                            // EventCode is the event ID; the top bits some sources set aren't part of it.
                            long id = Convert.ToInt64(entry["EventCode"] ?? 0, CultureInfo.InvariantCulture) & 0xFFFF;
                            if (criticalOnly && !IsCritical(level, source, id)) continue;
                            string message = (entry["Message"] as string)?.Trim();
                            if (string.IsNullOrEmpty(message) && entry["InsertionStrings"] is string[] strings) message = string.Join("; ", strings.Where(s => !string.IsNullOrWhiteSpace(s)));
                            entries.Add(new Entry { Utc = time.Value.ToUniversalTime(), Level = level, Log = logName, Source = source, Id = id, Message = message });
                            count++;
                        }
                    }
                }
                if (stopped) notes.Add(string.Format(CultureInfo.CurrentCulture, "{0} log stopped at its newest {1} over WMI", logName, MaxWmiRowsPerLog));
            }
            return entries;
        }
    }
}
