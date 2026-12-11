using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.ManagementProvider;
using Microsoft.ConfigurationManagement.AdminConsole.Schema;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Management;
using System.Threading;
using System.Windows.Forms;
using System.Xml.Linq;

namespace Layer8.Device
{
    /// <summary>
    /// Install Application on many devices: Software Center at scale. On a collection, or with more than one device
    /// selected, Layer8 > Fix > Install Application... lists the site's application and task sequence deployments,
    /// and runs the one picked on every device now, one row per device in the progress window.
    /// An app installs with the same call as the one-device window (CCM_Application.Install); a task sequence deployed
    /// Available runs with CCM_ProgramsManager.ExecuteProgram. Layer8 doesn't change any deployment: re-run rules,
    /// maintenance windows and content are the deployment's own.
    /// </summary>
    internal static class AppInstallMany
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(AppInstallMany));

        private const string Caption = "Install Application";

        // SMS_DeploymentSummary.FeatureType values this offers.
        internal const int ApplicationDeployment = 1;
        internal const int TaskSequenceDeployment = 7;

        // SMS_DeploymentSummary.DeploymentIntent: 1 Required, 2 Available.
        internal const int RequiredIntent = 1;
        internal const int AvailableIntent = 2;

        // Device IDs per SMS_FullCollectionMembership query, keeping each WQL statement a sensible length.
        private const int IdsPerQuery = 300;

        // Up to this many devices, which collections reach them comes from their own memberships (a few queries);
        // above it, one query per deployment's collection, so a 5,000-device collection doesn't read every membership
        // of every device.
        private const int ReachByDeviceLimit = 900;

        // How long a task sequence's row watches for the client to pick it up, and how often it looks.
        private const int WatchSeconds = 30;
        private const int WatchEverySeconds = 2;

        /// <summary>One application or task sequence deployment, as the picker lists it.</summary>
        internal sealed class Deployment
        {
            public string Name, CollectionId, CollectionName, DeploymentId;
            public int FeatureType, Intent;
            /// <summary>Applications: the client's CCM_Application.Id (the deployment's ModelName).</summary>
            public string AppId;
            /// <summary>Task sequences: the task sequence's package ID.</summary>
            public string PackageId;
            /// <summary>How many of the chosen devices the deployment's collection has, or -1 before it's counted.</summary>
            public int Reaches = -1;

            public bool IsTaskSequence => FeatureType == TaskSequenceDeployment;
            public string TypeText => IsTaskSequence ? "Task sequence" : "Application";
            public string PurposeText => Intent == RequiredIntent ? "Required" : Intent == AvailableIntent ? "Available" : "Other (" + Intent + ")";
        }

        /// <summary>
        /// From ApplicationInstall.Show, on a collection or more than one device: the devices, the picker, the
        /// questions, then the progress window.
        /// </summary>
        internal static void ShowCore(ActionDescription action, IResultObject selected)
        {
            ConnectionManagerBase connection = selected.ConnectionManager;
            string target;
            List<IResultObject> devices = new List<IResultObject>();
            if (selected.ObjectClass == "SMS_Collection")
            {
                string collectionId = selected["CollectionID"].StringValue;
                // Not disposed: the progress window reads these records after this returns.
                IResultObject members = connection.QueryProcessor.ExecuteQuery(
                    "SELECT * FROM SMS_FullCollectionMembership WHERE CollectionID = '" + Utility.WqlText(collectionId) + "'");
                foreach (IResultObject member in members) devices.Add(member);
                target = string.Format("the {0} device{1} in {2}", devices.Count, devices.Count == 1 ? "" : "s", selected["Name"].StringValue);
            }
            else
            {
                foreach (IResultObject device in selected) devices.Add(device);
                target = devices.Count == 1 ? devices[0]["Name"].StringValue : devices.Count + " devices";
            }
            if (devices.Count == 0)
            {
                MessageBox.Show("There are no devices to install on.", Caption, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            Deployment picked;
            using (PickerDialog picker = new PickerDialog(connection, devices, target))
            {
                if (picker.ShowDialog() != DialogResult.OK || picker.Picked == null) return;
                picked = picker.Picked;
            }

            string wipeStep = null;
            if (picked.IsTaskSequence)
            {
                if (picked.Intent == RequiredIntent)
                {
                    MessageBox.Show(RequiredTaskSequenceText(picked), Caption, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                wipeStep = WipeStep(ReadSequence(connection, picked.PackageId));
            }

            if (!Confirm(picked, devices.Count, target, wipeStep)) return;

            HashSet<string> siteSystems = null;
            if (wipeStep != null)
            {
                siteSystems = ADCleanup.ReadSiteSystems(connection);
                log.InfoFormat("Site systems left out of '{0}': {1}", picked.Name, string.Join(", ", siteSystems));
            }

            log.InfoFormat("Install Application on many devices: {0} '{1}' ({2}, {3}, deployed to {4}) on {5}{6}", picked.TypeText, picked.Name,
                picked.IsTaskSequence ? picked.PackageId : picked.AppId, picked.PurposeText, picked.CollectionName, target, wipeStep != null ? "; it has a " + wipeStep + " step" : "");

            Func<IResultObject, object> run;
            string actionName;
            if (picked.IsTaskSequence)
            {
                string packageId = picked.PackageId;
                actionName = "RunTaskSequence";
                run = device =>
                {
                    string host = device["Name"].StringValue;
                    if (siteSystems != null && GuardReason(host, siteSystems) is string reason) return reason;
                    return RunTaskSequenceOnDevice(host, packageId);
                };
            }
            else
            {
                string appId = picked.AppId;
                actionName = "InstallApplicationMany";
                run = device => ApplicationInstall.InstallOnDevice(device["Name"].StringValue, appId);
            }

            string title = (picked.IsTaskSequence ? "Run Task Sequence: " : "Install Application: ") + picked.Name;
            using (DeviceProgressDialog dialog = new DeviceProgressDialog(action, devices, actionName, run, title))
            {
                dialog.Total = devices.Count;
                dialog.ShowDialog();
            }
        }

        internal static string RequiredTaskSequenceText(Deployment deployment)
        {
            return string.Format("{0} is deployed to {1} as Required, so the client already runs it on its own schedule.\n\nLayer8 only runs Available task sequences. For devices where it failed, use Monitoring > Deployments > Layer8 > Retry Failed Devices.",
                deployment.Name, deployment.CollectionName);
        }

        // --- Asking first ------------------------------------------------------------------------------------------

        /// <summary>
        /// The questions before anything runs. Every run asks what, on how many devices, and that it starts now. More
        /// than one device: the count typed. A task sequence that can wipe a device: its name typed, under a warning in
        /// red, instead of the plain question. Settings' "ask before more than" number is always met: every run asks.
        /// </summary>
        private static bool Confirm(Deployment picked, int count, string target, string wipeStep)
        {
            if (wipeStep != null)
            {
                if (!AskForName(picked, target, wipeStep)) return false;
            }
            else if (MessageBox.Show(Question(picked, target), Caption, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
            {
                return false;
            }

            if (CountTyped(count))
            {
                string typed = InputPrompt.Ask(Caption, string.Format("To {0} {1} on {2} devices, type {2}.", picked.IsTaskSequence ? "run" : "install", picked.Name, count), null);
                if (!CountMatches(typed, count))
                {
                    if (typed != null) MessageBox.Show(string.Format("That wasn't {0}: nothing was started.", count), Caption, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    log.InfoFormat("'{0}': the count wasn't typed, not run", picked.Name);
                    return false;
                }
            }
            return true;
        }

        /// <summary>The plain question.</summary>
        internal static string Question(Deployment picked, string target)
        {
            if (picked.IsTaskSequence)
                return string.Format("Run the task sequence {0} on {1} now?\n\nEach device where it's deployed as Available starts it at once, as if Install were clicked in Software Center. The deployment's own rules decide whether it runs again where it already ran. Devices it isn't deployed to are skipped.", picked.Name, target);
            return string.Format("Install {0} on {1} now?\n\nEach device where it's deployed installs it at once, like Install in Software Center, without restarting. Devices where it's already installed, or not deployed, are skipped.", picked.Name, target);
        }

        /// <summary>More than one device: type the count, as AD Cleanup's fixes ask.</summary>
        internal static bool CountTyped(int count) => count > 1;

        internal static bool CountMatches(string typed, int count) => typed != null && typed.Trim() == count.ToString(System.Globalization.CultureInfo.InvariantCulture);

        /// <summary>A wiping task sequence runs only when its name is typed exactly as the site has it (case aside).</summary>
        internal static bool NameMatches(string typed, string name)
        {
            return typed != null && !string.IsNullOrWhiteSpace(name) && string.Equals(typed.Trim(), name.Trim(), StringComparison.OrdinalIgnoreCase);
        }

        internal static string WipeWarning(string wipeStep)
        {
            return "This task sequence has a " + wipeStep + " step: it can reinstall Windows and erase the disk of every device it runs on.";
        }

        /// <summary>The wiping task sequence's question: what it does in red, and its name typed to go ahead.</summary>
        private static bool AskForName(Deployment picked, string target, string wipeStep)
        {
            using (Form form = new Form())
            {
                form.SuspendLayout();
                form.AutoScaleDimensions = new SizeF(6F, 13F);
                form.AutoScaleMode = AutoScaleMode.Font;
                form.Text = Caption;
                form.ClientSize = new Size(460, 196);
                form.FormBorderStyle = FormBorderStyle.FixedDialog;
                form.StartPosition = FormStartPosition.CenterParent;
                form.MinimizeBox = false;
                form.MaximizeBox = false;
                form.ShowInTaskbar = false;

                Label warning = new Label
                {
                    Text = WipeWarning(wipeStep),
                    ForeColor = Color.Red,
                    Font = new Font(form.Font, FontStyle.Bold),
                    Location = new Point(12, 10),
                    Size = new Size(436, 34),
                };
                Label question = new Label
                {
                    Text = string.Format("Run {0} on {1} now? The site server, other site systems and this computer are left out.\n\nTo go ahead, type the task sequence's name:", picked.Name, target),
                    Location = new Point(12, 50),
                    Size = new Size(436, 70),
                };
                TextBox answer = new TextBox { Location = new Point(12, 126), Size = new Size(436, 20) };
                Button ok = new Button { Text = "Run", DialogResult = DialogResult.OK, Location = new Point(292, 162), Size = new Size(75, 23), Enabled = false };
                Button cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, Location = new Point(373, 162), Size = new Size(75, 23) };
                answer.TextChanged += (s, e) => ok.Enabled = NameMatches(answer.Text, picked.Name);

                form.Controls.AddRange(new Control[] { warning, question, answer, ok, cancel });
                form.AcceptButton = ok;
                form.CancelButton = cancel;
                form.ResumeLayout(false);

                bool go = form.ShowDialog() == DialogResult.OK && NameMatches(answer.Text, picked.Name);
                if (!go) log.InfoFormat("'{0}' (a {1} step): the name wasn't typed, not run", picked.Name, wipeStep);
                return go;
            }
        }

        /// <summary>Why a wiping task sequence leaves this device out, or null when it may run there.</summary>
        internal static string GuardReason(string host, ICollection<string> siteSystems)
        {
            if (Utility.IsThisComputer(host)) return "Skipped: this is the computer the console runs on";
            string shortName = ShortName(host);
            if (siteSystems != null && siteSystems.Contains(shortName)) return "Skipped: a site system (" + shortName + ")";
            return null;
        }

        private static string ShortName(string host)
        {
            string name = (host ?? string.Empty).Trim().TrimStart('\\');
            int dot = name.IndexOf('.');
            return dot > 0 ? name.Substring(0, dot) : name;
        }

        // --- The site's deployments -------------------------------------------------------------------------------

        /// <summary>Every application and task sequence deployment on the site, Available and Required.</summary>
        internal static List<Deployment> ReadDeployments(ConnectionManagerBase connection)
        {
            List<Deployment> deployments = new List<Deployment>();
            string wql = string.Format("SELECT * FROM SMS_DeploymentSummary WHERE FeatureType = {0} OR FeatureType = {1}", ApplicationDeployment, TaskSequenceDeployment);
            using (IResultObject rows = connection.QueryProcessor.ExecuteQuery(wql))
            {
                foreach (IResultObject row in rows)
                {
                    deployments.Add(new Deployment
                    {
                        Name = row["SoftwareName"].StringValue,
                        FeatureType = row["FeatureType"].IntegerValue,
                        Intent = row["DeploymentIntent"].IntegerValue,
                        CollectionId = row["CollectionID"].StringValue,
                        CollectionName = row["CollectionName"].StringValue,
                        DeploymentId = row["DeploymentID"].StringValue,
                        AppId = row["ModelName"].StringValue,
                        PackageId = row["PackageID"].StringValue,
                    });
                }
            }

            // A task sequence deployment's summary normally has its package ID; if one doesn't, its advertisement does.
            foreach (Deployment deployment in deployments.Where(d => d.IsTaskSequence && string.IsNullOrEmpty(d.PackageId) && !string.IsNullOrEmpty(d.DeploymentId)))
            {
                using (IResultObject advert = Utility.GetFirstWMIInstance(connection, "SELECT PackageID FROM SMS_Advertisement WHERE AdvertisementID = '" + Utility.WqlText(deployment.DeploymentId) + "'"))
                {
                    deployment.PackageId = advert?["PackageID"].StringValue;
                }
            }
            log.InfoFormat("Install Application on many devices: {0} application and {1} task sequence deployment(s) on the site",
                deployments.Count(d => !d.IsTaskSequence), deployments.Count(d => d.IsTaskSequence));
            return deployments.OrderBy(d => d.Name, StringComparer.OrdinalIgnoreCase).ThenBy(d => d.CollectionName, StringComparer.OrdinalIgnoreCase).ToList();
        }

        /// <summary>
        /// How many of the devices each collection has: by the devices' own memberships when there are few, by each
        /// collection's members when there are many. Collections that have none of them come back as 0.
        /// </summary>
        internal static Dictionary<string, int> CountReach(ConnectionManagerBase connection, ICollection<int> deviceIds, IEnumerable<string> collectionIds)
        {
            Dictionary<string, int> reach = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            List<string> wanted = collectionIds.Where(id => !string.IsNullOrEmpty(id)).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            foreach (string id in wanted) reach[id] = 0;
            if (deviceIds.Count == 0 || wanted.Count == 0) return reach;

            if (deviceIds.Count <= ReachByDeviceLimit)
            {
                List<int> ids = deviceIds.Distinct().ToList();
                for (int start = 0; start < ids.Count; start += IdsPerQuery)
                {
                    string idList = string.Join(",", ids.Skip(start).Take(IdsPerQuery));
                    using (IResultObject rows = connection.QueryProcessor.ExecuteQuery("SELECT CollectionID, ResourceID FROM SMS_FullCollectionMembership WHERE ResourceID IN (" + idList + ")"))
                    {
                        foreach (IResultObject row in rows)
                        {
                            string collection = row["CollectionID"].StringValue;
                            if (collection != null && reach.ContainsKey(collection)) reach[collection]++;
                        }
                    }
                }
                return reach;
            }

            HashSet<int> devices = new HashSet<int>(deviceIds);
            foreach (string collection in wanted)
            {
                int count = 0;
                using (IResultObject rows = connection.QueryProcessor.ExecuteQuery("SELECT ResourceID FROM SMS_FullCollectionMembership WHERE CollectionID = '" + Utility.WqlText(collection) + "'"))
                {
                    foreach (IResultObject row in rows)
                    {
                        if (devices.Contains(row["ResourceID"].IntegerValue)) count++;
                    }
                }
                reach[collection] = count;
            }
            return reach;
        }

        // --- Task sequences --------------------------------------------------------------------------------------

        // Step types that can erase a disk or lay a new Windows down over the old one.
        private static readonly Dictionary<string, string> WipeSteps = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            { "SMS_TaskSequence_ApplyOperatingSystemAction", "Apply Operating System" },
            { "SMS_TaskSequence_PartitionDiskAction", "Format and Partition Disk" },
            { "SMS_TaskSequence_ApplyWindowsSettingsAction", "Apply Windows Settings" },
            { "SMS_TaskSequence_ApplyDataImageAction", "Apply Data Image" },
            { "SMS_TaskSequence_UpgradeOperatingSystemAction", "Upgrade Operating System" },
        };

        /// <summary>What WipeStep says when it can't read the steps: treated as wiping, so the name is asked for.</summary>
        internal const string UnreadableSteps = "step Layer8 couldn't read (so it's treated as a possible wipe)";

        /// <summary>
        /// The task sequence's steps as the site keeps them (SMS_TaskSequencePackage.Sequence, a lazy property, so
        /// the instance is read in full). Null when it can't be read.
        /// </summary>
        internal static string ReadSequence(ConnectionManagerBase connection, string packageId)
        {
            if (string.IsNullOrEmpty(packageId)) return null;
            try
            {
                using (IResultObject package = Utility.GetFirstWMIInstance(connection, "SELECT * FROM SMS_TaskSequencePackage WHERE PackageID = '" + Utility.WqlText(packageId) + "'"))
                {
                    if (package == null) return null;
                    package.Get();
                    return package["Sequence"].StringValue;
                }
            }
            catch (SmsException ex)
            {
                log.Warn("Couldn't read the steps of task sequence " + packageId, ex);
                return null;
            }
        }

        /// <summary>
        /// The name of the first step that can wipe a device, or null when there's none. Disabled steps count too
        /// (a step is one click from enabled). Steps that can't be read count as wiping.
        /// </summary>
        internal static string WipeStep(string sequenceXml)
        {
            if (string.IsNullOrWhiteSpace(sequenceXml)) return UnreadableSteps;
            XElement sequence;
            try
            {
                using (System.IO.MemoryStream stream = new System.IO.MemoryStream(System.Text.Encoding.UTF8.GetBytes(sequenceXml)))
                {
                    sequence = Utility.LoadXml(stream);
                }
            }
            catch (Exception ex) when (ex is System.Xml.XmlException || ex is InvalidOperationException)
            {
                log.Warn("Couldn't read a task sequence's steps", ex);
                return UnreadableSteps;
            }
            foreach (XElement step in sequence.DescendantsAndSelf().Where(e => e.Name.LocalName == "step"))
            {
                string type = (string)step.Attribute("type");
                if (type != null && WipeSteps.TryGetValue(type, out string name)) return name;
            }
            return null;
        }

        /// <summary>The device's own record of an Available program or task sequence (root\ccm\ClientSDK CCM_Program), or null.</summary>
        internal static ManagementObject FindProgram(string host, string packageId)
        {
            ManagementScope clientSdk = Utility.GetWMIScope(host, @"ccm\ClientSDK");
            return Utility.GetFirstWMIInstance(clientSdk, "SELECT * FROM CCM_Program WHERE PackageID = '" + Utility.WqlText(packageId) + "'");
        }

        /// <summary>A task sequence as the device knows it: the program ID to run, and where that came from.</summary>
        internal sealed class DeviceTaskSequence
        {
            public string ProgramId = "*";
            /// <summary>CCM_Program.EvaluationState, or -1 when it came from the machine policy.</summary>
            public long State = -1;
            /// <summary>CCM_Program.LastRunTime before the run, to tell a new run from an old one.</summary>
            public string LastRun;
            /// <summary>True when CCM_Program didn't answer or didn't list it, and the machine policy said it's deployed.</summary>
            public bool FromPolicy;
        }

        /// <summary>
        /// The task sequence on the device, or null when it isn't deployed there. CCM_Program answers only while
        /// someone is signed in: with nobody signed in, the client SDK's provider fails every query of it with "Generic
        /// failure" (CcmSDKProvider.log: it can't find the default signed-in user; DEV02, December 10), while CCM_Application
        /// still answers. The machine policy (root\ccm\Policy\Machine\ActualConfig CCM_TaskSequence) says whether it's
        /// deployed either way.
        /// </summary>
        internal static DeviceTaskSequence FindTaskSequence(string host, string packageId)
        {
            try
            {
                using (ManagementObject program = FindProgram(host, packageId))
                {
                    // Empty isn't "not deployed": signed out, DEV02's CCM_Program listed nothing ("Found 0 available
                    // scripts") while its policy had the task sequence (December 11). The policy below decides.
                    if (program != null) return new DeviceTaskSequence
                    {
                        ProgramId = program["ProgramID"] as string ?? "*",
                        State = program["EvaluationState"] == null ? -1 : Convert.ToInt64(program["EvaluationState"]),
                        LastRun = program["LastRunTime"] as string,
                    };
                }
            }
            catch (ManagementException ex) when (ex.ErrorCode == ManagementStatus.Failed)
            {
                log.Debug("CCM_Program on " + host + " didn't answer (" + ex.Message + "); reading the machine policy instead");
            }
            ManagementScope policy = Utility.GetWMIScope(host, @"ccm\Policy\Machine\ActualConfig");
            using (ManagementObject assignment = Utility.GetFirstWMIInstance(policy, "SELECT * FROM CCM_TaskSequence WHERE PKG_PackageID = '" + Utility.WqlText(packageId) + "'"))
            {
                if (assignment == null) return null;
                return new DeviceTaskSequence { ProgramId = assignment["PRG_ProgramID"] as string ?? "*", FromPolicy = true };
            }
        }

        private static bool TaskSequenceRunning(string host)
        {
            using (ManagementObject process = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, "cimv2"), "SELECT ProcessId FROM Win32_Process WHERE Name = 'TsManager.exe'"))
            {
                return process != null;
            }
        }

        internal const string NobodySignedIn = "Not started: nobody is signed in, and the client only starts an Available task sequence for a signed-in user. Run it when someone is signed in, or deploy it Required";

        private static bool AnyoneSignedIn(string host)
        {
            try
            {
                return ClientActions.SignedInUsers(Utility.GetWMIScope(host, "cimv2")).Count > 0;
            }
            catch (ManagementException ex)
            {
                log.Debug("Couldn't read who is signed in on " + host + ": " + ex.Message);
                return true;   // can't tell: let the error say what it says
            }
        }

        /// <summary>
        /// How the client SDK turns a call down when nobody is signed in: "Generic failure", or 0x80070002 (file not
        /// found), which .NET hands over as a FileNotFoundException.
        /// </summary>
        internal static bool IsNoUserRefusal(Exception ex)
        {
            if (ex is ManagementException wmi) return wmi.ErrorCode == ManagementStatus.Failed;
            if (ex is System.IO.FileNotFoundException) return true;
            return ex is System.Runtime.InteropServices.COMException com && unchecked((uint)com.ErrorCode) == 0x80070002;
        }

        /// <summary>
        /// One device's row for a task sequence: finds it on the device, starts it with
        /// CCM_ProgramsManager.ExecuteProgram (as Install in Software Center does), then watches for up to 30 seconds
        /// for the client to pick it up: TsManager.exe starting, or the program's state changing.
        /// </summary>
        internal static string RunTaskSequenceOnDevice(string host, string packageId)
        {
            DeviceTaskSequence found = FindTaskSequence(host, packageId);
            if (found == null) return "Not deployed to this device (or policy not received yet: run Machine Policy)";
            if (TaskSequenceRunning(host)) return "Not started: a task sequence is already running on this device";
            // CCM_Program didn't answer: nobody signed in, most likely. ExecuteProgram refuses then too (DEV02, December 11:
            // 0x80070002 from CcmSDKProvider, "Failed to check whether the caller is the default logged on user").
            if (found.FromPolicy && !AnyoneSignedIn(host)) return NobodySignedIn;

            ManagementScope clientSdk = Utility.GetWMIScope(host, @"ccm\ClientSDK");
            try
            {
                using (ManagementClass manager = new ManagementClass(clientSdk, new ManagementPath("CCM_ProgramsManager"), null))
                using (ManagementBaseObject inParams = manager.GetMethodParameters("ExecuteProgram"))
                {
                    inParams["ProgramID"] = found.ProgramId;
                    inParams["PackageID"] = packageId;
                    using (ManagementBaseObject outParams = manager.InvokeMethod("ExecuteProgram", inParams, null))
                    {
                        long code = Convert.ToInt64(outParams?["ReturnValue"] ?? 0);
                        if (code != 0) throw new InvalidOperationException("CCM_ProgramsManager.ExecuteProgram returned error " + ErrorCodes.FormatAndDescribe(unchecked((uint)code)) + ".");
                    }
                }
            }
            catch (Exception ex) when (IsNoUserRefusal(ex) && !AnyoneSignedIn(host))
            {
                log.Info("ExecuteProgram of task sequence " + packageId + " on " + host + " failed with nobody signed in: " + ex.Message);
                return NobodySignedIn;
            }
            log.InfoFormat("ExecuteProgram of task sequence {0} ({1}) requested on {2}; state before {3}{4}", packageId, found.ProgramId, host, found.State, found.FromPolicy ? " (found in the machine policy: CCM_Program didn't answer)" : "");

            // CCM_Program's EvaluationState numbers aren't CCM_SoftwareUpdate's: 1.4.0.74 read one as "waiting for a
            // maintenance window" three seconds in, while DEV02 had already started the task sequence. So the row goes by
            // TsManager.exe running, or by a new LastRunTime with its LastRunStatus and LastExitCode.
            long lastState = found.State;
            for (int waited = 0; waited < WatchSeconds; waited += WatchEverySeconds)
            {
                Thread.Sleep(WatchEverySeconds * 1000);
                if (TaskSequenceRunning(host)) return "Started: the task sequence is running";
                if (found.FromPolicy) continue;
                try
                {
                    using (ManagementObject program = FindProgram(host, packageId))
                    {
                        if (program == null) continue;
                        lastState = program["EvaluationState"] == null ? -1 : Convert.ToInt64(program["EvaluationState"]);
                        string lastRun = program["LastRunTime"] as string;
                        if (string.IsNullOrEmpty(lastRun) || string.Equals(lastRun, found.LastRun, StringComparison.Ordinal)) continue;
                        string status = program["LastRunStatus"] as string;
                        object exitCode = program["LastExitCode"];
                        log.InfoFormat("Task sequence {0} on {1}: LastRunStatus {2}, LastExitCode {3}, EvaluationState {4}", packageId, host, status, exitCode, lastState);
                        return "Ran: " + (string.IsNullOrEmpty(status) ? "finished" : status) + (exitCode != null ? ", exit code " + exitCode : "") + ". smsts.log on the device has its steps";
                    }
                }
                catch (ManagementException ex) when (ex.ErrorCode == ManagementStatus.Failed)
                {
                    found.FromPolicy = true;   // the user signed out meanwhile: TsManager.exe is all that's left to watch
                }
            }
            log.InfoFormat("Task sequence {0} on {1}: no run seen in {2} seconds; EvaluationState {3} (was {4})", packageId, host, WatchSeconds, lastState, found.State);
            return "Asked to start; it hadn't run within " + WatchSeconds + " seconds: execmgr.log on the device says what it's waiting for";
        }

        // --- The picker -------------------------------------------------------------------------------------------

        /// <summary>
        /// Step 1: the site's application and task sequence deployments, with how many of the devices each reaches.
        /// Reads only the site; no device is contacted until the questions are answered.
        /// </summary>
        private sealed class PickerDialog : Form
        {
            private readonly ConnectionManagerBase connection;
            private readonly List<int> deviceIds;
            private readonly int deviceCount;
            private readonly string target;
            private readonly ListView list;
            private readonly FilterTextBox filter;
            private readonly CheckBox reachingOnly;
            private readonly Label status;
            private readonly Button go;
            private List<Deployment> deployments = new List<Deployment>();
            private int sortColumn;
            private bool sortDescending;

            public Deployment Picked { get; private set; }

            public PickerDialog(ConnectionManagerBase connection, List<IResultObject> devices, string target)
            {
                this.connection = connection;
                this.target = target;
                deviceCount = devices.Count;
                deviceIds = devices.Select(d => d["ResourceID"].IntegerValue).Where(id => id != 0).ToList();

                SuspendLayout();
                AutoScaleDimensions = new SizeF(6F, 13F);
                AutoScaleMode = AutoScaleMode.Font;
                Text = "Install Application: " + target;
                ClientSize = new Size(900, 440);
                MinimumSize = new Size(560, 300);
                StartPosition = FormStartPosition.CenterParent;
                ShowInTaskbar = false;
                MinimizeBox = false;

                Label intro = new Label
                {
                    Location = new Point(12, 10),
                    Size = new Size(876, 30),
                    Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right,
                    Text = "Pick an application or task sequence deployed on the site. It installs or runs on " + target + " now, like Install in Software Center. Nothing is sent to any device until you confirm.",
                };
                filter = new FilterTextBox { Location = new Point(12, 46), Size = new Size(300, 20) };
                filter.TextChanged += (s, e) => Fill();
                reachingOnly = new CheckBox { Text = "Only deployments that reach these devices", Location = new Point(330, 47), AutoSize = true, Checked = true };
                reachingOnly.CheckedChanged += (s, e) => Fill();

                list = new ListView
                {
                    Location = new Point(12, 74),
                    Size = new Size(876, 314),
                    Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right,
                    View = View.Details,
                    FullRowSelect = true,
                    MultiSelect = false,
                    HideSelection = false,
                };
                list.Columns.Add("Name", 300);
                list.Columns.Add("Type", 100);
                list.Columns.Add("Purpose", 80);
                list.Columns.Add("Deployed to", 250);
                list.Columns.Add("Reaches", 120);
                list.SelectedIndexChanged += (s, e) => ShowPicked();
                list.DoubleClick += (s, e) => { if (go.Enabled) Accept(); };
                list.ColumnClick += (s, e) =>
                {
                    sortDescending = e.Column == sortColumn && !sortDescending;
                    sortColumn = e.Column;
                    list.ListViewItemSorter = new ListViewSorter(sortColumn, sortDescending);
                };

                status = new Label
                {
                    Location = new Point(12, 400),
                    Size = new Size(714, 28),
                    Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right,
                    AutoEllipsis = true,
                    Text = "Loading the site's deployments...",
                };
                go = new Button { Text = "Install...", Location = new Point(732, 402), Size = new Size(75, 23), Anchor = AnchorStyles.Bottom | AnchorStyles.Right, Enabled = false };
                go.Click += (s, e) => Accept();
                Button cancel = new Button { Text = "Cancel", DialogResult = DialogResult.Cancel, Location = new Point(813, 402), Size = new Size(75, 23), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };

                Controls.AddRange(new Control[] { intro, filter, reachingOnly, list, status, go, cancel });
                CancelButton = cancel;
                ResumeLayout(false);
                PerformLayout();

                Shown += (s, e) => LoadDeployments();
            }

            private void LoadDeployments()
            {
                Cursor = Cursors.WaitCursor;
                status.Refresh();
                try
                {
                    deployments = ReadDeployments(connection);
                    Dictionary<string, int> reach = CountReach(connection, deviceIds, deployments.Select(d => d.CollectionId));
                    foreach (Deployment deployment in deployments)
                    {
                        deployment.Reaches = deployment.CollectionId != null && reach.TryGetValue(deployment.CollectionId, out int count) ? count : 0;
                    }
                    log.InfoFormat("Install Application on many devices: {0} deployment(s), {1} reaching some of {2}", deployments.Count, deployments.Count(d => d.Reaches > 0), target);
                }
                catch (SmsException ex)
                {
                    log.Error("Couldn't read the site's deployments", ex);
                    status.Text = "Couldn't read the site's deployments: " + ex.Message;
                    return;
                }
                finally
                {
                    Cursor = Cursors.Default;
                }
                Fill();
            }

            private void Fill()
            {
                string text = filter.Text.Trim();
                List<Deployment> shown = deployments
                    .Where(d => !reachingOnly.Checked || d.Reaches > 0)
                    .Where(d => text.Length == 0 || (d.Name ?? "").IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0 || (d.CollectionName ?? "").IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0)
                    .ToList();

                list.BeginUpdate();
                list.Items.Clear();
                foreach (Deployment deployment in shown)
                {
                    ListViewItem item = new ListViewItem(deployment.Name ?? "(unnamed)") { Tag = deployment };
                    item.SubItems.Add(deployment.TypeText);
                    item.SubItems.Add(deployment.PurposeText);
                    item.SubItems.Add(deployment.CollectionName ?? deployment.CollectionId);
                    ListViewItem.ListViewSubItem reaches = item.SubItems.Add(string.Format("{0} of {1}", deployment.Reaches, deviceCount));
                    reaches.Tag = deployment.Reaches;
                    list.Items.Add(item);
                }
                list.EndUpdate();
                go.Enabled = false;
                status.Text = shown.Count == 0
                    ? (deployments.Count == 0 ? "The site has no application or task sequence deployments." : "No deployment reaches these devices. Untick the box to see every deployment.")
                    : string.Format("{0} deployment{1}. Pick one.", shown.Count, shown.Count == 1 ? "" : "s");
            }

            private Deployment Selected() => list.SelectedItems.Count == 1 ? list.SelectedItems[0].Tag as Deployment : null;

            private void ShowPicked()
            {
                Deployment deployment = Selected();
                if (deployment == null)
                {
                    go.Enabled = false;
                    return;
                }
                go.Text = deployment.IsTaskSequence ? "Run..." : "Install...";
                string reach = deployment.Reaches == deviceCount ? "" : string.Format(" (the deployment reaches {0} of them)", deployment.Reaches);
                if (deployment.IsTaskSequence && deployment.Intent == RequiredIntent)
                {
                    go.Enabled = false;
                    status.Text = "Required: the client already runs it on its own schedule. Layer8 only runs Available task sequences.";
                }
                else
                {
                    go.Enabled = true;
                    status.Text = string.Format("{0} {1} on {2} device{3}{4}", deployment.IsTaskSequence ? "Run task sequence" : "Install", deployment.Name, deviceCount, deviceCount == 1 ? "" : "s", reach);
                }
            }

            private void Accept()
            {
                Picked = Selected();
                if (Picked == null) return;
                DialogResult = DialogResult.OK;
                Close();
            }
        }
    }
}
