using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.Schema;
using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.Management;
using System.Windows.Forms;

namespace Layer8.Device
{
    /// <summary>
    /// Why Isn't It Installed?'s verdicts, in the order that picks a device's verdict: the first one found wins and the
    /// rest are listed under Why (approved Dec 9, 2026). Not started was added while writing the rules, for a required
    /// app whose deadline has passed with nothing happening, which none of the approved ones described.
    /// </summary>
    internal enum AppVerdict
    {
        CantReach = 1,
        NoClient,
        NoPolicy,
        RequirementsNotMet,
        Dependency,
        Content,
        Waiting,
        InstallFailed,
        InProgress,
        NotStarted,
        AvailableOnly,
        Installed,
    }

    internal sealed class AppReason
    {
        public AppVerdict Verdict;
        public string Name;
        public string Text;
    }

    /// <summary>One device's answer: its verdict, why, and what the client or the site said.</summary>
    internal sealed class AppAnswer
    {
        public AppVerdict Verdict;
        public string VerdictName;
        public string Why;
        public readonly List<AppReason> Reasons = new List<AppReason>();
        /// <summary>"Installed", "Not installed", or the site's status.</summary>
        public string InstallState;
        /// <summary>What the client is doing with the app, in words, or the site's enforcement state.</summary>
        public string ClientState;
        /// <summary>The app's deadline on the device's clock.</summary>
        public DateTime? Deadline;
        /// <summary>"Device", "Site" or "Site (user deployment)".</summary>
        public string Source;
        /// <summary>The site's answer only: the device's last policy request, local time.</summary>
        public DateTime? AsOf;
        /// <summary>Why the device couldn't be read ("Offline: ..."), when the site answered instead.</summary>
        public string Offline;
        public readonly List<string> Notes = new List<string>();
    }

    /// <summary>The deployment being asked about, as the menu or the Deployment Status window hands it over.</summary>
    internal sealed class AppTarget
    {
        public int AssignmentId;
        /// <summary>The client's CCM_Application.Id: the deployment's ModelName ("ScopeId_.../Application_...").</summary>
        public string AppId;
        public string Name;
        public bool Required;
        /// <summary>Deployed to a user collection: the client's WMI only shows machine-targeted apps, so the site answers.</summary>
        public bool UserTargeted;
    }

    /// <summary>
    /// What the reader found on one device, before judging. Plain data, so the Library checks can make devices up.
    /// Times from the client are on the device's clock.
    /// </summary>
    internal sealed class AppFacts
    {
        public bool NoClient;
        /// <summary>CcmExec's state when it isn't running; null when it is.</summary>
        public string ClientService;
        public string ClientServiceStart;
        public bool Provisioning;
        /// <summary>The app is in CCM_Application (its deployment reached the device's policy).</summary>
        public bool Found;
        public string InstallState;
        public string ApplicabilityState;
        /// <summary>CCM_Application.EvaluationState, -1 when not reported.</summary>
        public int EvaluationState = -1;
        public uint ErrorCode;
        public int PercentComplete;
        public DateTime? Deadline;
        /// <summary>The device's clock now; null when not read (the console's clock stands in).</summary>
        public DateTime? DeviceNow;
        /// <summary>The All deployments maintenance windows, on the device's clock.</summary>
        public readonly List<ServiceWindow> Windows = new List<ServiceWindow>();
        public bool Required;
        public readonly List<string> Notes = new List<string>();
        public DateTime Now = DateTime.Now;
    }

    /// <summary>The site's record of one device for the deployment (offline, or a user deployment).</summary>
    internal sealed class SiteAppFacts
    {
        public bool Found, IsClient;
        public int? ActiveStatus, CheckPass;
        public DateTime? LastPolicyRequest;
        /// <summary>SMS_AppDeploymentAssetDetails' rows for the device: one per deployment type and user.</summary>
        public readonly List<SiteAppRow> Rows = new List<SiteAppRow>();
    }

    internal sealed class SiteAppRow
    {
        /// <summary>1 Success, 2 In progress, 3 Requirements not met, 4 Unknown, 5 Error.</summary>
        public int Status;
        public int Enforcement;
        public uint Error;
        public string User;
    }

    /// <summary>
    /// Why Isn't It Installed?: one verdict per device for one application deployment, with the reason and what to
    /// do next. It reads the client over WMI (the service, provisioning mode, the app in CCM_Application, the clock and
    /// the maintenance windows when they matter). An offline device, and every device of a user deployment, gets the
    /// site's record instead, labelled as the site's. Read-only: it starts no install, evaluation or policy cycle.
    /// </summary>
    public static class AppDiagnosis
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(AppDiagnosis));
        private static readonly TimeSpan SlowStep = TimeSpan.FromSeconds(10);

        /// <summary>The progress window's name for this tool: it leaves the quick offline check to Read, as for Why Isn't It Patched?.</summary>
        internal const string ActionName = "WhyNotInstalled";
        internal const string Title = "Why Isn't It Installed?";

        internal const string DeviceSource = "Device";
        internal const string SiteSource = "Site";
        internal const string UserSource = "Site (user deployment)";

        private const string PolicyCycles = "Client Cycles > Machine Policy Retrieval Cycle, then Application Deployment Evaluation Cycle";
        private const string EvaluationCycle = "Client Cycles > Application Deployment Evaluation Cycle";
        private const string InstallApplication = "Install Application";
        private const string RetryFailed = "Retry Failed Devices";
        private const string Restart = "Power and Users > Restart Computer";
        private const string RestartService = "Fix > Restart SMS Agent Host Service";
        private const string ProvisioningFix = "Fix > Turn Off Provisioning Mode";
        // The detection method didn't find the app after its installer finished: the admin's rule, not the device.
        private const uint NotDetected = 0x87D00324;

        // --- Console entry point -------------------------------------------------------------------------------------

        /// <summary>
        /// Monitoring > Deployments, an application deployment's Layer8 menu: asks which devices (the ones that aren't
        /// installed, or all), then runs on them in the progress window.
        /// </summary>
        public static void WhyNotInstalled(object sender, ScopeNode scopeNode, ActionDescription action, IResultObject selectedResultObjects, PropertyDataUpdated dataUpdatedDelegate, Status status)
        {
            SafeAction.Run(action?.DisplayName ?? Title, () =>
            {
                DeploymentInfo deployment = DeploymentInfo.From(selectedResultObjects);
                string problem = Unsupported(deployment);
                if (problem != null)
                {
                    MessageBox.Show(problem, Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                List<StatusRow> rows;
                Cursor previous = Cursor.Current;
                Cursor.Current = Cursors.WaitCursor;
                try
                {
                    rows = DeploymentStatus.Read(selectedResultObjects.ConnectionManager, deployment, null, System.Threading.CancellationToken.None);
                }
                finally
                {
                    Cursor.Current = previous;
                }
                List<StatusRow> notInstalled = rows.Where(r => r.State != DeployState.Success).ToList();
                bool? everyone = AskWhichDevices(deployment, notInstalled.Count, rows.Count);
                if (!everyone.HasValue) return;
                Run(action, selectedResultObjects.ConnectionManager, deployment, everyone.Value ? rows : notInstalled, null);
            });
        }

        /// <summary>Null when the deployment is one Why Isn't It Installed? can answer for, otherwise why not.</summary>
        internal static string Unsupported(DeploymentInfo deployment)
        {
            if (deployment.FeatureType != DeploymentInfo.Application) return Title + " works for application deployments.";
            if (deployment.Uninstall) return "This is an uninstall deployment. " + Title + " works for install deployments; Deployment Status shows where it stands.";
            if (string.IsNullOrEmpty(deployment.ModelName)) return "The site didn't say which application this deployment is for.";
            return null;
        }

        /// <summary>
        /// Runs on the devices behind the given rows (each once; a user row without a device is left out) in the
        /// progress window. The Deployment Status window calls this for its Why? button.
        /// </summary>
        internal static void Run(ActionDescription action, ConnectionManagerBase connection, DeploymentInfo deployment, IEnumerable<StatusRow> rows, IWin32Window owner)
        {
            List<int> ids = rows.Where(r => r.Id > 0).Select(r => r.Id).Distinct().ToList();
            if (ids.Count == 0)
            {
                MessageBox.Show(owner, "No devices to ask: the site has no status from any device for " + deployment.Software + " yet, or only users without a device.",
                    Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            AppTarget target = new AppTarget
            {
                AssignmentId = deployment.AssignmentId,
                AppId = deployment.ModelName,
                Name = deployment.Software,
                Required = deployment.Required,
                UserTargeted = deployment.UserCollection(connection),
            };
            List<IResultObject> devices = DeploymentRetry.DevicesById(connection, ids);
            int quickCheckMs = Layer8Settings.CheckReachable ? Layer8Settings.ReachableSeconds * 1000 : 0;
            log.InfoFormat("{0}: {1} ({2}) on {3} device(s){4}", Title, deployment.Software, deployment.Collection, devices.Count, target.UserTargeted ? ", a user deployment: the site answers" : string.Empty);
            using (DeviceProgressDialog dialog = new DeviceProgressDialog(action, devices, ActionName,
                device => Columns(Read(device["Name"].StringValue, device.ConnectionManager, ResourceId(device), target, quickCheckMs)),
                Title + ": " + deployment.Software))
            {
                dialog.Total = devices.Count;
                if (owner == null) dialog.ShowDialog();
                else dialog.ShowDialog(owner);
            }
        }

        /// <summary>The menu's question: true for every device, false for the ones not installed, null for Cancel.</summary>
        private static bool? AskWhichDevices(DeploymentInfo deployment, int notInstalled, int all)
        {
            using (Form ask = new Form
            {
                Text = Title,
                FormBorderStyle = FormBorderStyle.FixedDialog,
                StartPosition = FormStartPosition.CenterParent,
                MinimizeBox = false,
                MaximizeBox = false,
                ShowInTaskbar = false,
                ShowIcon = false,
                AutoScaleMode = AutoScaleMode.Font,
                AutoScaleDimensions = new SizeF(6F, 13F),
                ClientSize = new Size(430, 150),
            })
            {
                Label question = new Label
                {
                    Location = new Point(12, 12),
                    Size = new Size(406, 60),
                    Text = string.Format(CultureInfo.CurrentCulture,
                        "Ask each device why {0} isn't installed: {1:N0} of the {2:N0} devices with status for {3} aren't Success.\n\nOnly reads: nothing is installed or evaluated.",
                        deployment.Software, notInstalled, all, deployment.Collection),
                };
                CheckBox everyone = new CheckBox
                {
                    Location = new Point(15, 80),
                    AutoSize = true,
                    Text = string.Format(CultureInfo.CurrentCulture, "All {0:N0} devices, installed ones too", all),
                    Checked = notInstalled == 0,
                };
                Button ok = new Button { Text = "OK", DialogResult = DialogResult.OK, Location = new Point(262, 115), Size = new Size(75, 23) };
                Button cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, Location = new Point(343, 115), Size = new Size(75, 23) };
                ask.Controls.AddRange(new Control[] { question, everyone, ok, cancel });
                ask.AcceptButton = ok;
                ask.CancelButton = cancel;
                if (ask.ShowDialog() != DialogResult.OK) return null;
                return everyone.Checked;
            }
        }

        private static int ResourceId(IResultObject device)
        {
            try
            {
                return device["ResourceID"].ObjectValue == null ? 0 : device["ResourceID"].IntegerValue;
            }
            catch (Exception)
            {
                return 0;
            }
        }

        // --- Reading -------------------------------------------------------------------------------------------------

        /// <summary>
        /// One device's answer: the device's own when it answers, the site's record when it's offline, never mixed. A
        /// user deployment always gets the site's per-user status: remote WMI only sees machine-targeted apps.
        /// </summary>
        internal static AppAnswer Read(string host, ConnectionManagerBase connection, int resourceId, AppTarget target, int quickCheckMs = 0)
        {
            if (target.UserTargeted && connection != null && resourceId > 0)
            {
                AppAnswer user = JudgeSite(ReadSite(connection, resourceId, target.AssignmentId, host));
                user.Source = UserSource;
                return user;
            }
            try
            {
                if (quickCheckMs > 0) ClientActions.EnsureReachable(host, quickCheckMs);
                return Judge(ReadDevice(host, target));
            }
            catch (DeviceOfflineException offline) when (connection != null && resourceId > 0)
            {
                log.InfoFormat("{0} on {1}: {2}; the site's record answers instead", Title, host, offline.Message);
                AppAnswer site = Offline(JudgeSite(ReadSite(connection, resourceId, target.AssignmentId, host)));
                site.Offline = offline.Message;
                return site;
            }
        }

        /// <summary>What the device says about the app. Stops early without a running client, or in provisioning mode.</summary>
        internal static AppFacts ReadDevice(string host, AppTarget target)
        {
            Utility.ComputerName(host);   // a name with \ or .. in it would point somewhere else
            AppFacts facts = new AppFacts { Required = target.Required, Now = DateTime.Now };
            try
            {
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
                Timed(host, "Provisioning mode", () => facts.Provisioning = ClientActions.ProvisioningModeOn(Utility.GetWMIScope(host, "default")));
                if (facts.Provisioning) return facts;
                // CCM_Application refuses a column list and doesn't take every WHERE clause (RestartReader, Dec 5), so
                // every app is listed and this one picked out, the machine-targeted copy first.
                Timed(host, "Application", () =>
                {
                    ManagementObject found = null;
                    foreach (ManagementObject app in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\ClientSDK"), "SELECT * FROM CCM_Application"))
                    {
                        bool match = string.Equals(app["Id"] as string, target.AppId, StringComparison.OrdinalIgnoreCase);
                        if (match && (found == null || (ClientActions.IsTrue(app["IsMachineTarget"]) && !ClientActions.IsTrue(found["IsMachineTarget"]))))
                        {
                            found?.Dispose();
                            found = app;
                        }
                        else app.Dispose();
                    }
                    if (found == null) return;
                    using (found)
                    {
                        // Some properties are lazy: a list query leaves them empty, reading the instance fills them in.
                        if (found["ApplicabilityState"] == null || found["EvaluationState"] == null)
                        {
                            try { found.Get(); }
                            catch (ManagementException ex) { facts.Notes.Add("not all of the app's state could be read: " + ex.Message); }
                        }
                        facts.Found = true;
                        facts.InstallState = found["InstallState"] as string;
                        facts.ApplicabilityState = found["ApplicabilityState"] as string;
                        facts.EvaluationState = found["EvaluationState"] == null ? -1 : Number(found["EvaluationState"]);
                        facts.ErrorCode = found["ErrorCode"] == null ? 0 : unchecked((uint)Convert.ToInt64(found["ErrorCode"], CultureInfo.InvariantCulture));
                        facts.PercentComplete = Number(found["PercentComplete"]);
                        facts.Deadline = PatchReader.DeviceClock(found["Deadline"]);
                    }
                });
            }
            catch (ManagementException ex) when (ClientActions.IsNoClient(ex))
            {
                facts.NoClient = true;
                return facts;
            }
            if (!facts.Found) return facts;

            // The clock and the windows only matter for a required app that isn't installed yet.
            if (facts.Required && !IsInstalled(facts.InstallState))
            {
                Timed(host, "Clock and maintenance windows", () =>
                {
                    using (ManagementObject os = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, "cimv2"), "SELECT LocalDateTime FROM Win32_OperatingSystem"))
                    {
                        if (os != null) facts.DeviceNow = PatchReader.DeviceClock(os["LocalDateTime"]);
                    }
                    // Applications run in All deployments windows (type 1); type 6 is Software Center's business hours.
                    foreach (ManagementObject window in Utility.SearchWMIToList(Utility.GetWMIScope(host, @"ccm\ClientSDK"), "SELECT Type, StartTime, EndTime FROM CCM_ServiceWindow"))
                    {
                        using (window)
                        {
                            DateTime? start = PatchReader.DeviceClock(window["StartTime"]), end = PatchReader.DeviceClock(window["EndTime"]);
                            if (Number(window["Type"]) == 1 && start.HasValue && end.HasValue && end.Value > start.Value)
                                facts.Windows.Add(new ServiceWindow { Start = start.Value, End = end.Value });
                        }
                    }
                });
            }
            return facts;
        }

        /// <summary>
        /// The site's record of one device: its client, and the deployment's status rows for it
        /// (SMS_AppDeploymentAssetDetails, with SMS_AppDeploymentErrorAssetDetails' code for a failure).
        /// </summary>
        internal static SiteAppFacts ReadSite(ConnectionManagerBase connection, int resourceId, int assignmentId, string host)
        {
            SiteAppFacts facts = new SiteAppFacts();
            string id = resourceId.ToString(CultureInfo.InvariantCulture);
            string assignment = assignmentId.ToString(CultureInfo.InvariantCulture);
            Timed(host, "Site record", () =>
            {
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT IsClient, ClientActiveStatus, ClientCheckPass, LastPolicyRequest FROM SMS_CombinedDeviceResources WHERE ResourceID = " + id))
                {
                    foreach (IResultObject device in results)
                    {
                        facts.Found = true;
                        facts.IsClient = SiteFlag(device, "IsClient");
                        facts.ActiveStatus = SiteInt(device, "ClientActiveStatus");
                        facts.CheckPass = SiteInt(device, "ClientCheckPass");
                        facts.LastPolicyRequest = HealthCheck.SiteUtc(device, "LastPolicyRequest")?.ToLocalTime();
                    }
                }
            });
            if (!facts.Found || !facts.IsClient) return facts;
            Timed(host, "Site status", () =>
            {
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT * FROM SMS_AppDeploymentAssetDetails WHERE AssignmentID = " + assignment + " AND MachineID = " + id))
                {
                    foreach (IResultObject row in results)
                    {
                        facts.Rows.Add(new SiteAppRow
                        {
                            Status = SiteInt(row, "AppStatusType") ?? 4,
                            Enforcement = SiteInt(row, "EnforcementState") ?? 0,
                            User = HealthCheck.SiteText(row, "UserName"),
                        });
                    }
                }
                if (!facts.Rows.Any(r => r.Status == 5)) return;
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(
                    "SELECT * FROM SMS_AppDeploymentErrorAssetDetails WHERE AssignmentID = " + assignment + " AND MachineID = " + id))
                {
                    foreach (IResultObject row in results)
                    {
                        uint code = unchecked((uint)(row["ErrorCode"].ObjectValue == null ? 0 : row["ErrorCode"].LongValue));
                        if (code == 0) continue;
                        string user = HealthCheck.SiteText(row, "UserName");
                        foreach (SiteAppRow failed in facts.Rows.Where(r => r.Status == 5 && r.Error == 0 && (user == null || r.User == null || string.Equals(r.User, user, StringComparison.OrdinalIgnoreCase))))
                            failed.Error = code;
                    }
                }
            });
            return facts;
        }

        // --- Judging -------------------------------------------------------------------------------------------------

        /// <summary>The device's answer from what was read: every reason found, and the highest as its verdict.</summary>
        internal static AppAnswer Judge(AppFacts facts)
        {
            AppAnswer answer = new AppAnswer { Source = DeviceSource };
            answer.Notes.AddRange(facts.Notes);
            if (facts.NoClient)
            {
                answer.Reasons.Add(Reason(AppVerdict.NoClient, "No ConfigMgr client answers on the device"));
                return Finish(answer);
            }
            if (facts.ClientService != null)
            {
                answer.Reasons.Add(Reason(AppVerdict.NoClient, PatchReader.ClientServiceText(facts.ClientService, facts.ClientServiceStart).Replace("scan or install", "install")));
                return Finish(answer);
            }
            if (facts.Provisioning)
            {
                answer.Reasons.Add(new AppReason { Verdict = AppVerdict.NoClient, Name = "Provisioning mode", Text = "The client is in provisioning mode (a task sequence left it on), so it runs no deployments: " + ProvisioningFix });
                return Finish(answer);
            }
            if (!facts.Found)
            {
                answer.Reasons.Add(Reason(AppVerdict.NoPolicy, "The app isn't in the client's policy yet (not in CCM_Application): " + PolicyCycles));
                return Finish(answer);
            }

            bool installed = IsInstalled(facts.InstallState);
            answer.InstallState = installed ? "Installed" : string.IsNullOrEmpty(facts.InstallState) ? "Unknown" : SplitWords(facts.InstallState);
            answer.ClientState = StateText(facts.EvaluationState);
            answer.Deadline = facts.Required ? facts.Deadline : null;
            int state = facts.EvaluationState;
            string error = facts.ErrorCode == 0 ? null : ErrorText(facts.ErrorCode);

            if (!installed && !string.IsNullOrEmpty(facts.ApplicabilityState) && !string.Equals(facts.ApplicabilityState, "Applicable", StringComparison.OrdinalIgnoreCase))
                answer.Reasons.Add(Reason(AppVerdict.RequirementsNotMet, string.Format(CultureInfo.CurrentCulture,
                    "The deployment type's requirements say it doesn't apply here (the client says {0}): AppDiscovery.log and AppIntentEval.log on the device name the rule", SplitWords(facts.ApplicabilityState))));

            switch (state)
            {
                case 7:
                case 11:
                case 23:
                    answer.Reasons.Add(Reason(AppVerdict.Dependency, "It's " + StateText(state) + ": a dependency has to install first"));
                    break;
                case 5:
                case 6:
                case 22:
                    answer.Reasons.Add(Reason(AppVerdict.Content, string.Format(CultureInfo.CurrentCulture, "It's {0}{1}: CAS.log and ContentTransferManager.log on the device show the download",
                        StateText(state), facts.PercentComplete > 0 ? string.Format(CultureInfo.CurrentCulture, ", {0}%", facts.PercentComplete) : string.Empty)));
                    break;
                case 24:
                case 25:
                    answer.Reasons.Add(Reason(AppVerdict.Content, "Its content download failed" + (error == null ? string.Empty : ": " + error) + ". Check the content is on a distribution point in the device's boundary group, then " + RetryFailed));
                    break;
                case 28:
                    answer.Reasons.Add(Reason(AppVerdict.Content, "It's waiting for a network connection to download its content"));
                    break;
                case 8:
                    answer.Reasons.Add(new AppReason { Verdict = AppVerdict.Waiting, Name = "Waiting for a maintenance window", Text = "It's waiting for a maintenance window" + NextWindow(facts) });
                    break;
                case 4:
                case 16:
                case 20:
                    answer.Reasons.Add(Reason(AppVerdict.InstallFailed, FailedText(state, facts.ErrorCode)));
                    break;
                case 13:
                case 14:
                case 9:
                    answer.Reasons.Add(new AppReason
                    {
                        Verdict = AppVerdict.InProgress,
                        Name = "Restart pending",
                        Text = (state == 9 ? "It's waiting for a restart another install asked for, before it installs: " : "It installed and is waiting for a restart: ") + Restart,
                    });
                    break;
                case 10:
                case 12:
                case 17:
                case 18:
                case 19:
                case 21:
                case 26:
                case 27:
                    answer.Reasons.Add(Reason(AppVerdict.InProgress, "It's " + StateText(state) + ": ask again in a few minutes"));
                    break;
            }

            if (!installed)
            {
                // A failure the client still remembers, with no state above to explain it.
                if (error != null && !answer.Reasons.Any(r => r.Verdict == AppVerdict.InstallFailed || r.Verdict == AppVerdict.Content))
                    answer.Reasons.Add(Reason(AppVerdict.InstallFailed, FailedText(4, facts.ErrorCode)));
                if (answer.Reasons.Count == 0)
                {
                    DateTime now = facts.DeviceNow ?? facts.Now;
                    if (!facts.Required || !facts.Deadline.HasValue)
                        answer.Reasons.Add(Reason(AppVerdict.AvailableOnly, "It's deployed as Available, and nobody has clicked Install in Software Center: " + InstallApplication + " installs it now"));
                    else if (facts.Deadline.Value > now)
                        answer.Reasons.Add(new AppReason
                        {
                            Verdict = AppVerdict.Waiting,
                            Name = "Not due yet",
                            Text = "Its deadline is " + facts.Deadline.Value.ToString("g", CultureInfo.CurrentCulture) + " (device time): " + InstallApplication + " installs it sooner",
                        });
                    else if (facts.Windows.Count > 0 && !facts.Windows.Any(w => w.Start <= now && now < w.End))
                        answer.Reasons.Add(new AppReason
                        {
                            Verdict = AppVerdict.Waiting,
                            Name = "Waiting for a maintenance window",
                            Text = "Its deadline passed " + facts.Deadline.Value.ToString("g", CultureInfo.CurrentCulture) + " (device time), and it's outside a maintenance window" + NextWindow(facts),
                        });
                    else
                        answer.Reasons.Add(Reason(AppVerdict.NotStarted, "Its deadline passed " + facts.Deadline.Value.ToString("g", CultureInfo.CurrentCulture) + " (device time), and the client hasn't started it: " + EvaluationCycle));
                }
            }
            if (answer.Reasons.Count == 0) answer.Reasons.Add(Reason(AppVerdict.Installed, "Installed: nothing to fix"));
            return Finish(answer);
        }

        /// <summary>
        /// The site's answer: its client record first, then the deployment's status for the device (the worst row when
        /// it has one per deployment type or user), worded as the device's answer would be.
        /// </summary>
        internal static AppAnswer JudgeSite(SiteAppFacts facts)
        {
            AppAnswer site = new AppAnswer { Source = SiteSource, AsOf = facts.LastPolicyRequest };
            if (!facts.Found || !facts.IsClient)
                site.Reasons.Add(Reason(AppVerdict.NoClient, "the site has no client for it"));
            else if (facts.CheckPass == 2)
                site.Reasons.Add(new AppReason { Verdict = AppVerdict.NoClient, Name = "Client check failed", Text = "its client's last health check failed" });
            else if (facts.ActiveStatus == 0)
                site.Reasons.Add(new AppReason { Verdict = AppVerdict.NoClient, Name = "Client inactive", Text = "the site counts its client as inactive" });
            else if (facts.Rows.Count == 0)
                site.Reasons.Add(new AppReason { Verdict = AppVerdict.NoPolicy, Name = "No status yet", Text = "the site has no status from it for this deployment yet: " + PolicyCycles });
            else
            {
                foreach (SiteAppRow row in facts.Rows) site.Reasons.Add(SiteReason(row));
                SiteAppRow worst = facts.Rows.OrderBy(r => StatusRank(r.Status)).First();
                site.InstallState = DeploymentStatus.StateName((DeployState)StatusToState(worst.Status), false);
                site.ClientState = EnforcementText(worst.Enforcement);
            }
            return Finish(site);
        }

        /// <summary>The site's answer for an offline device: Can't reach, with the site's best reason in Why.</summary>
        internal static AppAnswer Offline(AppAnswer site)
        {
            string asOf = site.AsOf.HasValue ? " (as of " + site.AsOf.Value.ToString("g", CultureInfo.CurrentCulture) + ")" : string.Empty;
            site.Why = "The site's last word" + asOf + ": " + site.VerdictName + ", " + site.Why;
            site.Reasons.Insert(0, Reason(AppVerdict.CantReach, site.Why));
            site.Verdict = AppVerdict.CantReach;
            site.VerdictName = Name(AppVerdict.CantReach);
            return site;
        }

        private static AppReason SiteReason(SiteAppRow row)
        {
            string who = row.User == null ? string.Empty : " (" + row.User + ")";
            string enforcement = EnforcementText(row.Enforcement);
            switch (row.Status)
            {
                case 1:
                    return Reason(AppVerdict.Installed, "Installed" + who);
                case 3:
                    return Reason(AppVerdict.RequirementsNotMet, "Requirements not met" + who + ": " + enforcement);
                case 5:
                    if (row.Enforcement == 5003 || row.Enforcement == 5005 || row.Enforcement == 5009)
                        return Reason(AppVerdict.Content, enforcement + who + (row.Error == 0 ? string.Empty : ": " + ErrorText(row.Error)));
                    if (row.Enforcement == 5004)
                        return Reason(AppVerdict.Dependency, enforcement + who + (row.Error == 0 ? string.Empty : ": " + ErrorText(row.Error)));
                    return Reason(AppVerdict.InstallFailed, enforcement + who + ": " + (row.Error == 0 ? "no error code" : ErrorText(row.Error)) + ". " + RetryFailed + " tries again");
                case 2:
                    switch (row.Enforcement)
                    {
                        case 2001:
                        case 2009:
                        case 2018:
                            return Reason(AppVerdict.Content, enforcement + who);
                        case 2004:
                            return new AppReason { Verdict = AppVerdict.Waiting, Name = "Waiting for a maintenance window", Text = enforcement + who };
                        case 2005:
                            return new AppReason { Verdict = AppVerdict.Waiting, Name = "Not due yet", Text = enforcement + who };
                        case 2006:
                        case 2007:
                            return Reason(AppVerdict.Dependency, enforcement + who);
                        case 2003:
                        case 2008:
                            return new AppReason { Verdict = AppVerdict.InProgress, Name = "Restart pending", Text = enforcement + who + ": " + Restart };
                        default:
                            return Reason(AppVerdict.InProgress, enforcement + who);
                    }
                default:
                    return new AppReason { Verdict = AppVerdict.NoPolicy, Name = "No status yet", Text = "the site has no status from it yet" + who };
            }
        }

        /// <summary>Worst first: Error, In progress, Requirements not met, Unknown, Success.</summary>
        private static int StatusRank(int status)
        {
            switch (status)
            {
                case 5: return 0;
                case 2: return 1;
                case 3: return 2;
                case 1: return 4;
                default: return 3;
            }
        }

        /// <summary>The site's AppStatusType as Deployment Status's state.</summary>
        internal static int StatusToState(int status)
        {
            switch (status)
            {
                case 1: return (int)DeployState.Success;
                case 2: return (int)DeployState.InProgress;
                case 3: return (int)DeployState.RequirementsNotMet;
                case 5: return (int)DeployState.Error;
                default: return (int)DeployState.Unknown;
            }
        }

        private static string FailedText(int state, uint code)
        {
            string lead = state == 16 ? "The client couldn't evaluate it" : state == 20 ? "Its install failed and the client will retry" : "Its last install failed";
            if (code == NotDetected)
                return lead + ": " + ErrorCodes.Format(code) + ", the installer finished but the detection method didn't find the app: check the deployment type's detection rule";
            return lead + ": " + (code == 0 ? "no error code" : ErrorText(code)) + ". AppEnforce.log on the device has the installer's exit; " + RetryFailed + " tries again";
        }

        private static string ErrorText(uint code)
        {
            return code == NotDetected
                ? ErrorCodes.Format(code) + ": installed, but the detection method didn't find it: check the detection rule"
                : ErrorCodes.FormatAndDescribe(code);
        }

        private static string NextWindow(AppFacts facts)
        {
            DateTime now = facts.DeviceNow ?? facts.Now;
            List<DateTime> starts = facts.Windows.Where(w => w.Start > now).Select(w => w.Start).ToList();
            if (starts.Count > 0) return "; next window " + starts.Min().ToString("g", CultureInfo.CurrentCulture) + " (device time)";
            return facts.Windows.Count == 0 ? string.Empty : "; no window ahead";
        }

        /// <summary>
        /// Puts the reasons highest first and makes the highest the verdict. Why is its text and the other verdicts
        /// found, as Why Isn't It Patched? does it.
        /// </summary>
        private static AppAnswer Finish(AppAnswer answer)
        {
            List<AppReason> sorted = answer.Reasons.Select((r, i) => new { r, i }).OrderBy(x => (int)x.r.Verdict).ThenBy(x => x.i).Select(x => x.r).ToList();
            answer.Reasons.Clear();
            answer.Reasons.AddRange(sorted);
            AppReason top = sorted[0];
            answer.Verdict = top.Verdict;
            answer.VerdictName = top.Name;
            int same = sorted.Count(r => r.Verdict == top.Verdict) - 1;
            string why = top.Text + (same > 0 ? string.Format(CultureInfo.CurrentCulture, " (+{0} more)", same) : string.Empty);
            List<string> others = sorted.Where(r => r.Verdict != top.Verdict).Select(r => r.Name).Distinct().ToList();
            answer.Why = others.Count == 0 ? why : why + "; also: " + string.Join(", ", others);
            return answer;
        }

        /// <summary>One device's answer as columns that sort and export like Quick Status's.</summary>
        internal static DeviceColumns Columns(AppAnswer answer)
        {
            bool fromSite = answer.Source != DeviceSource;
            DeviceColumns columns = new DeviceColumns { Status = answer.Offline ?? "Online" };
            columns.Add("Verdict", answer.VerdictName, (int)answer.Verdict);
            columns.Add("Why", answer.Why);
            columns.Add("Install state", answer.InstallState);
            columns.Add(fromSite ? "Client state (site)" : "Client state", answer.ClientState);
            columns.Add("Deadline (device time)", answer.Deadline?.ToString("g", CultureInfo.CurrentCulture), answer.Deadline.HasValue ? (IComparable)answer.Deadline.Value : null);
            string source = fromSite && answer.AsOf.HasValue ? answer.Source + " as of " + answer.AsOf.Value.ToString("g", CultureInfo.CurrentCulture) : answer.Source;
            columns.Add("Source", answer.Notes.Count == 0 ? source : source + "; " + string.Join("; ", answer.Notes));
            columns.Summary = columns.Status + "; " + string.Join("; ", columns.Cells.Where(c => c.Text.Length > 0).Select(c => c.Column + ": " + c.Text));
            return columns;
        }

        internal static string Name(AppVerdict verdict)
        {
            switch (verdict)
            {
                case AppVerdict.CantReach: return "Can't reach";
                case AppVerdict.NoClient: return "No client";
                case AppVerdict.NoPolicy: return "No policy yet";
                case AppVerdict.RequirementsNotMet: return "Requirements not met";
                case AppVerdict.Dependency: return "Waiting on a dependency";
                case AppVerdict.Content: return "Content";
                case AppVerdict.Waiting: return "Waiting";
                case AppVerdict.InstallFailed: return "Install failed";
                case AppVerdict.InProgress: return "In progress";
                case AppVerdict.NotStarted: return "Overdue, not started";
                case AppVerdict.AvailableOnly: return "Available only";
                default: return "Installed";
            }
        }

        private static AppReason Reason(AppVerdict verdict, string text) => new AppReason { Verdict = verdict, Name = Name(verdict), Text = text };

        private static bool IsInstalled(string installState) => string.Equals(installState, "Installed", StringComparison.OrdinalIgnoreCase);

        /// <summary>"NotInstalled" as "Not installed".</summary>
        private static string SplitWords(string text)
        {
            if (string.IsNullOrEmpty(text)) return text;
            System.Text.StringBuilder words = new System.Text.StringBuilder(text.Length + 4);
            for (int i = 0; i < text.Length; i++)
            {
                if (i > 0 && char.IsUpper(text[i]) && char.IsLower(text[i - 1])) words.Append(' ').Append(char.ToLowerInvariant(text[i]));
                else words.Append(text[i]);
            }
            return words.ToString();
        }

        // CCM_Application.EvaluationState, numbered as in Microsoft's client SDK reference (the same list Install
        // Application uses). A state without words shows as "state n" rather than a guess.
        private static readonly string[] EvaluationStates =
        {
            "no state", "in its desired state", "not required", "available to install", "last install failed", "waiting for content", "waiting for content",
            "waiting for dependencies to download", "waiting for a maintenance window", "waiting for a pending restart",
            "waiting for other installs to finish", "installing dependencies", "installing", "restart pending", "restart pending",
            "update available", "failed to evaluate", "waiting for a user session", "waiting for users to sign out",
            "waiting for a user to sign in", "waiting to retry", "waiting for presentation mode to end", "downloading content",
            "downloading dependencies", "download failed", "download failed", "downloaded", "checking the result",
            "waiting for a network connection",
        };

        internal static string StateText(int state)
        {
            if (state < 0) return null;
            return state < EvaluationStates.Length ? EvaluationStates[state] : "state " + state.ToString(CultureInfo.InvariantCulture);
        }

        /// <summary>
        /// The site's enforcement state for an application (SMS_AppDeploymentAssetDetails.EnforcementState), as the
        /// console's deployment status names it. A code not listed shows as "State n".
        /// </summary>
        internal static string EnforcementText(int state)
        {
            switch (state)
            {
                case 0: return null;
                case 1000: return "Success";
                case 1001: return "Already compliant";
                case 1002: return "Simulate success";
                case 2000: return "In progress";
                case 2001: return "Waiting for content";
                case 2002: return "Installing";
                case 2003: return "Restart to continue";
                case 2004: return "Waiting for maintenance window";
                case 2005: return "Waiting for schedule";
                case 2006: return "Downloading dependent content";
                case 2007: return "Installing dependent content";
                case 2008: return "Restart to complete";
                case 2009: return "Content downloaded";
                case 2010: return "Waiting for update";
                case 2011: return "Waiting for user session reconnect";
                case 2012: return "Waiting for user logoff";
                case 2013: return "Waiting for user logon";
                case 2014: return "Waiting to install";
                case 2015: return "Waiting retry";
                case 2016: return "Waiting for presentation mode";
                case 2017: return "Waiting for orchestration";
                case 2018: return "Waiting for network";
                case 3000: return "Requirements not met";
                case 3001: return "Host platform not applicable";
                case 4000: return "Unknown";
                case 5000: return "Deployment failed";
                case 5001: return "Evaluation failed";
                case 5002: return "Deployment failed";
                case 5003: return "Failed to locate content";
                case 5004: return "Dependency installation failed";
                case 5005: return "Failed to download dependent content";
                case 5006: return "Conflicts with another application deployment";
                case 5007: return "Waiting retry";
                case 5008: return "Failed to uninstall superseded deployment type";
                case 5009: return "Failed to download superseded deployment type";
                default: return "State " + state.ToString(CultureInfo.InvariantCulture);
            }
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

        private static bool SiteFlag(IResultObject row, string property) => row[property].ObjectValue != null && row[property].BooleanValue;

        private static int? SiteInt(IResultObject row, string property) => row[property].ObjectValue == null ? (int?)null : row[property].IntegerValue;

        private static void Timed(string host, string step, Action read)
        {
            Stopwatch watch = Stopwatch.StartNew();
            try
            {
                read();
            }
            finally
            {
                if (watch.Elapsed >= SlowStep)
                    log.InfoFormat("{0} on {1}: {2} took {3:0.0} seconds", Title, host, step, watch.Elapsed.TotalSeconds);
                else if (log.IsDebugEnabled)
                    log.DebugFormat("{0} on {1}: {2} took {3} ms", Title, host, step, watch.ElapsedMilliseconds);
            }
        }
    }
}
