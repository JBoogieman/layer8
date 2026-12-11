using System;
using System.Drawing;
using System.Globalization;
using System.Management;
using System.Security;
using System.Security.Principal;
using System.Windows.Forms;

namespace Layer8.Device
{
    /// <summary>
    /// Restart Computer's "when" (1.5): now with the usual 5-minute warning, or at a time the admin picks. A scheduled
    /// restart is a one-time task, \Layer8\Restart, registered on the device through WMI's Task Scheduler provider (the
    /// WMI connection every other tool uses; no new port). Its trigger is written in UTC, so the device fires at the
    /// moment picked whatever its own time zone is: handing a device a bare local time is how Recast's scheduled
    /// restart ended up "off by 2 hours". Scheduled restarts were one of the most asked-for things on their forum.
    /// </summary>
    internal static class RestartSchedule
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(RestartSchedule));

        internal const string TaskFolder = @"\Layer8\";
        internal const string TaskName = "Restart";
        internal const string DefaultMessage = "IT is restarting this computer in 5 minutes. Save your work now.";
        /// <summary>The longest message shutdown.exe /c takes is 512 characters; Send Message's limit keeps it on one screen.</summary>
        internal const int MaxMessageLength = 255;
        internal static readonly TimeSpan Furthest = TimeSpan.FromDays(14);
        /// <summary>How far the device's clock can be from the console's before the row warns: the task runs on the device's clock.</summary>
        internal static readonly TimeSpan ClockTolerance = TimeSpan.FromMinutes(5);

        private const string SchedulerNamespace = @"Microsoft\Windows\TaskScheduler";

        /// <summary>The task's definition. Public so the regression script registers exactly what Layer8 does.</summary>
        internal static string TaskXml(DateTime whenUtc, string message, string requestedBy)
        {
            string start = whenUtc.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture);
            string end = whenUtc.AddHours(1).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture);
            string arguments = "/r /f /t 300 /d p:4:1 /c \"" + CleanMessage(message) + "\"";
            return "<?xml version=\"1.0\" encoding=\"UTF-16\"?>\n" +
                   "<Task version=\"1.2\" xmlns=\"http://schemas.microsoft.com/windows/2004/02/mit/task\">\n" +
                   "  <RegistrationInfo>\n" +
                   "    <Author>Layer8</Author>\n" +
                   "    <Description>" + SecurityElement.Escape(string.Format("Restart scheduled from Layer8 by {0} for {1} UTC. Cancel Restart in Layer8 removes it.", requestedBy, start.Replace('T', ' ').TrimEnd('Z'))) + "</Description>\n" +
                   "  </RegistrationInfo>\n" +
                   "  <Triggers>\n" +
                   "    <TimeTrigger>\n" +
                   "      <StartBoundary>" + start + "</StartBoundary>\n" +
                   "      <EndBoundary>" + end + "</EndBoundary>\n" +
                   "      <Enabled>true</Enabled>\n" +
                   "    </TimeTrigger>\n" +
                   "  </Triggers>\n" +
                   "  <Principals>\n" +
                   "    <Principal id=\"System\">\n" +
                   "      <UserId>S-1-5-18</UserId>\n" +
                   "      <RunLevel>HighestAvailable</RunLevel>\n" +
                   "    </Principal>\n" +
                   "  </Principals>\n" +
                   "  <Settings>\n" +
                   // A device that was off at the time isn't restarted when it comes back: nobody wants that at 9 AM.
                   "    <StartWhenAvailable>false</StartWhenAvailable>\n" +
                   "    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>\n" +
                   "    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>\n" +
                   "    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>\n" +
                   "    <ExecutionTimeLimit>PT10M</ExecutionTimeLimit>\n" +
                   "    <DeleteExpiredTaskAfter>PT1H</DeleteExpiredTaskAfter>\n" +
                   "    <Enabled>true</Enabled>\n" +
                   "  </Settings>\n" +
                   // shutdown.exe first: the restart mustn't hang on the message. Its own warning comes from session 0,
                   // and on DEV02 (Windows 11 build 26300, Dec 6) nobody signed in saw it, so msg.exe puts the message on
                   // every signed-in user's screen too, as Send Message does. msg.exe failing (nobody signed in, or a
                   // Home edition without it) doesn't stop the restart, which has already started.
                   "  <Actions Context=\"System\">\n" +
                   "    <Exec>\n" +
                   "      <Command>%SystemRoot%\\System32\\shutdown.exe</Command>\n" +
                   "      <Arguments>" + SecurityElement.Escape(arguments) + "</Arguments>\n" +
                   "    </Exec>\n" +
                   "    <Exec>\n" +
                   "      <Command>%SystemRoot%\\System32\\msg.exe</Command>\n" +
                   "      <Arguments>" + SecurityElement.Escape(MessageArguments(message)) + "</Arguments>\n" +
                   "    </Exec>\n" +
                   "  </Actions>\n" +
                   "</Task>\n";
        }

        /// <summary>msg.exe's arguments: every session, gone after the 5 minutes. msg.exe reads the rest of its line as the message.</summary>
        internal static string MessageArguments(string message) => "* /TIME:300 " + CleanMessage(message);

        /// <summary>The message as shutdown.exe can take it: one line, no quotes, not too long.</summary>
        internal static string CleanMessage(string message)
        {
            string text = string.IsNullOrWhiteSpace(message) ? DefaultMessage : message;
            text = text.Replace('"', '\'').Replace('\r', ' ').Replace('\n', ' ').Trim();
            if (text.Length > MaxMessageLength) text = text.Substring(0, MaxMessageLength);
            // A backslash before the closing quote would escape it, and the rest of the line would join the message.
            return text.TrimEnd('\\', ' ');
        }

        /// <summary>Registers (or replaces) \Layer8\Restart on the device, and says when it will run on both clocks.</summary>
        internal static string Schedule(string host, DateTime whenUtc, string message)
        {
            DeviceClock clock = ReadClock(host);
            string xml = TaskXml(whenUtc, message, CurrentAccount());
            ManagementScope scheduler = Utility.GetWMIScope(host, SchedulerNamespace);
            using (ManagementClass tasks = new ManagementClass(scheduler, new ManagementPath("PS_ScheduledTask"), null))
            using (ManagementBaseObject input = tasks.GetMethodParameters("RegisterByXml"))
            {
                input["Force"] = true;          // one Layer8 restart per device: a new one replaces the old
                input["TaskPath"] = TaskFolder;
                input["TaskName"] = TaskName;
                input["Xml"] = xml;
                using (ManagementBaseObject output = tasks.InvokeMethod("RegisterByXml", input, null))
                {
                    uint code = Convert.ToUInt32(output?["ReturnValue"] ?? 0u);
                    if (code != 0) throw new InvalidOperationException(string.Format("Task Scheduler on {0} refused the restart task (RegisterByXml returned {1}, 0x{1:X})", host, code));
                }
            }
            log.InfoFormat("Restart scheduled on {0} for {1:u}", host, whenUtc);
            return WhenText(host, whenUtc, clock);
        }

        /// <summary>"Restart at 10:00 PM Sun 12/6 your time (9:00 PM on DEV02's clock)", plus a warning when its clock is off.</summary>
        internal static string WhenText(string host, DateTime whenUtc, DeviceClock clock)
        {
            DateTime mine = whenUtc.ToLocalTime();
            string text = string.Format("Restart at {0:t} {0:ddd M/d} your time", mine);
            if (clock != null)
            {
                DateTime theirs = whenUtc + clock.Offset;
                if (theirs != mine) text += string.Format(" ({0:t} {0:ddd M/d} on {1}'s clock)", theirs, host);
                if (clock.Skew.Duration() > ClockTolerance)
                    text += string.Format(". {0}'s clock is {1} {2}, and the restart runs on its clock", host, ClientActions.FormatUptime(clock.Skew.Duration()), clock.Skew > TimeSpan.Zero ? "fast" : "slow");
            }
            return text;
        }

        /// <summary>The device's UTC offset and how far its clock is from the console's.</summary>
        internal sealed class DeviceClock
        {
            public TimeSpan Offset, Skew;
        }

        /// <summary>From Win32_OperatingSystem's LocalDateTime ("20261206210000.000000-360"); null if it can't be read.</summary>
        internal static DeviceClock ReadClock(string host)
        {
            try
            {
                using (ManagementObject os = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, "cimv2"), "SELECT LocalDateTime FROM Win32_OperatingSystem"))
                {
                    return ParseClock(os?["LocalDateTime"] as string, DateTime.UtcNow);
                }
            }
            catch (Exception ex) when (ex is ManagementException || ex is UnauthorizedAccessException || ex is System.Runtime.InteropServices.COMException)
            {
                log.Warn("Couldn't read " + host + "'s clock", ex);
                return null;
            }
        }

        internal static DeviceClock ParseClock(string dmtf, DateTime consoleUtc)
        {
            if (dmtf == null || dmtf.Length < 25 || (dmtf[21] != '+' && dmtf[21] != '-')) return null;
            if (!DateTime.TryParseExact(dmtf.Substring(0, 14), "yyyyMMddHHmmss", CultureInfo.InvariantCulture, DateTimeStyles.None, out DateTime local)) return null;
            if (!int.TryParse(dmtf.Substring(22, 3), NumberStyles.None, CultureInfo.InvariantCulture, out int minutes)) return null;
            TimeSpan offset = TimeSpan.FromMinutes(dmtf[21] == '-' ? -minutes : minutes);
            DateTime deviceUtc = DateTime.SpecifyKind(local - offset, DateTimeKind.Utc);
            return new DeviceClock { Offset = offset, Skew = deviceUtc - consoleUtc };
        }

        /// <summary>
        /// Removes \Layer8\Restart if it's there, and returns when it was going to run (UTC), or null when there
        /// wasn't one. A missing Task Scheduler provider (very old Windows) counts as none.
        /// </summary>
        internal static DateTime? Remove(string host)
        {
            ManagementScope scheduler;
            try
            {
                scheduler = Utility.GetWMIScope(host, SchedulerNamespace);
            }
            catch (ManagementException ex) when (ex.ErrorCode == ManagementStatus.InvalidNamespace)
            {
                return null;
            }

            string query = string.Format("SELECT * FROM MSFT_ScheduledTask WHERE TaskPath = '{0}' AND TaskName = '{1}'", TaskFolder.Replace(@"\", @"\\"), TaskName);
            foreach (ManagementObject task in Utility.SearchWMIToList(scheduler, query))
            {
                using (task)
                {
                    DateTime? when = StartOf(task);
                    try
                    {
                        task.Delete();
                    }
                    catch (ManagementException ex) when (ex.ErrorCode == ManagementStatus.NotSupported || ex.ErrorCode == ManagementStatus.ProviderNotCapable)
                    {
                        // Older providers can't delete through WMI; Task Scheduler's own tool can. It runs on the device as you.
                        ClientActions.StartRemoteProcess(host, "schtasks.exe /delete /tn \"" + TaskFolder + TaskName + "\" /f", "schtasks.exe");
                    }
                    log.InfoFormat("Removed the scheduled restart on {0} (was {1:u})", host, when);
                    return when ?? DateTime.MinValue;
                }
            }
            return null;
        }

        /// <summary>The task's first trigger's start, in UTC, or null if it has none Layer8 can read.</summary>
        private static DateTime? StartOf(ManagementObject task)
        {
            if (!(task["Triggers"] is ManagementBaseObject[] triggers) || triggers.Length == 0) return null;
            string start = triggers[0]["StartBoundary"] as string;
            return DateTimeOffset.TryParse(start, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out DateTimeOffset parsed)
                ? parsed.UtcDateTime
                : (DateTime?)null;
        }

        internal static string CurrentAccount()
        {
            try
            {
                using (WindowsIdentity me = WindowsIdentity.GetCurrent()) return me.Name;
            }
            catch (SecurityException)
            {
                return "an admin";
            }
        }
    }

    /// <summary>What Restart Computer's dialog chose: AtUtc null means now, with the 5-minute warning.</summary>
    internal sealed class RestartChoice
    {
        public DateTime? AtUtc;
        public string Message;
    }

    /// <summary>Restart Computer's "when" and message. The Yes/No question with the device count still comes after it.</summary>
    internal static class RestartDialog
    {
        private static string lastMessage = RestartSchedule.DefaultMessage;

        /// <summary>The choice, or null when canceled.</summary>
        public static RestartChoice Ask()
        {
            using (Form form = new Form())
            {
                form.SuspendLayout();
                form.AutoScaleDimensions = new SizeF(6F, 13F);
                form.AutoScaleMode = AutoScaleMode.Font;
                form.Text = "Restart Computer";
                form.ClientSize = new Size(440, 210);
                form.FormBorderStyle = FormBorderStyle.FixedDialog;
                form.StartPosition = FormStartPosition.CenterParent;
                form.MinimizeBox = false;
                form.MaximizeBox = false;
                form.ShowInTaskbar = false;

                RadioButton now = new RadioButton { Text = "In 5 minutes", Location = new Point(12, 12), AutoSize = true, Checked = true };
                RadioButton at = new RadioButton { Text = "At (your time):", Location = new Point(12, 40), AutoSize = true };
                DateTimePicker when = new DateTimePicker
                {
                    Format = DateTimePickerFormat.Custom,
                    CustomFormat = "ddd M/d/yyyy  h:mm tt",
                    Location = new Point(130, 38),
                    Size = new Size(190, 20),
                    Value = DefaultTime(DateTime.Now),
                    Enabled = false,
                };
                Label utc = new Label { Location = new Point(326, 41), Size = new Size(110, 18) };
                Label note = new Label
                {
                    Text = "Each device restarts at this moment, whatever its own time zone. One that's off then isn't restarted later. Up to 14 days ahead.",
                    Location = new Point(28, 64), Size = new Size(400, 30),
                };
                Label messageLabel = new Label { Text = "Message for whoever is signed in (they get it 5 minutes before):", Location = new Point(12, 100), AutoSize = true };
                TextBox message = new TextBox { Text = lastMessage, Location = new Point(12, 120), Size = new Size(416, 20), MaxLength = RestartSchedule.MaxMessageLength };
                Label error = new Label { Location = new Point(12, 148), Size = new Size(416, 18), ForeColor = Color.Firebrick };
                Button ok = new Button { Text = "OK", Location = new Point(272, 176), Size = new Size(75, 23) };
                Button cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, Location = new Point(353, 176), Size = new Size(75, 23) };

                void ShowUtc() => utc.Text = "= " + when.Value.ToUniversalTime().ToString("HH:mm", CultureInfo.InvariantCulture) + " UTC";
                ShowUtc();
                at.CheckedChanged += (s, e) => { when.Enabled = at.Checked; error.Text = string.Empty; };
                when.ValueChanged += (s, e) => { ShowUtc(); error.Text = string.Empty; };

                RestartChoice choice = null;
                ok.Click += (s, e) =>
                {
                    DateTime? atUtc = null;
                    if (at.Checked)
                    {
                        DateTime picked = new DateTime(when.Value.Year, when.Value.Month, when.Value.Day, when.Value.Hour, when.Value.Minute, 0, DateTimeKind.Local);
                        if (picked <= DateTime.Now.AddMinutes(1)) { error.Text = "Pick a time later than now, or choose In 5 minutes."; return; }
                        if (picked > DateTime.Now + RestartSchedule.Furthest) { error.Text = "Pick a time within the next 14 days."; return; }
                        atUtc = picked.ToUniversalTime();
                    }
                    lastMessage = RestartSchedule.CleanMessage(message.Text);
                    choice = new RestartChoice { AtUtc = atUtc, Message = lastMessage };
                    form.DialogResult = DialogResult.OK;
                };

                form.Controls.AddRange(new Control[] { now, at, when, utc, note, messageLabel, message, error, ok, cancel });
                form.AcceptButton = ok;
                form.CancelButton = cancel;
                form.ResumeLayout(false);
                return form.ShowDialog() == DialogResult.OK ? choice : null;
            }
        }

        /// <summary>Tonight at 10 PM, or tomorrow's if that's less than an hour away.</summary>
        internal static DateTime DefaultTime(DateTime localNow)
        {
            DateTime tonight = localNow.Date.AddHours(22);
            return tonight > localNow.AddHours(1) ? tonight : tonight.AddDays(1);
        }
    }
}
