using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Management;
using System.Threading.Tasks;
using System.Xml;

namespace Layer8.Device
{
    /// <summary>
    /// System Information's Startup tab (1.5): what runs on its own on the device, in one list. Scheduled tasks (with
    /// when they last ran, how that went, and when they run next) and the programs Windows starts at sign-in (the Run
    /// and RunOnce keys and the Startup folders). "Why is it slow at logon" starts here, and Layer8's own scheduled
    /// restart (\Layer8\Restart) shows up here too. Read-only: queries, and Task Scheduler's own run-info call.
    /// </summary>
    internal sealed class StartupReader
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(StartupReader));
        private const string SchedulerNamespace = @"Microsoft\Windows\TaskScheduler";

        internal const string TaskKind = "Scheduled task";
        internal const string SignInKind = "Run at sign-in";

        /// <summary>The tick on the tab: Windows' own tasks (under \Microsoft\) are hidden unless it's on.</summary>
        public volatile bool ShowWindowsOwn;

        /// <summary>
        /// How many run-info calls go to the device at once. Each task's last and next run is one round trip, and with
        /// Windows' own shown there are 150 and more.
        /// </summary>
        private const int InfoCallsAtOnce = 4;

        public InfoTable Read(string host)
        {
            bool showWindowsOwn = ShowWindowsOwn;
            InfoTable table = new InfoTable("Name", "Kind", "Folder or location", "Runs", "When", "State", "Run as", "Last run", "Last result", "Next run");
            List<string> notes = new List<string>();

            int hidden = 0;
            try
            {
                hidden = AddTasks(host, table, showWindowsOwn);
            }
            catch (ManagementException ex) when (ex.ErrorCode == ManagementStatus.InvalidNamespace || ex.ErrorCode == ManagementStatus.InvalidClass)
            {
                // Windows 7 and Server 2008 R2 have no Task Scheduler provider in WMI.
                notes.Add("this Windows has no Task Scheduler provider in WMI, so no scheduled tasks");
            }
            AddSignInCommands(host, table);

            if (!showWindowsOwn && hidden > 0) notes.Add(string.Format(CultureInfo.CurrentCulture, "{0} of Windows' own tasks hidden", hidden));
            table.Note = notes.Count == 0 ? null : string.Join("; ", notes);
            return table;
        }

        /// <summary>The device's scheduled tasks, without Windows' own unless asked. Returns how many it left out.</summary>
        private static int AddTasks(string host, InfoTable table, bool showWindowsOwn)
        {
            ManagementScope scheduler = Utility.GetWMIScope(host, SchedulerNamespace);
            // SELECT *: the Task Scheduler provider, like CCM_Application, refuses some column lists.
            List<ManagementObject> tasks = SystemInfoReader.Query(scheduler, "SELECT * FROM MSFT_ScheduledTask");
            try
            {
                List<ManagementObject> shown = tasks.Where(t => showWindowsOwn || !IsWindowsOwn(t["TaskPath"] as string)).ToList();
                // By position: each call writes only its own slot.
                RunInfo[] info = new RunInfo[shown.Count];
                Parallel.For(0, shown.Count, new ParallelOptions { MaxDegreeOfParallelism = InfoCallsAtOnce }, i =>
                {
                    info[i] = ReadRunInfo(scheduler, shown[i]["TaskPath"] as string, shown[i]["TaskName"] as string);
                });

                for (int i = 0; i < shown.Count; i++)
                {
                    ManagementObject task = shown[i];
                    RunInfo run = info[i];
                    string path = task["TaskPath"] as string ?? "\\";
                    string state = State(task["State"]);
                    bool disabled = state == "Disabled";
                    table.Add(task["TaskName"] as string, TaskKind, path, Actions(task["Actions"] as ManagementBaseObject[]),
                              Triggers(task["Triggers"] as ManagementBaseObject[]), state, RunAs(task["Principal"] as ManagementBaseObject),
                              run == null ? new InfoCell(null) : TimeCell(run.LastRun, "Never"),
                              run == null || !run.HasRun ? new InfoCell(null) : ResultCell(run.LastResult),
                              // A disabled task keeps its NextRunTime, but it won't run then.
                              run == null || disabled ? new InfoCell(null) : TimeCell(run.NextRun, null));
                }
                return tasks.Count - shown.Count;
            }
            finally
            {
                foreach (ManagementObject task in tasks) task.Dispose();
            }
        }

        /// <summary>Windows' own tasks all live under \Microsoft\ (\Microsoft\Windows\..., \Microsoft\Office\... and the like).</summary>
        internal static bool IsWindowsOwn(string taskPath) => taskPath != null && taskPath.StartsWith(@"\Microsoft\", StringComparison.OrdinalIgnoreCase);

        /// <summary>When a task last ran, how that went, and when it runs next.</summary>
        internal sealed class RunInfo
        {
            public DateTime? LastRun, NextRun;
            public uint LastResult;
            /// <summary>False for a task that has never run: then its last result means nothing.</summary>
            public bool HasRun;
        }

        /// <summary>
        /// One task's run info from Task Scheduler (what Get-ScheduledTaskInfo reads: MSFT_TaskDynamicInfo through
        /// PS_ScheduledTask's GetInfoByName). Null when the device won't say (the task went away meanwhile, say).
        /// </summary>
        private static RunInfo ReadRunInfo(ManagementScope scheduler, string path, string name)
        {
            try
            {
                using (ManagementClass tasks = new ManagementClass(scheduler, new ManagementPath("PS_ScheduledTask"), null))
                using (ManagementBaseObject input = tasks.GetMethodParameters("GetInfoByName"))
                {
                    input["TaskPath"] = path;
                    input["TaskName"] = name;
                    using (ManagementBaseObject output = tasks.InvokeMethod("GetInfoByName", input, null))
                    {
                        if (!(output?["cmdletOutput"] is ManagementBaseObject found)) return null;
                        using (found)
                        {
                            DateTime? lastRun = ClientActions.ToDateTime(found["LastRunTime"]);
                            return new RunInfo
                            {
                                LastRun = lastRun,
                                NextRun = ClientActions.ToDateTime(found["NextRunTime"]),
                                LastResult = Convert.ToUInt32(found["LastTaskResult"] ?? 0u, CultureInfo.InvariantCulture),
                                HasRun = lastRun.HasValue,
                            };
                        }
                    }
                }
            }
            catch (ManagementException ex)
            {
                if (log.IsDebugEnabled) log.DebugFormat("Startup: no run info for {0}{1}: {2}", path, name, ex.Message.Trim());
                return null;
            }
        }

        /// <summary>Win32_StartupCommand: the Run and RunOnce keys and the Startup folders, for the machine and each user.</summary>
        private static void AddSignInCommands(string host, InfoTable table)
        {
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            // 64-bit providers, or the console (32-bit) would get the 32-bit view of the Run keys.
            foreach (ManagementObject command in SystemInfoReader.Query(cimv2, "SELECT Name, Command, Location, User FROM Win32_StartupCommand", Utility.Provider64Context()))
            {
                using (command)
                {
                    table.Add(command["Name"] as string, SignInKind, command["Location"] as string, command["Command"] as string, "At sign-in",
                              null, command["User"] as string, null, null, null);
                }
            }
        }

        private static InfoCell TimeCell(DateTime? value, string none) =>
            value.HasValue ? new InfoCell(value.Value.ToString("g", CultureInfo.CurrentCulture), value.Value) : new InfoCell(none);

        /// <summary>MSFT_ScheduledTask's State.</summary>
        internal static string State(object value)
        {
            switch (value == null ? 0 : Convert.ToInt32(value, CultureInfo.InvariantCulture))
            {
                case 1: return "Disabled";
                case 2: return "Queued";
                case 3: return "Ready";
                case 4: return "Running";
                default: return "Unknown";
            }
        }

        private static string RunAs(ManagementBaseObject principal)
        {
            if (principal == null) return null;
            string user = (principal["UserId"] as string)?.Trim();
            string group = (principal["GroupId"] as string)?.Trim();
            string who = !string.IsNullOrEmpty(user) ? user : !string.IsNullOrEmpty(group) ? group + " (group)" : null;
            if (who != null && who.StartsWith("S-1-", StringComparison.OrdinalIgnoreCase))
            {
                try
                {
                    who = new System.Security.Principal.SecurityIdentifier(who).Translate(typeof(System.Security.Principal.NTAccount)).Value;
                }
                catch (SystemException)
                {
                    // A device-local SID the console can't name: the SID it is.
                }
            }
            bool highest = principal["RunLevel"] != null && Convert.ToInt32(principal["RunLevel"], CultureInfo.InvariantCulture) == 1;
            return who == null ? null : highest ? who + ", highest privileges" : who;
        }

        /// <summary>What a task runs: each action's program and arguments, or the COM handler.</summary>
        internal static string Actions(ManagementBaseObject[] actions)
        {
            if (actions == null || actions.Length == 0) return null;
            List<string> parts = new List<string>();
            foreach (ManagementBaseObject action in actions)
            {
                string kind = action["__CLASS"] as string ?? string.Empty;
                if (kind == "MSFT_TaskExecAction")
                {
                    string program = (action["Execute"] as string)?.Trim();
                    string arguments = (action["Arguments"] as string)?.Trim();
                    parts.Add(string.IsNullOrEmpty(arguments) ? program : program + " " + arguments);
                }
                else if (kind == "MSFT_TaskComHandlerAction")
                {
                    parts.Add("COM handler " + (action["ClassId"] as string));
                }
                else
                {
                    parts.Add(kind.Replace("MSFT_Task", string.Empty).Replace("Action", " action").Trim());
                }
            }
            return string.Join("; ", parts.Where(p => !string.IsNullOrEmpty(p)));
        }

        /// <summary>A task's triggers in short: "At logon", "Daily 3:00 AM", "Weekly Mon, Fri 9:00 PM, every 1 hour".</summary>
        internal static string Triggers(ManagementBaseObject[] triggers)
        {
            if (triggers == null || triggers.Length == 0) return "On demand";
            return string.Join("; ", triggers.Select(Trigger));
        }

        internal static string Trigger(ManagementBaseObject trigger)
        {
            string kind = trigger["__CLASS"] as string ?? string.Empty;
            string text;
            switch (kind)
            {
                case "MSFT_TaskLogonTrigger":
                    string user = (trigger["UserId"] as string)?.Trim();
                    text = string.IsNullOrEmpty(user) ? "At logon" : "At logon of " + user;
                    break;
                case "MSFT_TaskBootTrigger": text = "At startup"; break;
                case "MSFT_TaskIdleTrigger": text = "When idle"; break;
                case "MSFT_TaskEventTrigger": text = "On an event"; break;
                case "MSFT_TaskRegistrationTrigger": text = "When created or changed"; break;
                case "MSFT_TaskSessionStateChangeTrigger": text = SessionChange(trigger["StateChange"]); break;
                case "MSFT_TaskTimeTrigger": text = "Once " + StartText(trigger, true); break;
                case "MSFT_TaskDailyTrigger":
                    int days = Number(trigger["DaysInterval"], 1);
                    text = (days <= 1 ? "Daily " : "Every " + days + " days ") + StartText(trigger, false);
                    break;
                case "MSFT_TaskWeeklyTrigger":
                    int weeks = Number(trigger["WeeksInterval"], 1);
                    text = (weeks <= 1 ? "Weekly " : "Every " + weeks + " weeks ") + Days(Number(trigger["DaysOfWeek"], 0)) + " " + StartText(trigger, false);
                    break;
                default:
                    // Monthly triggers have no class of their own in the provider.
                    text = string.IsNullOrEmpty(trigger["StartBoundary"] as string) ? "Other trigger" : "Scheduled from " + StartText(trigger, true);
                    break;
            }
            string every = Repeat(trigger["Repetition"] as ManagementBaseObject);
            if (every != null) text += ", " + every;
            if (trigger["Enabled"] is bool enabled && !enabled) text += " (off)";
            return text.Trim();
        }

        private static int Number(object value, int fallback)
        {
            try
            {
                return value == null ? fallback : Convert.ToInt32(value, CultureInfo.InvariantCulture);
            }
            catch (Exception ex) when (ex is FormatException || ex is InvalidCastException || ex is OverflowException)
            {
                return fallback;
            }
        }

        /// <summary>The trigger's start as the task has it, on the device's clock: "3:00 AM", or with its date.</summary>
        private static string StartText(ManagementBaseObject trigger, bool withDate)
        {
            string start = trigger["StartBoundary"] as string;
            if (string.IsNullOrEmpty(start)) return string.Empty;
            // The time as written, which is the device's clock unless the task says otherwise.
            if (!DateTimeOffset.TryParse(start, CultureInfo.InvariantCulture, DateTimeStyles.AssumeLocal, out DateTimeOffset when)) return start;
            DateTime clock = when.DateTime;
            return withDate ? clock.ToString("g", CultureInfo.CurrentCulture) : clock.ToString("t", CultureInfo.CurrentCulture);
        }

        private static readonly string[] DayNames = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" };

        /// <summary>DaysOfWeek: Sunday is 1, Monday 2, Tuesday 4 and so on.</summary>
        internal static string Days(int mask)
        {
            List<string> days = new List<string>();
            for (int i = 0; i < 7; i++) if ((mask & (1 << i)) != 0) days.Add(DayNames[i]);
            return days.Count == 7 ? "every day" : string.Join(", ", days);
        }

        private static string SessionChange(object value)
        {
            switch (Number(value, 0))
            {
                case 1: return "On local connect";
                case 2: return "On local disconnect";
                case 3: return "On remote connect";
                case 4: return "On remote disconnect";
                case 7: return "On lock";
                case 8: return "On unlock";
                default: return "On a session change";
            }
        }

        /// <summary>"every 1 hour" from a repetition's ISO 8601 interval (PT1H), or null when it doesn't repeat.</summary>
        internal static string Repeat(ManagementBaseObject repetition)
        {
            string interval = repetition?["Interval"] as string;
            if (string.IsNullOrEmpty(interval)) return null;
            try
            {
                TimeSpan every = XmlConvert.ToTimeSpan(interval);
                if (every <= TimeSpan.Zero) return null;
                if (every.TotalDays >= 1 && every.TotalDays == Math.Floor(every.TotalDays)) return "every " + Plural((int)every.TotalDays, "day");
                if (every.TotalHours >= 1 && every.TotalHours == Math.Floor(every.TotalHours)) return "every " + Plural((int)every.TotalHours, "hour");
                return "every " + Plural((int)Math.Round(every.TotalMinutes), "minute");
            }
            catch (FormatException)
            {
                return "every " + interval;
            }
        }

        private static string Plural(int count, string noun) => count + " " + (count == 1 ? noun : noun + "s");

        // Task Scheduler's own results, which Windows' message table words for the API, not for people.
        private static readonly Dictionary<uint, string> TaskResults = new Dictionary<uint, string>
        {
            { 0x00041300, "ready to run" },
            { 0x00041301, "running now" },
            { 0x00041302, "disabled" },
            { 0x00041303, "hasn't run yet" },
            { 0x00041304, "no more runs scheduled" },
            { 0x00041306, "stopped by a user" },
            { 0x00041325, "queued" },
            { 0x8004131F, "an instance was already running" },
            { 0x80041326, "disabled" },
            { 0x800710E0, "refused: the task's conditions or account didn't allow it" },
        };

        /// <summary>"0x41301: running now", "0: success", or the code with ErrorCodes' words for it.</summary>
        internal static InfoCell ResultCell(uint code)
        {
            string text;
            if (code == 0) text = "0: success";
            else if (TaskResults.TryGetValue(code, out string known)) text = string.Format(CultureInfo.InvariantCulture, "0x{0:X}: {1}", code, known);
            else text = ErrorCodes.FormatAndDescribe(code).Trim().TrimEnd('.');
            return new InfoCell(text, code);
        }
    }
}
