using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.ManagementProvider;
using Microsoft.ConfigurationManagement.AdminConsole.Schema;
using Microsoft.ConfigurationManagement.AdminConsole.DialogFramework;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Management;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Threading;
using System.Windows.Forms;
using System.ServiceProcess;
using System.Reflection;
using System.Threading.Tasks;

namespace Layer8.Device
{
    public static class ClientActions
    {
        private static DeviceProgressDialog deviceProgressDialog;

        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(ClientActions));

        // Find Software's last search, offered again by the next prompt. Runs get their own copy of the search.
        private static string softwareSearch;
        // Send Message's last message, offered again by the next prompt.
        private static string lastMessage;
        private static SynchronizationContext uiContext;

        // A single-device action has no progress dialog, so nothing can cancel it.
        private static CancellationToken CancelToken => deviceProgressDialog?.CancellationTokenSource?.Token ?? CancellationToken.None;

        /// <summary>Console entry point: runs RunClientActionCore behind Layer8's crash guard.</summary>
        public static void RunClientAction(object sender, ScopeNode scopeNode, ActionDescription action, IResultObject selectedResultObjects, PropertyDataUpdated dataUpdatedDelegate, Status status)
        {
            SafeAction.Run(action?.DisplayName ?? "RunClientAction", () => RunClientActionCore(sender, scopeNode, action, selectedResultObjects, dataUpdatedDelegate, status));
        }

        private static void RunClientActionCore(object sender, ScopeNode scopeNode, ActionDescription action, IResultObject selectedResultObjects, PropertyDataUpdated dataUpdatedDelegate, Status status)
        {
            // DialogId is the schedule ID, plus ",full" (anything after a comma) for a full inventory.
            if (string.IsNullOrEmpty(action.DialogId))
            {
                throw new InvalidOperationException("The client action '" + action.DisplayName + "' has no schedule ID in the menu XML.");
            }
            string[] parts = action.DialogId.Split(',');
            string scheduleId = parts[0];
            bool fullScan = parts.Length > 1;

            ProcessAction(scopeNode, action, selectedResultObjects, nameof(ClientAction), device => { ClientAction(device, scheduleId, fullScan); return null; });
        }

        /// <summary>Console entry point: runs RunClientActionRestartServiceCore behind Layer8's crash guard.</summary>
        public static void RunClientActionRestartService(object sender, ScopeNode scopeNode, ActionDescription action, IResultObject selectedResultObjects, PropertyDataUpdated dataUpdatedDelegate, Status status)
        {
            SafeAction.Run(action?.DisplayName ?? "RunClientActionRestartService", () => RunClientActionRestartServiceCore(sender, scopeNode, action, selectedResultObjects, dataUpdatedDelegate, status));
        }

        private static void RunClientActionRestartServiceCore(object sender, ScopeNode scopeNode, ActionDescription action, IResultObject selectedResultObjects, PropertyDataUpdated dataUpdatedDelegate, Status status)
        {
            // Always in the progress dialog: a restart takes up to half a minute, and without it nothing on screen says it worked.
            ProcessAction(scopeNode, action, selectedResultObjects, nameof(RestartServiceAsync), device => RestartServiceAsync(device), alwaysShowDialog: true);
        }

        /// <summary>
        /// Console entry point for the client tools (Repair Client, Install Missing Updates, ...). The menu XML
        /// names the tool in DialogId, which must be one of the methods listed in ClientTools.
        /// These always show the progress dialog, so each device's answer is on screen.
        /// </summary>
        public static void RunClientTool(object sender, ScopeNode scopeNode, ActionDescription action, IResultObject selectedResultObjects, PropertyDataUpdated dataUpdatedDelegate, Status status)
        {
            SafeAction.Run(action?.DisplayName ?? "RunClientTool", () =>
            {
                string tool = action?.DialogId;
                if (!PrepareClientTool(tool, out Func<IResultObject, object> run, out string title, out string confirmQuestion)) return;
                ProcessAction(scopeNode, action, selectedResultObjects, tool, run, title, alwaysShowDialog: true, confirmQuestion: confirmQuestion);
            });
        }

        /// <summary>
        /// Gets a client tool ready to run: what runs on each device, the progress window's title (null for the
        /// menu's name) and the question to ask first ({0} is what it runs on; null to run without asking). Find
        /// Software and Send Message ask for their search or message here; false when that's canceled. The console's
        /// menus and the Health Dashboard both start client tools here.
        /// </summary>
        internal static bool PrepareClientTool(string tool, out Func<IResultObject, object> run, out string title, out string confirmQuestion)
        {
            if (tool == null || !ClientTools.TryGetValue(tool, out confirmQuestion))
            {
                throw new InvalidOperationException("Unknown client tool '" + tool + "'.");
            }

            run = null;
            title = null;
            if (tool == nameof(FindSoftware))
            {
                string search = InputPrompt.Ask("Find Software", "Software name, or part of it (for example Chrome, 7-Zip or Office). Add a version test to find old ones: Chrome < 131", softwareSearch);
                if (search == null) return false;
                softwareSearch = search;
                title = "Find Software: " + search;
                run = device => FindSoftware(device, search);
            }
            else if (tool == nameof(RestartComputer))
            {
                RestartChoice choice = RestartDialog.Ask();
                if (choice == null) return false;
                string message = choice.Message;
                if (choice.AtUtc.HasValue)
                {
                    DateTime atUtc = choice.AtUtc.Value;
                    DateTime mine = atUtc.ToLocalTime();
                    title = string.Format("Restart Computer at {0:t} {0:ddd M/d}", mine);
                    confirmQuestion = string.Format("Restart {{0}} at {0:t} on {0:dddd, MMM d} (your time; {1:HH:mm} UTC)?\n\n"
                        + "Each device gets a one-time task that restarts it then, after a 5-minute warning to whoever is signed in, even if programs have unsaved work. "
                        + "A device that's off at that time isn't restarted later. Cancel Restart removes it.", mine, atUtc);
                    run = device => ScheduleRestart(device, atUtc, message);
                }
                else
                {
                    run = device => RestartComputerNow(device, message);
                }
            }
            else if (tool == nameof(SendMessage))
            {
                string message = AskForMessage();
                if (message == null) return false;
                title = "Send Message: " + message;
                run = device => SendMessage(device, message);
            }
            else
            {
                MethodInfo toolMethod = typeof(ClientActions).GetMethod(tool, new[] { typeof(IResultObject) });
                run = device => toolMethod.Invoke(null, new object[] { device });
            }
            return true;
        }

        /// <summary>
        /// Runs a client tool or client action on device records the caller already has (the Health Dashboard's
        /// selected rows), in the same progress window the menus use. The caller has already asked any question.
        /// </summary>
        internal static void RunOnDevices(ActionDescription action, List<IResultObject> devices, string actionName, Func<IResultObject, object> run, string title)
        {
            deviceProgressDialog = new DeviceProgressDialog(action, devices, actionName, run, title)
            {
                Total = devices.Count
            };
            deviceProgressDialog.ShowDialog();
        }

        // Each client tool's method name, and the question to ask before running it ({0} is what it runs on),
        // or null to run without asking.
        private static readonly Dictionary<string, string> ClientTools = new Dictionary<string, string>(StringComparer.Ordinal)
        {
            { nameof(OnlineStatus), null },
            { nameof(QuickStatus), null },
            { nameof(RecentSignIns), null },
            { nameof(WhyNotPatched), null },
            { nameof(Warranty), null },
            { nameof(FindSoftware), null },
            { nameof(MissingUpdates), null },
            { nameof(CheckPendingRestart), null },
            { nameof(InstallMissingUpdates), "Install every missing software update on {0} now?\n\nThis installs the updates deployed to each device (required or available) that it reports as missing, without waiting for their deadlines. A device may restart afterwards, depending on the deployments' restart settings." },
            { nameof(FullMachinePolicyRefresh), null },
            { nameof(TurnOffProvisioningMode), null },
            { nameof(GroupPolicyUpdate), null },
            { nameof(ClientHealthCheck), null },
            { nameof(ClearClientCache), "Clear the ConfigMgr client cache on {0}?\n\nCached content is deleted, except content marked to stay in the cache and content a device is using right now. Devices download content again when they next need it." },
            { nameof(RepairClient), "Repair the ConfigMgr client on {0}?\n\nEach client runs ccmrepair, which restarts the SMS Agent Host service and can take several minutes. Watch ccmrepair.log on the device." },
            { nameof(ClientInfo), null },
            { nameof(SendMessage), null },
            { nameof(RestartComputer), "Restart {0} in 5 minutes?\n\nWhoever is signed in gets a 5-minute warning, then Windows restarts even if programs have unsaved work. Cancel Restart stops it during those 5 minutes." },
            { nameof(CancelRestart), null },
            { nameof(ResetPolicy), "Reset all ConfigMgr policy on {0}?\n\nEach client drops its machine policy and downloads it again, which takes a few minutes and re-runs the evaluation of required deployments." },
            { nameof(DefenderStatus), null },
            { nameof(DefenderQuickScan), "Start a Microsoft Defender quick scan on {0}?\n\nA quick scan takes a few minutes and uses some CPU and disk while it runs." },
            { nameof(BitLockerStatus), null },
            { nameof(CollectLogs), null },
        };

        internal static void ProcessAction(ScopeNode scopeNode, ActionDescription action, IResultObject resultObjects, string actionName, Func<IResultObject, object> run,
                                          string title = null, bool alwaysShowDialog = false, string confirmQuestion = null)
        {
            bool showProgressDialog = alwaysShowDialog;
            if (resultObjects.ObjectClass == "SMS_Collection" || resultObjects.Count > 1)
            {
                showProgressDialog = true;
            }

            int total = resultObjects.Count;
            string targetDescription = total == 1 ? resultObjects["Name"].StringValue : total + " devices";

            if (resultObjects.ObjectClass == "SMS_Collection")
            {
                try
                {
                    string collectionName = resultObjects["Name"].StringValue;
                    total = 0;
                    string query = string.Format("SELECT * FROM SMS_FullCollectionMembership WHERE CollectionID='{0}'", resultObjects["CollectionID"].StringValue);
                    // query processor does not have count implemented?!?!?
                    foreach (IResultObject tmp in resultObjects.ConnectionManager.QueryProcessor.ExecuteQuery(query))
                    {
                        total++;
                    }

                    resultObjects = resultObjects.ConnectionManager.QueryProcessor.ExecuteQuery(query);
                    targetDescription = string.Format("the {0} device{1} in {2}", total, total == 1 ? "" : "s", collectionName);
                }
                catch (SmsQueryException ex)
                {
                    SccmExceptionDialog.ShowDialog(SnapIn.Console, ex);
                    return;
                }
            }

            if (confirmQuestion != null &&
                MessageBox.Show(string.Format(confirmQuestion, targetDescription), action.DisplayName, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
            {
                return;
            }

            // A big run asks first (Layer8 Settings), unless the action already asked its own question.
            int confirmAbove = Layer8Settings.ConfirmAbove;
            if (confirmQuestion == null && confirmAbove > 0 && total > confirmAbove &&
                MessageBox.Show(string.Format("Run {0} on {1}?", action.DisplayName, targetDescription), action.DisplayName,
                                MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
            {
                return;
            }

            if (showProgressDialog)
            {
                deviceProgressDialog = new DeviceProgressDialog(action, resultObjects, actionName, run, title)
                {
                    Total = total
                };
                deviceProgressDialog.ShowDialog();
            }
            else
            {
                deviceProgressDialog = null;
                uiContext = SynchronizationContext.Current;
                foreach (IResultObject resultObject in resultObjects)
                {
                    IResultObject target = resultObject;
                    Task.Run(() => RunAction(target, actionName, run));
                }
            }

            return;
        }

        private static void RunAction(IResultObject resultObject, string actionName, Func<IResultObject, object> run)
        {
            string device = "(unknown device)";
            try
            {
                device = resultObject["Name"].StringValue;
                object result = run(resultObject);
                string outcome = WaitForResult(result);
                log.InfoFormat("{0} on {1}: {2}", actionName, device, outcome ?? "done");
            }
            catch (Exception ex)
            {
                Exception root = SafeAction.Unwrap(ex);
                log.Error(string.Format("{0} on {1} failed", actionName, device), root);
                if (Utility.LocalAccessDeniedReason(device, root) != null)
                    ShowMessage("Access denied on " + device + "." + Environment.NewLine + Environment.NewLine +
                        device + " is the computer the console runs on, and Windows only lets Layer8 into its ConfigMgr client here when the console runs as administrator. Other devices aren't affected." + Environment.NewLine + Environment.NewLine +
                        "Close the console and open it again with Run as administrator.");
                else
                    ShowError(root);
            }
        }

        // An explanation instead of an exception, for an error with a known cause and fix.
        private static void ShowMessage(string text)
        {
            SendOrPostCallback show = state =>
            {
                try
                {
                    MessageBox.Show(text, "Layer8", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                }
                catch (Exception ex)
                {
                    log.Error("Could not show the message", ex);
                }
            };
            if (uiContext != null) uiContext.Post(show, null); else show(null);
        }

        // Single-device actions run on a background thread; show any error back on the console's UI thread.
        private static void ShowError(Exception error)
        {
            SendOrPostCallback show = state =>
            {
                try
                {
                    SccmExceptionDialog.ShowDialog(SnapIn.Console, error);
                }
                catch (Exception ex)
                {
                    log.Error("Could not show the error dialog", ex);
                }
            };
            if (uiContext != null) uiContext.Post(show, null); else show(null);
        }

        /// <summary>
        /// Actions return nothing, a short status for the device's row ("No missing updates"), or a Task of
        /// either. Waits for tasks, so their errors are reported where the action ran instead of being lost.
        /// </summary>
        internal static string WaitForResult(object result)
        {
            if (result is DeviceColumns columns) return columns.Summary ?? columns.Status;
            if (result is Task<string> textTask) return textTask.GetAwaiter().GetResult();
            if (result is Task task)
            {
                task.GetAwaiter().GetResult();
                return null;
            }
            return result as string;
        }

        /// <summary>
        /// Is the device reachable, and if Layer8 can't use it, why not? Checks DNS, ping, the ports Layer8 uses, the
        /// WMI sign-in and C$ (Reachability has the checks and the wording), and says the first thing to fix.
        /// </summary>
        public static DeviceColumns OnlineStatus(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            return Reachability.Columns(Reachability.Check(host, LastOnline(resultObject)));
        }

        /// <summary>
        /// "; last online (when) (site data)" from the console's own record of the device, or "" when the record
        /// doesn't carry it (collection members and Retry's device lists don't).
        /// </summary>
        private static string LastOnline(IResultObject resultObject)
        {
            DateTime? when = SiteTime(resultObject, "CNLastOnlineTime");
            return when.HasValue ? string.Format("; last online {0:g} (site data)", when.Value) : string.Empty;
        }

        /// <summary>
        /// A date from the site's record of an object, in local time, or null when the record doesn't carry it or
        /// it's blank. The SMS Provider hands dates over as WMI text in UTC ("20261104005423.877000+***", where
        /// *** means no offset); the console shows them in local time, and so does this.
        /// </summary>
        internal static DateTime? SiteTime(IResultObject resultObject, string property)
        {
            object value;
            try
            {
                value = resultObject[property].ObjectValue;
            }
            catch (Exception)
            {
                return null;
            }

            if (value is DateTime given)
            {
                return given.Year > 2000 ? given : (DateTime?)null;
            }

            string text = value as string;
            if (text == null || text.Length < 14 ||
                !DateTime.TryParseExact(text.Substring(0, 14), "yyyyMMddHHmmss", System.Globalization.CultureInfo.InvariantCulture,
                    System.Globalization.DateTimeStyles.AssumeUniversal | System.Globalization.DateTimeStyles.AdjustToUniversal, out DateTime utc))
            {
                return null;
            }

            // A value with a real offset ("-480" minutes) is local to that offset: take it off to get UTC.
            if (text.Length >= 25 && (text[21] == '+' || text[21] == '-') &&
                int.TryParse(text.Substring(22, 3), out int minutes))
            {
                utc = utc.AddMinutes(text[21] == '+' ? -minutes : minutes);
            }

            return utc.Year > 2000 ? utc.ToLocalTime() : (DateTime?)null;
        }

        /// <summary>The device's address from DNS, IPv4 when it has one (that's the address people recognise).</summary>
        internal static IPAddress Resolve(string host)
        {
            IPAddress[] addresses;
            try
            {
                addresses = Dns.GetHostAddresses(host);
            }
            catch (SocketException)
            {
                throw new DeviceOfflineException("Not found in DNS");
            }
            IPAddress best = addresses.FirstOrDefault(a => a.AddressFamily == AddressFamily.InterNetwork) ?? addresses.FirstOrDefault();
            if (best == null) throw new DeviceOfflineException("Not found in DNS");
            return best;
        }

        /// <summary>
        /// The quick offline check Layer8 Settings turns on: before connecting, does the device answer on port 135
        /// (WMI) or 445 (file sharing, and the service manager)? One that answers on neither is offline, or
        /// firewalled so nothing Layer8 does would reach it, and saying so takes a second or two instead of the
        /// 20 or more a WMI connection takes to give up.
        /// </summary>
        internal static void EnsureReachable(string host, int timeoutMs)
        {
            IPAddress address = Resolve(host);
            if (!AnyPortAnswers(address, new[] { 135, 445 }, timeoutMs))
            {
                throw new DeviceOfflineException(string.Format("Offline: ports 135 and 445 don't answer ({0})", address));
            }
        }

        /// <summary>
        /// Whether the device answers anything: a ping, or port 135 or 445. Tells "off" from "on, but its firewall
        /// blocks WMI" after WMI reports the RPC server unavailable. Takes up to about two seconds.
        /// </summary>
        internal static bool AnswersAtAll(string host)
        {
            IPAddress address;
            try
            {
                address = Resolve(host);
            }
            catch (DeviceOfflineException)
            {
                return false;
            }

            using (Ping ping = new Ping())
            {
                try
                {
                    if (ping.Send(address, 1000).Status == IPStatus.Success) return true;
                }
                catch (PingException) { }
            }
            return AnyPortAnswers(address, new[] { 135, 445 }, 1000);
        }

        /// <summary>
        /// Tries the ports together and returns as soon as one connects; false when all refuse or the time runs
        /// out. Waits on the connections themselves, so it doesn't tie up a thread per port.
        /// </summary>
        internal static bool AnyPortAnswers(IPAddress address, int[] ports, int timeoutMs)
        {
            List<TcpClient> clients = new List<TcpClient>();
            try
            {
                List<Task> pending = new List<Task>();
                foreach (int port in ports)
                {
                    TcpClient client = new TcpClient(address.AddressFamily);
                    clients.Add(client);
                    Task connect = client.ConnectAsync(address, port);
                    // A connect still running when we give up fails later; observe that so it isn't reported as unhandled.
                    connect.ContinueWith(t => { Exception ignored = t.Exception; }, TaskContinuationOptions.OnlyOnFaulted);
                    pending.Add(connect);
                }

                DateTime giveUp = DateTime.UtcNow.AddMilliseconds(timeoutMs);
                while (pending.Count > 0)
                {
                    int left = (int)(giveUp - DateTime.UtcNow).TotalMilliseconds;
                    if (left <= 0) return false;
                    int done = Task.WaitAny(pending.ToArray(), left);
                    if (done < 0) return false;
                    if (pending[done].Status == TaskStatus.RanToCompletion) return true;
                    pending.RemoveAt(done);   // refused: wait on the others
                }
                return false;
            }
            finally
            {
                foreach (TcpClient client in clients) client.Close();
            }
        }

        /// <summary>
        /// A device's missing software updates by KB number, in two lists: updates deployed to it that it hasn't
        /// installed (the client SDK's CCM_SoftwareUpdate, ComplianceState 0, and any its last scan calls missing that
        /// a deployment targets, CCM_TargetedUpdateEx1), and updates its last scan says it needs that no deployment
        /// covers (the update store's CCM_UpdateStatus, Status Missing, minus the deployed ones). The second list only
        /// knows the products and classifications the site synchronizes.
        /// </summary>
        public static string MissingUpdates(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;

            // Deployed and missing. Keyed by KB: the update store can list one KB under two update IDs.
            ManagementScope clientSdk = Utility.GetWMIScope(host, @"ccm\ClientSDK");
            List<string> deployed = new List<string>();
            HashSet<string> deployedIds = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (ManagementObject update in Utility.SearchWMIToList(clientSdk, "SELECT * FROM CCM_SoftwareUpdate WHERE ComplianceState = 0"))
            {
                using (update)
                {
                    string key = UpdateKey(update["ArticleID"] as string, update["Name"] as string);
                    if (!deployed.Contains(key)) deployed.Add(key);
                    string id = UpdateGuid(PropertyText(update, "UpdateID"));
                    if (id != null) deployedIds.Add(id);
                }
            }

            // Needed but not deployed, from the device's last software update scan.
            List<string> needed = new List<string>();
            string neededNote = null;
            try
            {
                if (!LastUpdateScan(Utility.GetWMIScope(host, @"ccm\ScanAgent")).HasValue)
                {
                    neededNote = "No update scan yet";
                }
                else
                {
                    // Every update a deployment targets, installed or not. CCM_SoftwareUpdate leaves out one the agent
                    // has finished with: on Nov 30 DEV01's scan called its deployed KB5132061 missing, CCM_SoftwareUpdate
                    // was empty, and this list said "Needed, not deployed".
                    HashSet<string> targetedIds = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    foreach (ManagementObject targeted in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\SoftwareUpdates\DeploymentAgent"), "SELECT UpdateId FROM CCM_TargetedUpdateEx1"))
                    {
                        using (targeted)
                        {
                            string id = UpdateGuid(targeted["UpdateId"] as string);
                            if (id != null) targetedIds.Add(id);
                        }
                    }
                    ManagementScope store = Utility.GetWMIScope(host, @"ccm\SoftwareUpdates\UpdatesStore");
                    foreach (ManagementObject update in Utility.SearchWMIToList(store, "SELECT Article, Title, UniqueId FROM CCM_UpdateStatus WHERE Status = 'Missing'"))
                    {
                        using (update)
                        {
                            string key = UpdateKey(update["Article"] as string, update["Title"] as string);
                            string id = UpdateGuid(update["UniqueId"] as string);
                            if (deployed.Contains(key) || (id != null && deployedIds.Contains(id))) continue;
                            if (id != null && targetedIds.Contains(id))
                            {
                                deployed.Add(key);
                                needed.Remove(key);   // the store can list one KB under two IDs, the other one not targeted
                                continue;
                            }
                            if (!needed.Contains(key)) needed.Add(key);
                        }
                    }
                }
            }
            catch (ManagementException ex) when (IsNoClient(ex))
            {
                // A client without the software updates agent has no scan history or update store.
                neededNote = "No update scan results";
            }

            if (deployed.Count == 0 && needed.Count == 0 && neededNote == null) return "No missing updates";
            if (deployed.Count > ShownInRow) log.InfoFormat("MissingUpdates on {0}, deployed and missing, all {1}: {2}", host, deployed.Count, string.Join(", ", deployed));
            if (needed.Count > ShownInRow) log.InfoFormat("MissingUpdates on {0}, needed and not deployed, all {1}: {2}", host, needed.Count, string.Join(", ", needed));
            string deployedPart = deployed.Count == 0 ? "Deployed: none missing" : "Deployed, missing: " + Summarize(deployed);
            string neededPart = neededNote ?? (needed.Count == 0 ? "Nothing else needed" : "Needed, not deployed: " + Summarize(needed));
            return deployedPart + ". " + neededPart;
        }

        // How an update is listed: KB number, or the title when it has none.
        internal static string UpdateKey(string article, string title)
        {
            return !string.IsNullOrEmpty(article) ? "KB" + article : (title ?? "(unnamed update)");
        }

        // The update's GUID, lower case, from an ID that may carry a prefix (such as "Site_.../SUM_<guid>").
        internal static string UpdateGuid(string id)
        {
            if (string.IsNullOrEmpty(id)) return null;
            System.Text.RegularExpressions.MatchCollection guids = System.Text.RegularExpressions.Regex.Matches(id, @"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");
            return guids.Count > 0 ? guids[guids.Count - 1].Value.ToLowerInvariant() : null;
        }

        // A property's text, or null when the class doesn't have it.
        private static string PropertyText(ManagementBaseObject wmiObject, string name)
        {
            foreach (PropertyData property in wmiObject.Properties)
            {
                if (string.Equals(property.Name, name, StringComparison.OrdinalIgnoreCase)) return property.Value as string;
            }
            return null;
        }

        /// <summary>
        /// When the client last finished a software update scan, in local time: the newest LastCompletionTime in its
        /// scan history (CCM_ScanUpdateSourceHistory, one entry per update source it has scanned against). The value
        /// comes marked +000 and really is UTC: 23:24 UTC on the console's computer was the 17:24 (UTC-6) at which
        /// ScanAgent.log reported that scan complete. Null when it has never finished one. List Missing Updates and
        /// the Health Dashboard both ask here; with no software updates agent, IsNoClient recognises the error.
        /// </summary>
        internal static DateTime? LastUpdateScan(ManagementScope scanAgent)
        {
            DateTime? newest = null;
            foreach (ManagementObject source in Utility.SearchWMIToList(scanAgent, "SELECT LastCompletionTime FROM CCM_ScanUpdateSourceHistory"))
            {
                using (source)
                {
                    DateTime? finished = ToDateTime(source["LastCompletionTime"]);
                    if (finished.HasValue && (!newest.HasValue || finished.Value > newest.Value)) newest = finished;
                }
            }
            return newest;
        }

        /// <summary>
        /// Is the software Find Software asked for installed, and which version? Reads the ConfigMgr client's
        /// view of Add/Remove Programs (Win32Reg_AddRemovePrograms and its 64-bit twin), which matches what
        /// hardware inventory reports, but live.
        /// </summary>
        // "Chrome < 131": a name, then an optional comparison against the installed version.
        private static readonly System.Text.RegularExpressions.Regex VersionTest =
            new System.Text.RegularExpressions.Regex(@"^\s*(?<name>.*?)\s*(?<op><=|>=|<|>|=)\s*(?<version>\d+(\.\d+){0,3})\s*$");

        public static string FindSoftware(IResultObject resultObject, string search)
        {
            string host = resultObject["Name"].StringValue;
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");

            string op = null;
            string typed = null;
            Version wanted = null;
            // A test compares as many parts as were typed: "= 156" matches any 156.x, "< 131" means older than 131.
            int parts = 0;
            System.Text.RegularExpressions.Match test = VersionTest.Match(search);
            if (test.Success && test.Groups["name"].Value.Length > 0)
            {
                search = test.Groups["name"].Value;
                op = test.Groups["op"].Value;
                typed = test.Groups["version"].Value;
                parts = typed.Split('.').Length;
                wanted = FirstParts(ParseVersion(typed), parts);
            }

            List<string> found = new List<string>();
            ManagementException missingClass = null;
            int classesRead = 0;
            foreach (string inventoryClass in new[] { "Win32Reg_AddRemovePrograms64", "Win32Reg_AddRemovePrograms" })
            {
                string query = string.Format("SELECT DisplayName, Version FROM {0} WHERE DisplayName LIKE '%{1}%'", inventoryClass, WqlLikeText(search));
                try
                {
                    foreach (ManagementObject program in Utility.SearchWMIToList(cimv2, query, Utility.ContextFor(inventoryClass)))
                    {
                        using (program)
                        {
                            string installedVersion = program["Version"] as string;
                            string entry = ((program["DisplayName"] as string) + " " + installedVersion).Trim();
                            if (op != null)
                            {
                                Version installed = FirstParts(ParseVersion(installedVersion), parts);
                                if (installed == null) entry += " (version not comparable)";
                                else if (!Compare(installed, op, wanted)) continue;
                            }
                            if (!found.Contains(entry, StringComparer.OrdinalIgnoreCase)) found.Add(entry);
                        }
                    }
                    classesRead++;
                }
                catch (ManagementException ex) when (ex.ErrorCode == ManagementStatus.InvalidClass)
                {
                    missingClass = ex;   // the 64-bit class only exists on 64-bit Windows
                }
            }
            if (classesRead == 0 && missingClass != null) throw missingClass;   // neither class: no ConfigMgr client

            if (found.Count == 0) return op == null ? "Not installed" : string.Format("No {0} {1} {2}", search, op, typed);
            found.Sort(StringComparer.OrdinalIgnoreCase);
            if (found.Count > ShownInRow) log.InfoFormat("FindSoftware '{0}' on {1}, all {2}: {3}", search, host, found.Count, string.Join("; ", found));
            return "Installed: " + Summarize(found, "; ");
        }

        /// <summary>A version from Add/Remove Programs text: "131" becomes 131.0, anything after the numbers is ignored.</summary>
        private static Version ParseVersion(string text)
        {
            System.Text.RegularExpressions.Match numbers = System.Text.RegularExpressions.Regex.Match(text ?? string.Empty, @"^\s*(\d+(\.\d+){0,3})");
            if (!numbers.Success) return null;
            string value = numbers.Groups[1].Value;
            if (value.IndexOf('.') < 0) value += ".0";
            return Version.TryParse(value, out Version version) ? version : null;
        }

        /// <summary>The first parts of a version, missing parts as 0: 156.0.4314.58 to 1 part is 156.0.</summary>
        private static Version FirstParts(Version version, int parts)
        {
            if (version == null) return null;
            switch (parts)
            {
                case 1: return new Version(version.Major, 0);
                case 2: return new Version(version.Major, version.Minor);
                case 3: return new Version(version.Major, version.Minor, Math.Max(0, version.Build));
                default: return new Version(version.Major, version.Minor, Math.Max(0, version.Build), Math.Max(0, version.Revision));
            }
        }

        private static bool Compare(Version installed, string op, Version wanted)
        {
            int order = installed.CompareTo(wanted);
            switch (op)
            {
                case "<": return order < 0;
                case "<=": return order <= 0;
                case ">": return order > 0;
                case ">=": return order >= 0;
                default: return order == 0;
            }
        }

        // Rows stay readable: list this many items, then "(+N more)". The log gets the full list.
        private const int ShownInRow = 5;

        internal static string Summarize(List<string> items, string separator = ", ")
        {
            if (items.Count <= ShownInRow) return string.Join(separator, items);
            return string.Join(separator, items.Take(ShownInRow)) + string.Format(" (+{0} more)", items.Count - ShownInRow);
        }

        /// <summary>Text for inside a WQL LIKE '%...%': wildcards and brackets taken literally, quotes escaped.</summary>
        internal static string WqlLikeText(string text)
        {
            return Utility.WqlEscapeString(text);
        }

        /// <summary>
        /// Who's signed in, time since the last restart, free space on C:, IP address and the ConfigMgr client
        /// version, each in its own column of the progress dialog so a collection's answers sort and export like a
        /// spreadsheet. Signed-in users are the owners of explorer.exe, which covers console and Remote Desktop
        /// sessions alike (Win32_ComputerSystem.UserName only knows the console).
        /// </summary>
        public static DeviceColumns QuickStatus(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            DeviceColumns columns = new DeviceColumns { Status = "Online" };
            List<string> parts = new List<string>();

            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            List<string> users = SignedInUsers(cimv2);
            columns.Add("Signed in", users.Count == 0 ? "Nobody" : string.Join(", ", users));
            parts.Add(users.Count == 0 ? "Nobody signed in" : "Signed in: " + string.Join(", ", users));

            TimeSpan? uptime = Uptime(cimv2);
            columns.Add("Up", uptime.HasValue ? FormatUptime(uptime.Value) : null, uptime.HasValue ? (IComparable)uptime.Value : null);
            if (uptime.HasValue) parts.Add("up " + FormatUptime(uptime.Value));

            // A full system drive is a common reason updates and installs fail.
            ManagementObject systemDrive = Utility.GetFirstWMIInstance(cimv2, "SELECT FreeSpace, Size FROM Win32_LogicalDisk WHERE DeviceID = 'C:'");
            if (systemDrive?["FreeSpace"] != null && systemDrive["Size"] != null)
            {
                double free = Convert.ToDouble(systemDrive["FreeSpace"]);
                double size = Convert.ToDouble(systemDrive["Size"]);
                columns.Add("C: free", Utility.FormatBytes(free, "0.#"), free);
                columns.Add("C: size", Utility.FormatBytes(size, "0"), size);
                parts.Add(string.Format("C: {0} free of {1}", Utility.FormatBytes(free, "0.#"), Utility.FormatBytes(size, "0")));
            }
            else
            {
                columns.Add("C: free", null).Add("C: size", null);
            }

            List<string> addresses = IPv4Addresses(cimv2);
            // Sorts by the first address as a number, so 10.0.0.9 comes before 10.0.0.10.
            columns.Add("IP address", string.Join(", ", addresses), addresses.Count > 0 ? (IComparable)AddressKey(addresses[0]) : null);
            if (addresses.Count > 0) parts.Add(string.Join(", ", addresses));

            try
            {
                ManagementScope ccm = Utility.GetWMIScope(host, "ccm");
                ManagementObject client = Utility.GetFirstWMIInstance(ccm, "SELECT ClientVersion FROM SMS_Client");
                string version = client?["ClientVersion"] as string;
                columns.Add("Client", string.IsNullOrEmpty(version) ? "Unknown" : version, Version.TryParse(version, out Version parsed) ? parsed : null);
                parts.Add(string.IsNullOrEmpty(version) ? "client version unknown" : "client " + version);
            }
            catch (ManagementException ex) when (IsNoClient(ex))
            {
                columns.Add("Client", "None");
                parts.Add("no ConfigMgr client");
            }

            columns.Summary = string.Join("; ", parts);
            return columns;
        }

        /// <summary>
        /// Who used each device lately: the last person seen and how, the others, how far back that reaches and where
        /// it came from, in columns that sort and export like Quick Status's. SignInReader has the rules. An offline
        /// device gets the site's record, labelled as the site's. The progress dialog leaves the quick offline check
        /// (Layer8 Settings) to this tool, so that an offline device gets that answer instead of only "Offline".
        /// </summary>
        public static DeviceColumns RecentSignIns(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            int quickCheckMs = Layer8Settings.CheckReachable ? Layer8Settings.ReachableSeconds * 1000 : 0;
            SignInAnswer answer = SignInReader.Read(host, resultObject.ConnectionManager, ResourceId(resultObject), quickCheckMs);
            return SignInReader.Columns(answer);
        }

        /// <summary>
        /// Why each device isn't patched: one verdict, the reason with its evidence, and the menu item to use next, in
        /// columns that sort and export like Quick Status's. PatchReader has the rules. As for Recent Sign-ins, the
        /// progress dialog leaves the quick offline check to this tool, so an offline device gets the site's record.
        /// </summary>
        public static DeviceColumns WhyNotPatched(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            int quickCheckMs = Layer8Settings.CheckReachable ? Layer8Settings.ReachableSeconds * 1000 : 0;
            PatchAnswer answer = PatchReader.Read(host, resultObject.ConnectionManager, ResourceId(resultObject), quickCheckMs);
            return PatchReader.Columns(answer);
        }

        /// <summary>
        /// Each device's manufacturer, model and serial from the site's hardware inventory, and where to check its
        /// warranty, in columns that sort and export like Quick Status's. WarrantyReader has the rules. It reads only
        /// the site, so the progress dialog skips the quick offline check and an offline device answers too.
        /// </summary>
        public static DeviceColumns Warranty(IResultObject resultObject)
        {
            int resourceId = ResourceId(resultObject);
            if (resourceId == 0) return WarrantyReader.NoRecordColumns();
            return WarrantyReader.Columns(WarrantyReader.ReadSite(resultObject.ConnectionManager, resourceId));
        }

        /// <summary>The record's ResourceID, or 0 when it doesn't carry one.</summary>
        internal static int ResourceId(IResultObject resultObject)
        {
            try
            {
                return resultObject["ResourceID"].ObjectValue == null ? 0 : resultObject["ResourceID"].IntegerValue;
            }
            catch (Exception)
            {
                // A record without the property throws rather than answering null (as SiteTime found).
                return 0;
            }
        }

        /// <summary>The IPv4 addresses the device itself reports, which can differ from DNS on VPN or with stale records.</summary>
        internal static List<string> IPv4Addresses(ManagementScope cimv2)
        {
            List<string> addresses = new List<string>();
            foreach (ManagementObject adapter in Utility.SearchWMIToList(cimv2, "SELECT IPAddress FROM Win32_NetworkAdapterConfiguration WHERE IPEnabled = TRUE"))
            {
                using (adapter)
                {
                    foreach (string address in adapter["IPAddress"] as string[] ?? new string[0])
                    {
                        if (IPAddress.TryParse(address, out IPAddress parsed) && parsed.AddressFamily == AddressFamily.InterNetwork && !addresses.Contains(address)) addresses.Add(address);
                    }
                }
            }
            return addresses;
        }

        /// <summary>An IPv4 address as one number, in network order, for sorting.</summary>
        internal static long AddressKey(string address)
        {
            byte[] bytes = IPAddress.Parse(address).GetAddressBytes();
            long key = 0;
            foreach (byte part in bytes) key = (key << 8) | part;
            return key;
        }

        /// <summary>
        /// True when a WMI error means the ConfigMgr client isn't there: no root\ccm namespace, or (on a site
        /// server, which has root\ccm without a client) no client class.
        /// </summary>
        internal static bool IsNoClient(ManagementException ex)
        {
            return ex.ErrorCode == ManagementStatus.InvalidNamespace || ex.ErrorCode == ManagementStatus.InvalidClass;
        }

        /// <summary>
        /// What to say when the device's ConfigMgr client service (CcmExec) is there but not running: the same words as
        /// Why Isn't It Patched? (PatchReader.ClientServiceText). Null when it's running, isn't installed, or can't be
        /// read, so the caller says what it would have said anyway.
        /// </summary>
        internal static string ClientServiceDown(string host)
        {
            try
            {
                using (ManagementObject service = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, "cimv2"), "SELECT State, StartMode FROM Win32_Service WHERE Name = 'CcmExec'"))
                {
                    if (service == null) return null;
                    string state = service["State"] as string;
                    if (string.Equals(state, "Running", StringComparison.OrdinalIgnoreCase)) return null;
                    return PatchReader.ClientServiceText(state ?? "Unknown", service["StartMode"] as string);
                }
            }
            catch (Exception ex) when (ex is ManagementException || ex is System.Runtime.InteropServices.COMException || ex is UnauthorizedAccessException)
            {
                log.Debug("Couldn't read the client service on " + host + ": " + ex.Message);
                return null;
            }
        }

        internal static List<string> SignedInUsers(ManagementScope cimv2)
        {
            List<string> users = new List<string>();
            foreach (ManagementObject explorer in Utility.SearchWMIToList(cimv2, "SELECT Handle FROM Win32_Process WHERE Name = 'explorer.exe'"))
            {
                using (explorer)
                using (ManagementBaseObject owner = explorer.InvokeMethod("GetOwner", null, null))
                {
                    string user = owner?["User"] as string;
                    if (string.IsNullOrEmpty(user)) continue;
                    string domain = owner["Domain"] as string;
                    string name = string.IsNullOrEmpty(domain) ? user : domain + "\\" + user;
                    if (!users.Contains(name, StringComparer.OrdinalIgnoreCase)) users.Add(name);
                }
            }
            return users;
        }

        /// <summary>
        /// How long the device has been up. Windows' uptime counter survives the clock being set after boot, where
        /// LastBootUpTime doesn't, because Windows records it once: a VM that booted with its clock two hours fast
        /// and then synced with the domain reported a boot time two hours late. The boot time is measured against the
        /// device's own clock, so the console's clock doesn't come into it. Null if neither answers.
        ///
        /// The counter can be slow to read the first time on a device: 2 and 5 seconds on the lab's workstations,
        /// 43 on the site server. A tool looking at one device asks it first (counterFirst); the Health Dashboard,
        /// which reads every device in a collection, asks the boot time first and the counter only when the boot
        /// time is missing or in the future.
        /// </summary>
        internal static TimeSpan? Uptime(ManagementScope cimv2, bool counterFirst = true)
        {
            if (counterFirst)
            {
                TimeSpan? counted = UptimeCounter(cimv2);
                if (counted.HasValue) return counted;
            }

            ManagementObject os = Utility.GetFirstWMIInstance(cimv2, "SELECT LastBootUpTime, LocalDateTime FROM Win32_OperatingSystem");
            DateTime? lastBoot = ToDateTime(os?["LastBootUpTime"]);
            DateTime? now = ToDateTime(os?["LocalDateTime"]);
            if (lastBoot.HasValue && now.HasValue && now.Value >= lastBoot.Value) return now.Value - lastBoot.Value;
            return counterFirst ? null : UptimeCounter(cimv2);
        }

        /// <summary>Windows' uptime counter, or null if the device's performance counters don't answer.</summary>
        private static TimeSpan? UptimeCounter(ManagementScope cimv2)
        {
            try
            {
                ManagementObject counter = Utility.GetFirstWMIInstance(cimv2, "SELECT SystemUpTime FROM Win32_PerfFormattedData_PerfOS_System");
                double seconds = Convert.ToDouble(counter?["SystemUpTime"] ?? 0);
                if (seconds > 0) return TimeSpan.FromSeconds(seconds);
            }
            catch (ManagementException ex)
            {
                log.Debug("No uptime counter: " + ex.Message);
            }
            return null;
        }

        internal static string FormatUptime(TimeSpan uptime)
        {
            if (uptime.TotalDays >= 1) return string.Format("{0}d {1}h", (int)uptime.TotalDays, uptime.Hours);
            if (uptime.TotalHours >= 1) return string.Format("{0}h {1}m", (int)uptime.TotalHours, uptime.Minutes);
            return string.Format("{0}m", Math.Max(0, (int)uptime.TotalMinutes));
        }

        /// <summary>
        /// Whether each device is waiting on a restart: every reason (ConfigMgr, Windows servicing, Windows Update, pending
        /// file renames, a computer rename, a domain join), what's waiting, ConfigMgr's deadline, and what's in the way, in
        /// columns that sort and export like Quick Status's. RestartReader has the rules. As for Why Isn't It Patched?, the
        /// progress dialog leaves the quick offline check to this tool, so an offline device gets the site's record.
        /// </summary>
        public static DeviceColumns CheckPendingRestart(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            int quickCheckMs = Layer8Settings.CheckReachable ? Layer8Settings.ReachableSeconds * 1000 : 0;
            RestartAnswer answer = RestartReader.Read(host, resultObject.ConnectionManager, ResourceId(resultObject), quickCheckMs);
            return RestartReader.Columns(answer);
        }

        /// <summary>
        /// Whether the ConfigMgr client is waiting on a restart: "ConfigMgr", or "ConfigMgr (hard restart)", with its
        /// deadline when it has one. Null when it isn't. The Health Dashboard and Why Isn't It Patched? ask here
        /// (RestartReader.ReadConfigMgr has the deadline's rule).
        /// </summary>
        internal static string ConfigMgrRestartReason(ManagementScope clientSdk)
        {
            return RestartReader.ConfigMgrText(RestartReader.ReadConfigMgr(clientSdk));
        }

        /// <summary>
        /// Windows' own restart flags ("Windows servicing", "Windows Update"): the same registry keys Windows itself
        /// uses, read through WMI's registry provider (root\default) in the 64-bit view. Empty when neither is set.
        /// </summary>
        internal static List<string> WindowsRestartReasons(ManagementScope registryScope)
        {
            return RestartReader.WindowsReasons(registryScope, false);
        }

        /// <summary>Installs every update the client reports as missing (ComplianceState 0) from its deployments.</summary>
        public static string InstallMissingUpdates(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            ManagementScope clientSdk = Utility.GetWMIScope(host, @"ccm\ClientSDK");
            List<ManagementObject> missing = Utility.SearchWMIToList(clientSdk, "SELECT * FROM CCM_SoftwareUpdate WHERE ComplianceState = 0");
            if (missing.Count == 0)
            {
                return "No missing updates";
            }

            using (ManagementClass manager = new ManagementClass(clientSdk, new ManagementPath("CCM_SoftwareUpdatesManager"), null))
            using (ManagementBaseObject inParams = manager.GetMethodParameters("InstallUpdates"))
            {
                inParams["CCMUpdates"] = missing.ToArray();
                using (ManagementBaseObject outParams = manager.InvokeMethod("InstallUpdates", inParams, null))
                {
                    CheckReturnValue("InstallUpdates", outParams);
                }
            }
            return string.Format("Installing {0} update{1}", missing.Count, missing.Count == 1 ? "" : "s");
        }

        /// <summary>
        /// Makes the next policy request a full one instead of only the changes (SMS_Client.ResetPolicy 0), then
        /// requests and evaluates machine policy. Doesn't purge policy: Microsoft warns a purge (flag 1) can make
        /// deployed programs run again.
        /// </summary>
        public static string FullMachinePolicyRefresh(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            ObjectGetOptions options = new ObjectGetOptions(null, TimeSpan.FromSeconds(5), true);
            using (ManagementClass client = new ManagementClass(string.Format(@"\\{0}\root\ccm:SMS_Client", host), options))
            {
                client.InvokeMethod("ResetPolicy", new object[] { 0u });
                client.InvokeMethod("TriggerSchedule", new object[] { "{00000000-0000-0000-0000-000000000021}" });   // request machine policy
                client.InvokeMethod("TriggerSchedule", new object[] { "{00000000-0000-0000-0000-000000000022}" });   // evaluate machine policy
            }
            return "Full policy requested";
        }

        /// <summary>Starts ccmrepair on the client (SMS_Client.RepairClient). It runs on its own for several minutes.</summary>
        public static string RepairClient(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            ObjectGetOptions options = new ObjectGetOptions(null, TimeSpan.FromSeconds(5), true);
            using (ManagementClass client = new ManagementClass(string.Format(@"\\{0}\root\ccm:SMS_Client", host), options))
            {
                client.InvokeMethod("RepairClient", null);
            }
            return "Repair started (see ccmrepair.log)";
        }

        /// <summary>
        /// Takes the client out of provisioning mode (SMS_Client.SetClientProvisioningMode false). A client left
        /// in it after a task sequence ignores policy, so nothing deploys to it.
        /// </summary>
        public static string TurnOffProvisioningMode(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;

            // Read the current state first so the result says whether this changed anything.
            bool wasOn = ProvisioningModeOn(Utility.GetWMIScope(host, "default"));

            ObjectGetOptions options = new ObjectGetOptions(null, TimeSpan.FromSeconds(5), true);
            using (ManagementClass client = new ManagementClass(string.Format(@"\\{0}\root\ccm:SMS_Client", host), options))
            {
                client.InvokeMethod("SetClientProvisioningMode", new object[] { false });
            }
            return wasOn ? "Was in provisioning mode; turned it off" : "Wasn't in provisioning mode";
        }

        /// <summary>
        /// Whether the client is in provisioning mode, where it ignores policy (often left on by a failed task
        /// sequence): HKLM\SOFTWARE\Microsoft\CCM\CcmExec ProvisioningMode, read through root\default.
        /// </summary>
        internal static bool ProvisioningModeOn(ManagementScope registryScope)
        {
            return string.Equals(ProvisioningModeValue(registryScope), "true", StringComparison.OrdinalIgnoreCase);
        }

        /// <summary>
        /// The client's ProvisioningMode value ("true" or "false"), or null when it has none. Read in the 64-bit view,
        /// where the client keeps it. The console is 32-bit, and without the context WMI's registry provider answered
        /// from the 32-bit view, which on both lab clients and the site server had no ProvisioningMode value: a client
        /// in provisioning mode read as out of it.
        /// </summary>
        internal static string ProvisioningModeValue(ManagementScope registryScope)
        {
            InvokeMethodOptions options = new InvokeMethodOptions { Context = Utility.Provider64Context() };
            using (ManagementClass registry = new ManagementClass(registryScope, new ManagementPath("StdRegProv"), null))
            using (ManagementBaseObject inParams = registry.GetMethodParameters("GetStringValue"))
            {
                inParams["hDefKey"] = 0x80000002u;   // HKEY_LOCAL_MACHINE
                inParams["sSubKeyName"] = @"SOFTWARE\Microsoft\CCM\CcmExec";
                inParams["sValueName"] = "ProvisioningMode";
                using (ManagementBaseObject outParams = registry.InvokeMethod("GetStringValue", inParams, options))
                {
                    return outParams["sValue"] as string;
                }
            }
        }

        /// <summary>Retry Failed Devices for an application: the client re-evaluates its application deployments now.</summary>
        public static string RetryApplication(IResultObject resultObject)
        {
            TriggerSchedules(resultObject["Name"].StringValue, "{00000000-0000-0000-0000-000000000121}");
            return "Application evaluation started";
        }

        /// <summary>Retry Failed Devices for software updates: a fresh scan, then the update deployments are re-evaluated.</summary>
        public static string RetryUpdates(IResultObject resultObject)
        {
            TriggerSchedules(resultObject["Name"].StringValue, "{00000000-0000-0000-0000-000000000113}", "{00000000-0000-0000-0000-000000000108}");
            return "Update scan and evaluation started";
        }

        private static void TriggerSchedules(string host, params string[] scheduleIds)
        {
            ObjectGetOptions options = new ObjectGetOptions(null, TimeSpan.FromSeconds(5), true);
            using (ManagementClass client = new ManagementClass(string.Format(@"\\{0}\root\ccm:SMS_Client", host), options))
            {
                foreach (string scheduleId in scheduleIds)
                {
                    client.InvokeMethod("TriggerSchedule", new object[] { scheduleId });
                }
            }
        }

        /// <summary>The client's cache folder (CacheConfig.Location, such as C:\Windows\ccmcache), or null when it doesn't say.</summary>
        internal static string CacheFolder(ManagementScope scope)
        {
            using (ManagementObject config = Utility.GetFirstWMIInstance(scope, "SELECT * FROM CacheConfig WHERE ConfigKey='Cache'"))
            {
                return config?["Location"] as string;
            }
        }

        /// <summary>
        /// The admin-share path of one cached item's folder (\\host\C$\Windows\ccmcache\1a), or null when the
        /// folder the device reports isn't a folder directly inside its cache folder. The delete trusts nothing else
        /// the device says: a Location of "C:" used to become \\host\C$ and the recursive delete started on the whole
        /// drive. Every cached item is a folder directly in the cache folder, so that's all this lets through.
        /// </summary>
        internal static string CacheItemShare(string host, string cacheFolder, string location)
        {
            if (string.IsNullOrWhiteSpace(host) || !IsLocalFolder(cacheFolder) || !IsLocalFolder(location)) return null;
            string root, item;
            try
            {
                root = Path.GetFullPath(cacheFolder).TrimEnd('\\');
                item = Path.GetFullPath(location).TrimEnd('\\');
            }
            catch (Exception ex) when (ex is ArgumentException || ex is NotSupportedException || ex is PathTooLongException)
            {
                return null;
            }
            // A cache folder at the root of a drive would let an item be any folder on it.
            if (root.Length <= 2) return null;
            if (!Utility.IsInside(root, item)) return null;
            if (!string.Equals(Path.GetDirectoryName(item), root, StringComparison.OrdinalIgnoreCase)) return null;
            return string.Format(@"\\{0}\{1}${2}", host, item[0], item.Substring(2));
        }

        // A local folder on the device, as WMI gives it: a drive letter, a colon and a backslash (C:\...).
        private static bool IsLocalFolder(string path) =>
            path != null && path.Length >= 3 && char.IsLetter(path[0]) && path[1] == ':' && path[2] == '\\';

        /// <summary>
        /// Deletes the client's cached content (folders and CacheInfoEx entries), the same way the Client Cache
        /// window does, but for every device at once. Content marked to persist in the cache stays; content in use
        /// can't be deleted and is counted as skipped.
        /// </summary>
        public static string ClearClientCache(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            ManagementScope scope = Utility.GetWMIScope(host, @"ccm\SoftMgmtAgent");
            int cleared = 0, kept = 0, skipped = 0, outside = 0;
            double freedKilobytes = 0;
            string cacheFolder = CacheFolder(scope);
            if (string.IsNullOrEmpty(cacheFolder))
            {
                return "The client didn't say where its cache folder is (CacheConfig), so nothing was deleted";
            }
            foreach (ManagementObject item in Utility.SearchWMIToList(scope, "SELECT * FROM CacheInfoEx"))
            {
                using (item)
                {
                    if (Convert.ToInt64(item["PersistInCache"] ?? 0) != 0)
                    {
                        kept++;
                        continue;
                    }
                    string location = item["Location"] as string;
                    try
                    {
                        if (!string.IsNullOrEmpty(location))
                        {
                            string share = CacheItemShare(host, cacheFolder, location);
                            if (share == null)
                            {
                                // Not one folder in the cache: leave the folder and its CacheInfoEx entry alone.
                                outside++;
                                log.WarnFormat("ClearClientCache on {0}: kept {1}: it isn't a folder directly in the cache folder {2}", host, location, cacheFolder);
                                continue;
                            }
                            if (Directory.Exists(share)) Directory.Delete(share, true);
                        }
                        item.Delete();
                        cleared++;
                        freedKilobytes += Convert.ToDouble(item["ContentSize"] ?? 0);
                    }
                    catch (Exception ex) when (ex is IOException || ex is UnauthorizedAccessException)
                    {
                        skipped++;
                        log.WarnFormat("ClearClientCache on {0}: kept {1}: {2}", host, location, ex.Message);
                    }
                }
            }

            if (cleared == 0 && skipped == 0 && outside == 0) return kept > 0 ? string.Format("Nothing to clear ({0} item(s) kept on purpose)", kept) : "Cache already empty";
            string result = string.Format("Cleared {0} item(s), {1} freed", cleared, Utility.FormatBytes(freedKilobytes * Utility.BytesPerKilobyte, "0.#"));
            if (kept > 0) result += string.Format("; {0} kept on purpose", kept);
            if (skipped > 0) result += string.Format("; {0} in use or access denied", skipped);
            if (outside > 0) result += string.Format("; {0} left alone: the client gave a folder outside its cache folder", outside);
            return result;
        }

        /// <summary>
        /// Runs gpupdate for computer policy on the device. "echo n" answers the restart question some policies
        /// ask, so it never waits on a prompt nobody can see. User policy isn't refreshed: that needs the user's own session.
        /// </summary>
        public static string GroupPolicyUpdate(IResultObject resultObject)
        {
            StartRemoteProcess(resultObject["Name"].StringValue, "cmd.exe /c echo n | gpupdate.exe /target:computer /force", "gpupdate");
            return "Computer policy update started";
        }

        /// <summary>Runs the client's own health check (CcmEval.exe), which repairs what it can and writes CcmEval.log.</summary>
        public static string ClientHealthCheck(IResultObject resultObject)
        {
            return StartHealthCheck(resultObject["Name"].StringValue);
        }

        /// <summary>
        /// Starts the client's own health check (CcmEval.exe) on the device, hidden, through the checked WMI connection.
        /// Also the device's Client Health tab's Run button. Not an overload of ClientHealthCheck: the menu finds that
        /// by name.
        /// </summary>
        internal static string StartHealthCheck(string host)
        {
            ManagementObject os = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, "cimv2"), "SELECT WindowsDirectory FROM Win32_OperatingSystem");
            string windows = os?["WindowsDirectory"] as string ?? @"C:\Windows";
            StartRemoteProcess(host, "\"" + Path.Combine(windows, @"CCM\CcmEval.exe") + "\"", "CcmEval.exe");
            return "Health check started (see CcmEval.log)";
        }

        /// <summary>
        /// Starts a program on the device through WMI (Win32_Process.Create), hidden; doesn't wait for it to finish.
        /// On another computer it runs out of sight anyway, but when the device is the one the console runs on,
        /// Windows would otherwise open its window on the admin's own desktop. Returns its process ID.
        /// </summary>
        internal static uint StartRemoteProcess(string host, string commandLine, string programName)
        {
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            using (ManagementClass process = new ManagementClass(cimv2, new ManagementPath("Win32_Process"), null))
            using (ManagementClass startupClass = new ManagementClass(cimv2, new ManagementPath("Win32_ProcessStartup"), null))
            using (ManagementObject startup = startupClass.CreateInstance())
            using (ManagementBaseObject inParams = process.GetMethodParameters("Create"))
            {
                startup["ShowWindow"] = (ushort)0;   // SW_HIDE
                inParams["CommandLine"] = commandLine;
                inParams["ProcessStartupInformation"] = startup;
                using (ManagementBaseObject outParams = process.InvokeMethod("Create", inParams, null))
                {
                    long code = Convert.ToInt64(outParams?["ReturnValue"] ?? 0);
                    switch (code)
                    {
                        case 0: return Convert.ToUInt32(outParams["ProcessId"]);
                        case 2: throw new UnauthorizedAccessException("Access denied starting " + programName + " on " + host + ".");
                        case 9: throw new FileNotFoundException(programName + " isn't on " + host + ".");
                        default: throw new InvalidOperationException(string.Format("Starting {0} on {1} failed (Win32_Process.Create returned {2}).", programName, host, code));
                    }
                }
            }
        }

        private static void CheckReturnValue(string methodName, ManagementBaseObject outParams)
        {
            object value = outParams?["ReturnValue"];
            if (value != null && Convert.ToInt64(value) != 0)
            {
                throw new InvalidOperationException(string.Format("{0} returned error {1} (0x{1:X}).", methodName, Convert.ToInt64(value)));
            }
        }

        internal static bool IsTrue(object value)
        {
            return value is bool flag && flag;
        }

        internal static DateTime? ToDateTime(object dmtfValue)
        {
            string text = dmtfValue as string;
            if (string.IsNullOrEmpty(text)) return null;
            try
            {
                DateTime value = ManagementDateTimeConverter.ToDateTime(text);
                return value.Year > 2000 ? value : (DateTime?)null;   // no deadline comes back as 1970
            }
            catch (Exception)
            {
                return null;
            }
        }

        /// <summary>Site, management point, client version and client GUID, straight from the client.</summary>
        /// <summary>Site, management point, client version and client GUID, each in its own column (1.4.0); the log line as before.</summary>
        public static DeviceColumns ClientInfo(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            ManagementScope ccm = Utility.GetWMIScope(host, "ccm");
            List<string> parts = new List<string>();
            string site = null, managementPoint = null, version = null, clientId = null;
            using (ManagementObject authority = Utility.GetFirstWMIInstance(ccm, "SELECT Name, CurrentManagementPoint FROM SMS_Authority"))
            {
                if (authority != null)
                {
                    site = (authority["Name"] as string ?? "").Replace("SMS:", "");
                    managementPoint = authority["CurrentManagementPoint"] as string;
                    parts.Add(string.Format("site {0} via {1}", site, managementPoint));
                }
            }
            using (ManagementObject client = Utility.GetFirstWMIInstance(ccm, "SELECT ClientVersion FROM SMS_Client"))
            {
                if (client != null)
                {
                    version = client["ClientVersion"] as string;
                    parts.Add("client " + version);
                }
            }
            using (ManagementObject identity = Utility.GetFirstWMIInstance(ccm, "SELECT ClientId FROM CCM_Client"))
            {
                if (identity != null)
                {
                    clientId = identity["ClientId"] as string;
                    parts.Add(clientId);
                }
            }
            return new DeviceColumns { Status = parts.Count == 0 ? "No client details" : "Online", Summary = parts.Count == 0 ? "No client details" : string.Join("; ", parts) }
                .Add("Site", site).Add("Management point", managementPoint)
                .Add("Client", version, Version.TryParse(version, out Version parsed) ? parsed : null)
                .Add("Client ID", clientId);
        }

        /// <summary>Restarts the device after a 5-minute warning to whoever is signed in, with the usual message.</summary>
        public static string RestartComputer(IResultObject resultObject)
        {
            return RestartComputerNow(resultObject, RestartSchedule.DefaultMessage);
        }

        /// <summary>
        /// Restarts the device after a 5-minute warning with this message. A restart Layer8 scheduled for later is
        /// removed first: the device is restarting now, and the old task would restart it again.
        /// </summary>
        internal static string RestartComputerNow(IResultObject resultObject, string message)
        {
            string host = resultObject["Name"].StringValue;
            DateTime? replaced = null;
            try
            {
                replaced = RestartSchedule.Remove(host);
            }
            catch (ManagementException ex)
            {
                log.Warn("Couldn't check " + host + " for a scheduled restart", ex);
            }
            ManagementScope cimv2 = Utility.GetWMIScope(host, "cimv2");
            using (ManagementObject os = Utility.GetFirstWMIInstance(cimv2, "SELECT * FROM Win32_OperatingSystem"))
            {
                if (os == null) throw new InvalidOperationException("No Win32_OperatingSystem on this device");
                using (ManagementBaseObject inParams = os.GetMethodParameters("Win32ShutdownTracker"))
                {
                    inParams["Timeout"] = 300u;                                  // seconds of warning
                    inParams["Comment"] = RestartSchedule.CleanMessage(message);
                    inParams["ReasonCode"] = 0x80040001u;                        // planned, application, maintenance
                    inParams["Flags"] = 6;                                       // 2 restart + 4 force
                    using (ManagementBaseObject outParams = os.InvokeMethod("Win32ShutdownTracker", inParams, null))
                    {
                        uint code = Convert.ToUInt32(outParams["ReturnValue"]);
                        if (code != 0) throw new InvalidOperationException(string.Format("Windows refused the restart (Win32ShutdownTracker returned {0})", code));
                    }
                }
            }
            // Windows' own warning for a remote restart comes from session 0, and on DEV02 (Windows 11 build 26300)
            // the signed-in user saw nothing; msg.exe puts the message on their screen, as Send Message does. Best effort:
            // the restart is already under way.
            try
            {
                StartRemoteProcess(host, "msg.exe " + RestartSchedule.MessageArguments(message), "msg.exe");
            }
            catch (Exception ex) when (ex is ManagementException || ex is UnauthorizedAccessException || ex is FileNotFoundException || ex is InvalidOperationException)
            {
                log.Warn("Couldn't show the restart message on " + host, ex);
            }
            log.InfoFormat("Restart requested on {0}, in 5 minutes", host);
            return replaced.HasValue ? "Restarting in 5 minutes (replaces the restart scheduled for later)" : "Restarting in 5 minutes";
        }

        /// <summary>Schedules the restart for a time (UTC) as a one-time task on the device; RestartSchedule has how.</summary>
        internal static string ScheduleRestart(IResultObject resultObject, DateTime atUtc, string message)
        {
            return RestartSchedule.Schedule(resultObject["Name"].StringValue, atUtc, message);
        }

        /// <summary>
        /// Removes a restart Layer8 scheduled for later, and cancels a restart countdown Windows is running (shutdown /a),
        /// such as Restart Computer's 5 minutes. ConfigMgr's own restart countdown is not affected.
        /// </summary>
        public static string CancelRestart(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            DateTime? scheduled = RestartSchedule.Remove(host);
            StartRemoteProcess(host, "shutdown.exe /a", "shutdown.exe");
            log.InfoFormat("Restart cancel requested on {0}{1}", host, scheduled.HasValue ? string.Format(" (removed the restart scheduled for {0:u})", scheduled) : string.Empty);
            // Short: it's the Status column. The log line above has the whole story.
            if (!scheduled.HasValue) return "No scheduled restart; countdown stopped if any";
            return scheduled.Value == DateTime.MinValue
                ? "Removed the scheduled restart; countdown stopped if any"
                : string.Format("Removed the {0:t} {0:ddd M/d} restart; countdown stopped if any", scheduled.Value.ToLocalTime());
        }

        /// <summary>The longest message msg.exe passes on whole.</summary>
        internal const int MaxMessageLength = 255;

        /// <summary>Asks for Send Message's text, again while it's too long. Null when the user cancels.</summary>
        private static string AskForMessage()
        {
            string message = lastMessage;
            while (true)
            {
                message = InputPrompt.Ask("Send Message", "Message for whoever is signed in. It pops up on their screen and stays for an hour or until they close it.", message, allowEmpty: true);
                if (message == null) return null;
                string problem = MessageProblem(message);
                if (problem == null)
                {
                    lastMessage = message;
                    return message;
                }
                MessageBox.Show(problem, "Send Message", MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
        }

        /// <summary>
        /// Why msg.exe can't send this text as it is, or null. Over 255 characters it's cut; and msg.exe reads a message
        /// that starts with / as one of its options and one that starts with @ as the name of a file to send.
        /// </summary>
        internal static string MessageProblem(string message)
        {
            string text = (message ?? string.Empty).Trim();
            if (text.Length == 0) return "Type a message to send.";
            if (message.Length > MaxMessageLength) return string.Format("A message can be up to {0} characters; this one is {1}.", MaxMessageLength, message.Length);
            if (text[0] == '/' || text[0] == '@') return "A message can't start with " + text[0] + ": Windows' msg.exe would read it as " + (text[0] == '/' ? "an option" : "a file name") + ". Start it with something else.";
            return null;
        }

        /// <summary>
        /// Pops a message up for everyone signed in to the device, with Windows' own msg.exe run on the device
        /// (msg * reaches every session there, including Remote Desktop ones). Windows heads it with who sent it.
        /// Nothing is sent when nobody is signed in, and the result names who got it.
        /// </summary>
        public static string SendMessage(IResultObject resultObject, string message)
        {
            string problem = MessageProblem(message);
            if (problem != null) throw new ArgumentException(problem, nameof(message));
            string host = resultObject["Name"].StringValue;
            List<string> users = SignedInUsers(Utility.GetWMIScope(host, "cimv2"));
            if (users.Count == 0) return "Nobody signed in; not sent";

            // msg.exe reads the rest of its command line as the message: one line, and a double quote would end it.
            string text = message.Replace('"', '\'').Replace("\r", " ").Replace("\n", " ").Trim();
            StartRemoteProcess(host, "msg.exe * /TIME:3600 " + text, "msg.exe");
            // The text isn't logged: it can be about the user.
            log.InfoFormat("Message ({0} characters) sent to {1}: {2}", text.Length, host, string.Join(", ", users));
            return "Sent to " + string.Join(", ", users);
        }

        /// <summary>Purges the client's machine policy and asks for it again (SMS_Client.ResetPolicy, then Machine Policy).</summary>
        public static string ResetPolicy(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            ManagementScope ccm = Utility.GetWMIScope(host, "ccm");
            using (ManagementClass client = new ManagementClass(ccm, new ManagementPath("SMS_Client"), null))
            using (ManagementBaseObject inParams = client.GetMethodParameters("ResetPolicy"))
            {
                inParams["uFlags"] = 1u;   // 1 = purge all machine policy, not just what has expired
                using (client.InvokeMethod("ResetPolicy", inParams, null)) { }
            }
            ClientAction(resultObject, "{00000000-0000-0000-0000-000000000021}", false);   // Machine Policy Retrieval and Evaluation
            log.InfoFormat("Policy reset on {0}", host);
            return "Policy reset; machine policy requested";
        }

        /// <summary>Microsoft Defender at a glance: antivirus and real-time protection, signature age, last quick scan.</summary>
        /// <summary>
        /// Defender's state in columns that sort and export like Quick Status's (1.4.0): antivirus, real-time protection,
        /// signature age and date, last quick scan and running mode. The whole answer, as before, is the log line.
        /// </summary>
        public static DeviceColumns DefenderStatus(IResultObject resultObject)
        {
            DefenderState state;
            try
            {
                state = ReadDefender(resultObject["Name"].StringValue);
            }
            catch (ManagementException ex) when (ex.ErrorCode == ManagementStatus.InvalidNamespace)
            {
                return DefenderColumns("No Microsoft Defender on this device", "No Defender");
            }
            if (state == null) return DefenderColumns("Defender reports no status (another antivirus may be in charge)", "No status");
            List<string> parts = new List<string>
            {
                state.AntivirusOn ? "AV on" : "AV OFF",
                state.RealTimeOn ? "real-time on" : "real-time OFF",
            };
            parts.Add(string.Format("signatures {0} day(s) old{1}", state.SignatureAge, state.SignaturesUpdated.HasValue ? " (" + state.SignaturesUpdated.Value.ToString("g") + ")" : ""));
            bool scanned = state.QuickScanAge < uint.MaxValue;
            parts.Add(scanned ? string.Format("last quick scan {0} day(s) ago", state.QuickScanAge) : "no quick scan yet");
            return new DeviceColumns { Status = "Online", Summary = string.Join(", ", parts) }
                .Add("Antivirus", state.AntivirusOn ? "On" : "OFF")
                .Add("Real-time", state.RealTimeOn ? "On" : "OFF")
                .Add("Signatures (days)", state.SignatureAge?.ToString(CultureInfo.InvariantCulture), state.SignatureAge)
                .Add("Signatures updated", state.SignaturesUpdated?.ToString("g"), state.SignaturesUpdated)
                .Add("Quick scan (days ago)", scanned ? state.QuickScanAge.ToString(CultureInfo.InvariantCulture) : "Never", state.QuickScanAge)
                .Add("Mode", state.RunningMode);
        }

        private static DeviceColumns DefenderColumns(string summary, string antivirus) =>
            new DeviceColumns { Status = "Online", Summary = summary }.Add("Antivirus", antivirus);

        /// <summary>What Microsoft Defender reports about itself (MSFT_MpComputerStatus).</summary>
        internal sealed class DefenderState
        {
            public bool AntivirusOn, RealTimeOn;
            /// <summary>Days since the signatures were updated; null when Defender didn't say.</summary>
            public long? SignatureAge;
            public DateTime? SignaturesUpdated;
            /// <summary>Days since the last quick scan; uint.MaxValue when there hasn't been one.</summary>
            public long QuickScanAge;
            /// <summary>
            /// AMRunningMode, on Defender platforms that report it: "Normal", "Passive Mode", "SxS Passive Mode" or
            /// "EDR Block Mode". Passive means another antivirus is in charge and Defender's protection is off on
            /// purpose. Null on older platforms.
            /// </summary>
            public string RunningMode;

            public bool IsPassive => RunningMode != null && RunningMode.IndexOf("Passive", StringComparison.OrdinalIgnoreCase) >= 0;
        }

        /// <summary>
        /// Defender's status, or null when it reports none (another antivirus may be in charge). Throws a
        /// ManagementException with InvalidNamespace when the device has no Defender. All properties are asked
        /// for: naming AMRunningMode fails the whole query on platforms that don't have it.
        /// </summary>
        internal static DefenderState ReadDefender(string host)
        {
            ManagementScope defender = Utility.GetWMIScope(host, @"Microsoft\Windows\Defender");
            using (ManagementObject status = Utility.GetFirstWMIInstance(defender, "SELECT * FROM MSFT_MpComputerStatus"))
            {
                if (status == null) return null;
                object signatureAge = status["AntivirusSignatureAge"];
                return new DefenderState
                {
                    AntivirusOn = IsTrue(status["AntivirusEnabled"]),
                    RealTimeOn = IsTrue(status["RealTimeProtectionEnabled"]),
                    SignatureAge = signatureAge == null ? (long?)null : Convert.ToInt64(signatureAge),
                    SignaturesUpdated = ToDateTime(status["AntivirusSignatureLastUpdated"]),
                    QuickScanAge = Convert.ToInt64(status["QuickScanAge"] ?? uint.MaxValue),
                    RunningMode = HasProperty(status, "AMRunningMode") ? status["AMRunningMode"] as string : null,
                };
            }
        }

        /// <summary>Starts a Defender quick scan and returns at once (MpCmdRun runs on the device; a WMI scan call would wait for it).</summary>
        public static string DefenderQuickScan(IResultObject resultObject)
        {
            StartDefenderQuickScan(resultObject["Name"].StringValue);
            return "Quick scan started (Defender Status shows it once it's done)";
        }

        internal static void StartDefenderQuickScan(string host)
        {
            // cmd expands %ProgramFiles% on the device; MpCmdRun.exe is always there, whatever Defender platform version runs.
            StartRemoteProcess(host, "cmd.exe /c \"\"%ProgramFiles%\\Windows Defender\\MpCmdRun.exe\" -Scan -ScanType 1\"", "MpCmdRun.exe");
            log.InfoFormat("Defender quick scan started on {0}", host);
        }

        // Win32_EncryptableVolume.GetConversionStatus: ConversionStatus.
        private static readonly string[] ConversionStates = { "fully decrypted", "fully encrypted", "encrypting", "decrypting", "encryption paused", "decryption paused" };

        /// <summary>Is C: protected, and is it still encrypting? Read-only; never touches recovery passwords.</summary>
        /// <summary>C:'s protection and conversion in columns that sort and export (1.4.0); the whole answer, as before, is the log line.</summary>
        public static DeviceColumns BitLockerStatus(IResultObject resultObject)
        {
            BitLockerState state;
            try
            {
                state = ReadBitLocker(resultObject["Name"].StringValue);
            }
            catch (ManagementException ex) when (ex.ErrorCode == ManagementStatus.InvalidNamespace)
            {
                // No BitLocker on this edition, or a server without the BitLocker feature: the dashboard's "Not
                // available". Left to the progress window, any missing namespace reads as "No ConfigMgr client found",
                // which on the lab's site server wasn't what was missing.
                return new DeviceColumns { Status = "Online", Summary = "Not available (no BitLocker WMI namespace)" }.Add("C: protection", "Not available", 3);
            }
            if (state == null) return new DeviceColumns { Status = "Online", Summary = "C: isn't an encryptable volume" }.Add("C: protection", "Not encryptable", 4);
            string protectedText = state.Protection == 1 ? "protected" : state.Protection == 0 ? "not protected" : "protection unknown";
            // Not protected sorts first: the devices to look at.
            int order = state.Protection == 0 ? 0 : state.Protection == 1 ? 2 : 1;
            return new DeviceColumns { Status = "Online", Summary = "C: " + protectedText + (state.Conversion.Length > 0 ? ", " + state.Conversion : "") }
                .Add("C: protection", char.ToUpperInvariant(protectedText[0]) + protectedText.Substring(1), order)
                .Add("Conversion", state.Conversion);
        }

        /// <summary>C:'s BitLocker protection and conversion state. Never touches recovery passwords.</summary>
        internal sealed class BitLockerState
        {
            /// <summary>Win32_EncryptableVolume.ProtectionStatus: 0 off, 1 on, 2 unknown (locked).</summary>
            public uint Protection;
            /// <summary>"fully encrypted", "encrypting 45%" and so on; empty when the volume didn't say.</summary>
            public string Conversion = "";
        }

        /// <summary>C:'s BitLocker state, or null when C: isn't an encryptable volume.</summary>
        internal static BitLockerState ReadBitLocker(string host)
        {
            ManagementScope scope = Utility.GetWMIScope(host, @"cimv2\Security\MicrosoftVolumeEncryption");
            using (ManagementObject volume = Utility.GetFirstWMIInstance(scope, "SELECT * FROM Win32_EncryptableVolume WHERE DriveLetter = 'C:'"))
            {
                if (volume == null) return null;
                BitLockerState state = new BitLockerState { Protection = Convert.ToUInt32(volume["ProtectionStatus"] ?? 2u) };
                using (ManagementBaseObject conversion = volume.InvokeMethod("GetConversionStatus", null, null))
                {
                    if (conversion != null && Convert.ToUInt32(conversion["ReturnValue"]) == 0)
                    {
                        uint status = Convert.ToUInt32(conversion["ConversionStatus"]);
                        state.Conversion = status < ConversionStates.Length ? ConversionStates[status] : "conversion state " + status;
                        if (status == 2 || status == 3 || status == 4 || status == 5) state.Conversion += " " + conversion["EncryptionPercentage"] + "%";
                    }
                }
                return state;
            }
        }

        /// <summary>Copies the device's ConfigMgr client logs and zips them on this computer's desktop, in Layer8 Logs.</summary>
        public static string CollectLogs(IResultObject resultObject)
        {
            string host = resultObject["Name"].StringValue;
            string source = string.Format(@"\\{0}\C$\Windows\CCM\Logs", host);
            if (!Directory.Exists(source)) throw new DeviceOfflineException("Can't reach " + source);

            string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "Layer8 Logs");
            string work = Path.Combine(Path.GetTempPath(), "Layer8-" + host + "-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(work);
            try
            {
                int copied = 0;
                // .log and the rolled-over .lo_ files. The client has them open, so share them both ways: File.Copy
                // asks for read-only sharing and fails on a log that's being written.
                foreach (string file in Directory.EnumerateFiles(source, "*.lo?"))
                {
                    using (FileStream input = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                    using (FileStream output = File.Create(Path.Combine(work, Path.GetFileName(file))))
                    {
                        input.CopyTo(output);
                    }
                    copied++;
                }

                Directory.CreateDirectory(folder);
                string zip = Path.Combine(folder, string.Format("{0} {1:yyyy-MM-dd HHmm}.zip", host, DateTime.Now));
                if (File.Exists(zip)) File.Delete(zip);
                System.IO.Compression.ZipFile.CreateFromDirectory(work, zip, System.IO.Compression.CompressionLevel.Optimal, false);
                log.InfoFormat("Collected {0} client logs from {1} into {2}", copied, host, zip);
                return string.Format("{0} logs saved to {1}", copied, zip);
            }
            finally
            {
                try { Directory.Delete(work, true); } catch (IOException) { }
            }
        }

        /// <summary>
        /// Re-evaluates one deployed configuration baseline now, like Evaluate on the client's Configurations tab.
        /// Found by its unique name (the deployment's ModelName, without a trailing revision) or, failing that, its display name.
        /// </summary>
        public static string EvaluateBaseline(IResultObject resultObject, string baselineName, string displayName)
        {
            string host = resultObject["Name"].StringValue;
            ManagementScope dcm = Utility.GetWMIScope(host, @"ccm\dcm");
            ManagementObject baseline = null;
            foreach (ManagementObject candidate in Utility.SearchWMIToList(dcm, "SELECT * FROM SMS_DesiredConfiguration"))
            {
                bool match = string.Equals(candidate["Name"] as string, baselineName, StringComparison.OrdinalIgnoreCase)
                             || (baseline == null && string.Equals(candidate["DisplayName"] as string, displayName, StringComparison.OrdinalIgnoreCase));
                if (match && (baseline == null || string.Equals(candidate["Name"] as string, baselineName, StringComparison.OrdinalIgnoreCase)))
                {
                    baseline?.Dispose();
                    baseline = candidate;
                }
                else
                {
                    candidate.Dispose();
                }
            }
            if (baseline == null) throw new InvalidOperationException("This device doesn't have the baseline yet (run Machine Policy first)");

            using (baseline)
            using (ManagementClass desired = new ManagementClass(dcm, new ManagementPath("SMS_DesiredConfiguration"), null))
            using (ManagementBaseObject inParams = desired.GetMethodParameters("TriggerEvaluation"))
            {
                inParams["Name"] = baseline["Name"];
                inParams["Version"] = baseline["Version"];
                inParams["IsMachineTarget"] = true;
                inParams["IsEnforced"] = true;
                // Newer clients have PolicyType; when the baseline carries one it must be passed back.
                if (HasProperty(inParams, "PolicyType") && HasProperty(baseline, "PolicyType") && baseline["PolicyType"] != null)
                {
                    inParams["PolicyType"] = baseline["PolicyType"];
                }
                using (desired.InvokeMethod("TriggerEvaluation", inParams, null)) { }
            }
            log.InfoFormat("Baseline '{0}' evaluation started on {1}", displayName, host);
            return "Baseline evaluation started";
        }

        internal static bool HasProperty(ManagementBaseObject wmiObject, string name)
        {
            foreach (PropertyData property in wmiObject.Properties)
            {
                if (string.Equals(property.Name, name, StringComparison.OrdinalIgnoreCase)) return true;
            }
            return false;
        }

        public static void ClientAction(IResultObject resultObject, string scheduleId, bool fullScan)
        {
            try
            {
                if (fullScan)
                {
                    ManagementScope scope = Utility.GetWMIScope(resultObject["Name"].StringValue, @"ccm\InvAgt");
                    ManagementObject result = Utility.GetFirstWMIInstance(scope, string.Format("SELECT * FROM InventoryActionStatus WHERE InventoryActionID = '{0}'", scheduleId));
                    if (result != null)
                        result.Delete();
                }

                ObjectGetOptions o = new ObjectGetOptions(null, TimeSpan.FromSeconds(5), true);
                using (ManagementClass clientaction = new ManagementClass(string.Format(@"\\{0}\root\ccm:SMS_Client", resultObject["Name"].StringValue), o))
                {
                    object[] methodArgs = { scheduleId };
                    clientaction.InvokeMethod("TriggerSchedule", methodArgs);
                }
            }
            catch (Exception)
            {
                throw;
            }
        }

        public static async Task<string> RestartServiceAsync(IResultObject resultObject)
        {
            using (ServiceController service = new ServiceController("SMS Agent Host", resultObject["Name"].StringValue))
            {
                if (service.Status == ServiceControllerStatus.Running)
                {
                    service.Stop();

                    await service.WaitForStatusAsync(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(20), CancelToken);

                    service.Start();
                    return "SMS Agent Host restarted";
                }
                if (service.Status == ServiceControllerStatus.Stopped)
                {
                    service.Start();
                    return "SMS Agent Host was stopped; started it";
                }
                return "SMS Agent Host is " + service.Status + "; left it alone";
            }
        }
    }

    /// <summary>
    /// A device that can't be reached, as an expected answer rather than a fault: the progress dialog shows the
    /// message and counts the device as offline.
    /// </summary>
    public sealed class DeviceOfflineException : Exception
    {
        public DeviceOfflineException(string message) : base(message) { }
    }

    public static class ServiceControllerExtensions
    {
        public static async Task WaitForStatusAsync(this ServiceController controller, ServiceControllerStatus desiredStatus, TimeSpan timeout, CancellationToken cancellationToken)
        {
            var utcNow = DateTime.UtcNow;
            controller.Refresh();
            while (controller.Status != desiredStatus)
            {
                if (DateTime.UtcNow - utcNow > timeout)
                {
                    throw new System.TimeoutException($"Failed to wait for '{controller.ServiceName}' to change status to '{desiredStatus}'.");
                }
                await Task.Delay(250, cancellationToken).ConfigureAwait(false);
                controller.Refresh();
            }
        }
    }
}
