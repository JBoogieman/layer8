using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Management;
using System.Threading;
using System.Windows.Forms;

namespace Layer8.Device
{
    /// <summary>A process as the Processes tab read it: what End Process checks again before ending it.</summary>
    internal sealed class ProcessRow
    {
        public uint ProcessId;
        public string Name, User, CreationDate;
    }

    /// <summary>
    /// System Information's Processes tab (1.5): what's running on the device, who runs it, and what it uses, with End
    /// Process for a hung app. Running Processes is one of the standard right-click tools, and helpdesk uses it for
    /// "why is this PC slow". Reading changes nothing; End Process asks first and refuses Windows' core processes.
    /// </summary>
    internal static class ProcessReader
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(ProcessReader));

        /// <summary>
        /// Processes End Process won't touch: ending one of these crashes or locks up Windows, or (CcmExec) has its own
        /// safer fix. Names as Win32_Process gives them, compared without case.
        /// </summary>
        internal static readonly HashSet<string> Protected = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "System", "System Idle Process", "Idle", "Registry", "Secure System", "Memory Compression",
            "smss.exe", "csrss.exe", "wininit.exe", "winlogon.exe", "services.exe", "lsass.exe", "LsaIso.exe",
            "svchost.exe", "fontdrvhost.exe", "dwm.exe", "MsMpEng.exe", "CcmExec.exe",
        };

        /// <summary>Why a process is protected, for End Process's message.</summary>
        internal static string ProtectedReason(string name)
        {
            if (string.Equals(name, "CcmExec.exe", StringComparison.OrdinalIgnoreCase))
                return "it's the ConfigMgr client: use Fix > Restart SMS Agent Host Service instead";
            if (string.Equals(name, "MsMpEng.exe", StringComparison.OrdinalIgnoreCase))
                return "it's Microsoft Defender, which protects itself";
            if (string.Equals(name, "svchost.exe", StringComparison.OrdinalIgnoreCase))
                return "it hosts several Windows services at once, and ending it stops all of them";
            return "it's part of Windows, and ending it crashes or locks up the device";
        }

        /// <summary>
        /// The device's processes. Handle is in every select because it's Win32_Process's key: without it the rows
        /// have no path, and GetOwner and Terminate can't be called on them.
        /// </summary>
        public static InfoTable Table(string host)
        {
            InfoTable table = new InfoTable("Name", "PID", "User", "Memory", "CPU %", "Started", "Session", "Command line");
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            Dictionary<uint, double> cpu = CpuPercent(cimv2);
            foreach (ManagementObject process in SystemInfoReader.Query(cimv2, "SELECT Handle, Name, ProcessId, WorkingSetSize, CreationDate, SessionId, CommandLine FROM Win32_Process"))
            {
                using (process)
                {
                    uint pid = Convert.ToUInt32(process["ProcessId"]);
                    string name = process["Name"] as string ?? string.Empty;
                    string creation = process["CreationDate"] as string;
                    DateTime? started = ClientActions.ToDateTime(creation);
                    double memory = Convert.ToDouble(process["WorkingSetSize"] ?? 0UL, CultureInfo.InvariantCulture);
                    string user = Owner(process);
                    uint? session = process["SessionId"] == null ? (uint?)null : Convert.ToUInt32(process["SessionId"]);
                    ProcessRow row = new ProcessRow { ProcessId = pid, Name = name, User = user, CreationDate = creation };
                    table.AddTagged(row,
                        name,
                        new InfoCell(pid.ToString(CultureInfo.InvariantCulture), pid),
                        user,
                        InfoCell.Size(memory),
                        cpu.TryGetValue(pid, out double percent) ? new InfoCell(percent.ToString("0.0", CultureInfo.CurrentCulture), percent) : new InfoCell(null),
                        started.HasValue ? new InfoCell(started.Value.ToString("g"), started.Value) : new InfoCell(null),
                        session.HasValue ? new InfoCell(session.Value.ToString(CultureInfo.InvariantCulture), session.Value) : new InfoCell(null),
                        process["CommandLine"] as string);
                }
            }
            table.Note = "CPU % is a one-second sample across all cores";
            return table;
        }

        /// <summary>DOMAIN\user that runs the process, or blank when Windows won't say (its own processes, or one that just ended).</summary>
        private static string Owner(ManagementObject process)
        {
            try
            {
                using (ManagementBaseObject owner = process.InvokeMethod("GetOwner", null, null))
                {
                    if (owner == null || Convert.ToUInt32(owner["ReturnValue"] ?? 1u) != 0) return null;
                    string domain = owner["Domain"] as string;
                    string user = owner["User"] as string;
                    return string.IsNullOrEmpty(domain) ? user : domain + "\\" + user;
                }
            }
            catch (ManagementException)
            {
                return null;
            }
        }

        /// <summary>
        /// Each process's CPU use over one second, as a percent of the whole device (Task Manager's way), from two reads
        /// of the raw counters. The formatted counter class answers 0 on its first read over WMI, so it can't be used.
        /// Empty if the counters can't be read (a broken performance counter library is common): the column stays blank.
        /// </summary>
        private static Dictionary<uint, double> CpuPercent(ManagementScope cimv2)
        {
            Dictionary<uint, double> percent = new Dictionary<uint, double>();
            try
            {
                const string query = "SELECT IDProcess, PercentProcessorTime, Timestamp_Sys100NS FROM Win32_PerfRawData_PerfProc_Process";
                Dictionary<uint, ulong[]> first = RawCpu(cimv2, query);
                Thread.Sleep(1000);
                Dictionary<uint, ulong[]> second = RawCpu(cimv2, query);
                int cores = 1;
                using (ManagementObject system = SystemInfoReader.First(cimv2, "SELECT NumberOfLogicalProcessors FROM Win32_ComputerSystem"))
                {
                    if (system?["NumberOfLogicalProcessors"] != null) cores = Math.Max(1, Convert.ToInt32(system["NumberOfLogicalProcessors"]));
                }
                foreach (KeyValuePair<uint, ulong[]> now in second)
                {
                    if (now.Key == 0 || !first.TryGetValue(now.Key, out ulong[] before)) continue;   // 0 is Idle and _Total
                    double busy = now.Value[0] >= before[0] ? now.Value[0] - before[0] : 0;
                    double elapsed = now.Value[1] > before[1] ? now.Value[1] - before[1] : 0;
                    if (elapsed > 0) percent[now.Key] = Math.Min(100, busy / elapsed / cores * 100);
                }
            }
            catch (ManagementException ex)
            {
                log.Warn("Couldn't read the processes' CPU counters", ex);
            }
            return percent;
        }

        private static Dictionary<uint, ulong[]> RawCpu(ManagementScope cimv2, string query)
        {
            Dictionary<uint, ulong[]> values = new Dictionary<uint, ulong[]>();
            foreach (ManagementObject counter in SystemInfoReader.Query(cimv2, query))
            {
                using (counter)
                {
                    uint pid = Convert.ToUInt32(counter["IDProcess"]);
                    // Two processes with the same name show as name#1; the PID is what tells them apart.
                    values[pid] = new[] { Convert.ToUInt64(counter["PercentProcessorTime"]), Convert.ToUInt64(counter["Timestamp_Sys100NS"]) };
                }
            }
            return values;
        }

        /// <summary>
        /// End Process on the Processes tab: the selected processes, after asking. Refuses Windows' core processes
        /// (and says why) before asking anything.
        /// </summary>
        internal static Func<string> PrepareEnd(IWin32Window owner, string host, IList<object> selected)
        {
            List<ProcessRow> processes = selected.OfType<ProcessRow>().ToList();
            if (processes.Count == 0)
            {
                MessageBox.Show(owner, "Select the process or processes to end.", "End Process", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return null;
            }
            List<ProcessRow> refused = processes.Where(p => Protected.Contains(p.Name)).ToList();
            if (refused.Count > 0)
            {
                MessageBox.Show(owner, "Layer8 won't end " + string.Join("; ", refused.Select(p => string.Format("{0} (PID {1}): {2}", p.Name, p.ProcessId, ProtectedReason(p.Name)))) + ".",
                                "End Process", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return null;
            }

            const int listed = 10;
            string list = string.Join("\n", processes.Take(listed).Select(p => string.Format("{0} (PID {1}){2}", p.Name, p.ProcessId, string.IsNullOrEmpty(p.User) ? string.Empty : ", " + p.User)));
            if (processes.Count > listed) list += string.Format("\n...and {0} more", processes.Count - listed);
            string question = string.Format("End {0} on {1}?\n\n{2}\n\nAnything unsaved in {3} is lost, and whoever is using {3} isn't asked.",
                processes.Count == 1 ? "this process" : "these " + processes.Count + " processes", host, list, processes.Count == 1 ? "it" : "them");
            if (MessageBox.Show(owner, question, "End Process", MessageBoxButtons.YesNo, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return null;
            return () => End(host, processes);
        }

        /// <summary>Ends each process that's still the one that was read; what happened to each, in one line.</summary>
        internal static string End(string host, IList<ProcessRow> processes)
        {
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            List<string> results = new List<string>();
            foreach (ProcessRow row in processes)
            {
                results.Add(string.Format("{0} (PID {1}) {2}", row.Name, row.ProcessId, EndOne(cimv2, row)));
            }
            log.InfoFormat("End Process on {0}: {1}", host, string.Join("; ", results));
            return string.Join("; ", results);
        }

        private static string EndOne(ManagementScope cimv2, ProcessRow row)
        {
            // Windows reuses process IDs: only end it if the PID still has the same name and start time.
            using (ManagementObject process = SystemInfoReader.First(cimv2, string.Format(CultureInfo.InvariantCulture, "SELECT Handle, Name, ProcessId, CreationDate FROM Win32_Process WHERE ProcessId = {0}", row.ProcessId)))
            {
                if (process == null) return "had already ended";
                if (!string.Equals(process["Name"] as string, row.Name, StringComparison.OrdinalIgnoreCase) || !string.Equals(process["CreationDate"] as string, row.CreationDate, StringComparison.Ordinal))
                    return "had already ended (its PID is now another process, left alone)";
                using (ManagementBaseObject input = process.GetMethodParameters("Terminate"))
                {
                    input["Reason"] = 1u;
                    using (ManagementBaseObject output = process.InvokeMethod("Terminate", input, null))
                    {
                        uint code = Convert.ToUInt32(output?["ReturnValue"] ?? 8u);
                        switch (code)
                        {
                            case 0: return "ended";
                            case 2:
                            case 3: return "not ended: access denied";
                            default: return string.Format("not ended (Terminate returned {0})", code);
                        }
                    }
                }
            }
        }
    }
}
