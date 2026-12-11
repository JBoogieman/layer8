using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Management;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Threading.Tasks;

namespace Layer8.Device
{
    /// <summary>
    /// Online Status's checks (1.5): every path Layer8 itself uses to reach a device, and the first thing blocking it
    /// as one plain line with who to ask. The most viewed threads on Recast's forum are all "it can't reach the
    /// device" (firewall ports, access denied, "no such host is known", stale DNS), and Layer8 used to answer
    /// only "online" or "offline". Read-only: it connects and reads, it never changes anything.
    /// </summary>
    internal static class Reachability
    {
        private const int RpcServerUnavailable = unchecked((int)0x800706BA);

        /// <summary>A port Layer8 uses, the column it shows in, and what needs it.</summary>
        internal sealed class PortUse
        {
            public int Port;
            public string Column, Feature, FirewallRule;
        }

        // 135 and 445 are checked on their own below; these are the remote tools, which only some admins use.
        internal static readonly PortUse[] RemoteToolPorts =
        {
            new PortUse { Port = 3389, Column = "Remote Desktop", Feature = "Remote Desktop", FirewallRule = "Remote Desktop" },
            new PortUse { Port = 5985, Column = "PowerShell", Feature = "PowerShell Session", FirewallRule = "Windows Remote Management" },
            new PortUse { Port = 2701, Column = "Remote Control", Feature = "ConfigMgr Remote Control", FirewallRule = "the ConfigMgr Remote Control client setting" },
        };

        internal const string WmiRule = "Windows Management Instrumentation (WMI)";
        internal const string FileSharingRule = "File and Printer Sharing";

        /// <summary>How long the WMI sign-in and the C$ check each get before Layer8 calls them blocked.</summary>
        internal static readonly TimeSpan CheckLimit = TimeSpan.FromSeconds(10);

        /// <summary>What WMI said when Layer8 signed in and asked for the device's name.</summary>
        internal enum WmiAnswer { NotChecked, Ok, Blocked, Denied, Failed }

        internal sealed class Result
        {
            public string Host;
            public IPAddress Address;
            /// <summary>The name the address's reverse record gives (first label), or null when it has none.</summary>
            public string ReverseName;
            public long? PingMs;
            public HashSet<int> OpenPorts = new HashSet<int>();
            public WmiAnswer Wmi;
            public string WmiError;
            /// <summary>The device's own name from WMI, when WMI answered.</summary>
            public string ActualName;
            /// <summary>True, false, or null when C$ wasn't checked (445 closed) or didn't answer in time.</summary>
            public bool? AdminShare;
            public bool AdminShareTimedOut;
            public string LastOnline = string.Empty;

            public bool AnswersAtAll => PingMs.HasValue || OpenPorts.Count > 0;
            public bool WrongComputer => ActualName != null && !SameName(ActualName, Host);
            public bool ReverseMismatch => ReverseName != null && !SameName(ReverseName, Host);
        }

        /// <summary>Runs every check. Throws DeviceOfflineException, with the reason and the fix, when nothing answers.</summary>
        internal static Result Check(string host, string lastOnline)
        {
            Result result = new Result { Host = host, LastOnline = lastOnline ?? string.Empty };
            try
            {
                result.Address = ClientActions.Resolve(host);
            }
            catch (DeviceOfflineException)
            {
                throw new DeviceOfflineException("Not found in DNS: check the name, or ask the DNS team why it has no record" + result.LastOnline);
            }

            // The ports go at the same time as the pings, so a device that blocks ping costs no extra time.
            int[] ports = new[] { 135, 445 }.Concat(RemoteToolPorts.Select(p => p.Port)).ToArray();
            Task<HashSet<int>> portCheck = Task.Run(() => PortsAnswering(result.Address, ports, 1000));
            Task<string> reverse = Task.Run(() => ReverseName(result.Address));
            result.PingMs = PingTime(result.Address);
            result.OpenPorts = portCheck.GetAwaiter().GetResult();
            result.ReverseName = reverse.Wait(TimeSpan.FromSeconds(5)) ? reverse.Result : null;

            if (!result.AnswersAtAll)
            {
                string stale = result.ReverseMismatch
                    ? string.Format(". Its address's reverse record names {0}, so DNS may be stale", result.ReverseName)
                    : string.Empty;
                throw new DeviceOfflineException(string.Format("Offline: no ping reply and no port answers ({0}). It's off, asleep or off this network{1}{2}",
                    result.Address, stale, result.LastOnline));
            }

            if (result.OpenPorts.Contains(135)) CheckWmi(result);
            if (result.OpenPorts.Contains(445)) CheckAdminShare(result);
            return result;
        }

        /// <summary>Signs in to root\cimv2 as the console's account and reads the computer's own name, within CheckLimit.</summary>
        private static void CheckWmi(Result result)
        {
            Task<string> read = Task.Run(() =>
            {
                ManagementScope cimv2 = Utility.GetWMIScope(result.Host, "cimv2");
                using (ManagementObject system = Utility.GetFirstWMIInstance(cimv2, "SELECT Name FROM Win32_ComputerSystem"))
                {
                    return system?["Name"] as string;
                }
            });
            try
            {
                if (!read.Wait(CheckLimit))
                {
                    read.ContinueWith(t => { Exception ignored = t.Exception; }, TaskContinuationOptions.OnlyOnFaulted);
                    result.Wmi = WmiAnswer.Blocked;
                    result.WmiError = "no answer in " + CheckLimit.TotalSeconds + " seconds";
                    return;
                }
                result.ActualName = read.Result;
                result.Wmi = WmiAnswer.Ok;
            }
            catch (AggregateException wrapped)
            {
                Exception root = wrapped.GetBaseException();
                result.WmiError = root.Message.Trim();
                if (Utility.IsAccessDenied(root)) result.Wmi = WmiAnswer.Denied;
                else if (root is COMException com && com.ErrorCode == RpcServerUnavailable) result.Wmi = WmiAnswer.Blocked;
                else result.Wmi = WmiAnswer.Failed;
            }
        }

        /// <summary>Whether \\device\C$ opens for the console's account, within CheckLimit.</summary>
        private static void CheckAdminShare(Result result)
        {
            string share = @"\\" + Utility.ComputerName(result.Host) + @"\C$\Windows";
            Task<bool> open = Task.Run(() => Directory.Exists(share));
            if (open.Wait(CheckLimit))
            {
                result.AdminShare = open.Result;
            }
            else
            {
                result.AdminShareTimedOut = true;
            }
        }

        /// <summary>The columns Online Status shows, in order, and its log line.</summary>
        internal static DeviceColumns Columns(Result r)
        {
            string fix = WhatToFix(r);
            int port = r.OpenPorts.Contains(445) ? 445 : r.OpenPorts.Count > 0 ? r.OpenPorts.Min() : 0;
            string answered = r.PingMs.HasValue ? "Ping" : "Port " + port + " (ping blocked)";
            IComparable addressKey = r.Address.AddressFamily == AddressFamily.InterNetwork ? (IComparable)ClientActions.AddressKey(r.Address.ToString()) : long.MaxValue;
            // The first part is what Online Status has always said; the regression script still compares it.
            string summary = r.PingMs.HasValue
                ? string.Format("Online: ping {0} ms ({1})", r.PingMs.Value, r.Address)
                : string.Format("Online: ping blocked, port {0} answers ({1})", port, r.Address);

            DeviceColumns columns = new DeviceColumns { Status = "Online", Summary = summary + ". " + fix }
                .Add("Answered", answered)
                .Add("Ping (ms)", r.PingMs?.ToString(CultureInfo.InvariantCulture), r.PingMs)
                .Add("IP address", r.Address.ToString(), addressKey)
                .Add("DNS", DnsText(r))
                .Add("WMI", WmiText(r))
                .Add("Files (C$)", ShareText(r));
            foreach (PortUse use in RemoteToolPorts) columns.Add(use.Column, r.OpenPorts.Contains(use.Port) ? "Open" : "Closed");
            return columns.Add("What to fix", fix);
        }

        internal static string DnsText(Result r)
        {
            if (r.WrongComputer) return "Wrong computer";
            if (r.ReverseMismatch) return "Reverse says " + r.ReverseName;
            return r.ReverseName == null ? "OK (no reverse record)" : "OK";
        }

        internal static string WmiText(Result r)
        {
            if (!r.OpenPorts.Contains(135)) return "Port 135 closed";
            switch (r.Wmi)
            {
                case WmiAnswer.Ok: return "OK";
                case WmiAnswer.Blocked: return "Blocked";
                case WmiAnswer.Denied: return "Denied";
                case WmiAnswer.Failed: return "Error";
                default: return string.Empty;
            }
        }

        internal static string ShareText(Result r)
        {
            if (!r.OpenPorts.Contains(445)) return "Port 445 closed";
            if (r.AdminShareTimedOut) return "No answer";
            return r.AdminShare == true ? "OK" : "Denied";
        }

        /// <summary>The first thing blocking Layer8, in the order a fix would go, with who to ask; or that all is well.</summary>
        internal static string WhatToFix(Result r)
        {
            if (r.WrongComputer)
                return string.Format("Wrong computer: DNS sends {0} to {1}, which is {2}. Stale DNS record: ask the DNS team to fix it, and don't trust other tools' answers for {0} until then",
                    r.Host, r.Address, r.ActualName);
            if (!r.OpenPorts.Contains(135))
                return string.Format("Port 135 doesn't answer, so most Layer8 tools can't reach it: turn on the '{0}' firewall rules", WmiRule);
            switch (r.Wmi)
            {
                case WmiAnswer.Blocked:
                    return string.Format("Port 135 answers but WMI doesn't ({0}): the firewall lets 135 through but not WMI's own ports. Turn on the '{1}' firewall rules", r.WmiError, WmiRule);
                case WmiAnswer.Denied:
                    return Utility.LocalAccessDeniedReason(r.Host, new UnauthorizedAccessException())
                        ?? string.Format("Access denied: {0} isn't a local administrator on {1}. Add it (or a group it's in) to {1}'s Administrators", CurrentAccount(), r.Host);
                case WmiAnswer.Failed:
                    return "WMI on the device answered with an error (" + r.WmiError + "): run Client Health Check, or repair WMI on the device";
            }
            if (r.ReverseMismatch && r.ActualName == null)
                return string.Format("DNS may be stale: {0}'s reverse record names {1}. Ask the DNS team to check both records", r.Address, r.ReverseName);
            if (!r.OpenPorts.Contains(445))
                return string.Format("Port 445 doesn't answer: Browse C$ and Collect Logs need the '{0}' firewall rules", FileSharingRule);
            if (r.AdminShareTimedOut)
                return "C$ didn't answer in " + CheckLimit.TotalSeconds + " seconds: Browse C$ and Collect Logs may hang. Check file sharing on the device";
            if (r.AdminShare != true)
                return "C$ refused: Browse C$ and Collect Logs need a local administrator and the admin shares (AutoShareWks) turned on";
            // Short on purpose: it's the last column of a results window. The remote tools are optional, so they're only named.
            List<string> closed = RemoteToolPorts.Where(p => !r.OpenPorts.Contains(p.Port)).Select(p => string.Format("{0} ({1})", p.Column, p.Port)).ToList();
            if (closed.Count == 0) return "Nothing to fix";
            return "Nothing to fix; closed: " + string.Join(", ", closed);
        }

        private static string CurrentAccount()
        {
            try
            {
                using (WindowsIdentity me = WindowsIdentity.GetCurrent()) return me.Name;
            }
            catch (Exception)
            {
                return "your account";
            }
        }

        /// <summary>Two pings, a second each; the reply time, or null when neither answered.</summary>
        private static long? PingTime(IPAddress address)
        {
            using (Ping ping = new Ping())
            {
                for (int attempt = 0; attempt < 2; attempt++)
                {
                    try
                    {
                        PingReply reply = ping.Send(address, 1000);
                        if (reply.Status == IPStatus.Success) return reply.RoundtripTime;
                    }
                    catch (PingException)
                    {
                        return null;
                    }
                }
            }
            return null;
        }

        /// <summary>The first label of the address's reverse record, or null when it has none.</summary>
        private static string ReverseName(IPAddress address)
        {
            try
            {
                string name = Dns.GetHostEntry(address).HostName;
                // Windows hands back the address itself when there's no PTR record.
                if (string.IsNullOrEmpty(name) || IPAddress.TryParse(name, out _)) return null;
                return name.Split('.')[0];
            }
            catch (SocketException)
            {
                return null;
            }
        }

        /// <summary>Same computer name, ignoring case and any domain part.</summary>
        internal static bool SameName(string a, string b)
        {
            return string.Equals(a.Split('.')[0], b.Split('.')[0], StringComparison.OrdinalIgnoreCase);
        }

        /// <summary>
        /// Which of the ports connect within the time, tried together. Waits on the connections themselves, as
        /// ClientActions.AnyPortAnswers does, but for all of them instead of the first.
        /// </summary>
        internal static HashSet<int> PortsAnswering(IPAddress address, int[] ports, int timeoutMs)
        {
            HashSet<int> open = new HashSet<int>();
            List<TcpClient> clients = new List<TcpClient>();
            try
            {
                Dictionary<Task, int> pending = new Dictionary<Task, int>();
                foreach (int port in ports)
                {
                    TcpClient client = new TcpClient(address.AddressFamily);
                    clients.Add(client);
                    Task connect = client.ConnectAsync(address, port);
                    connect.ContinueWith(t => { Exception ignored = t.Exception; }, TaskContinuationOptions.OnlyOnFaulted);
                    pending.Add(connect, port);
                }

                DateTime giveUp = DateTime.UtcNow.AddMilliseconds(timeoutMs);
                while (pending.Count > 0)
                {
                    int left = (int)(giveUp - DateTime.UtcNow).TotalMilliseconds;
                    if (left <= 0) break;
                    Task[] waiting = pending.Keys.ToArray();
                    int done = Task.WaitAny(waiting, left);
                    if (done < 0) break;
                    if (waiting[done].Status == TaskStatus.RanToCompletion) open.Add(pending[waiting[done]]);
                    pending.Remove(waiting[done]);
                }
                return open;
            }
            finally
            {
                foreach (TcpClient client in clients) client.Close();
            }
        }
    }
}
