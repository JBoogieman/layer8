using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.Schema;
using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace Layer8.Device
{
    /// <summary>A device's state for one deployment. Lower is worse: a device with several rows keeps its worst.</summary>
    internal enum DeployState
    {
        Error = 1,
        InProgress,
        RequirementsNotMet,
        NonCompliant,
        Unknown,
        Success,
    }

    /// <summary>One device (or, for a user deployment, one user on a device) and where it stands.</summary>
    internal sealed class StatusRow
    {
        /// <summary>The device's ResourceID; 0 for a user the site has no device for.</summary>
        public int Id;
        public string Device;
        public DeployState State;
        public uint Error;
        /// <summary>The error's meaning: the site's own text where it has one, otherwise ErrorCodes'.</summary>
        public string ErrorText;
        /// <summary>The device's last status message, local time; null where the class has no time.</summary>
        public DateTime? LastStatus;
        public string User;
        /// <summary>The deployment type, the enforcement state, the CIs that aren't compliant, or the last message.</summary>
        public string Detail;
    }

    /// <summary>
    /// The deployment a Monitoring > Deployments row is (SMS_DeploymentSummary): what it deploys, to which collection,
    /// and the site's counts and summarization time. Properties a site doesn't hand back stay empty.
    /// </summary>
    internal sealed class DeploymentInfo
    {
        // SMS_DeploymentSummary.FeatureType.
        internal const int Application = 1;
        internal const int Package = 2;
        internal const int SoftwareUpdate = 5;
        internal const int Baseline = 6;
        internal const int TaskSequence = 7;

        public int FeatureType;
        public int AssignmentId;
        /// <summary>The deployment's ID: for a package or task sequence, its advertisement ID.</summary>
        public string DeploymentId;
        public string Software, Collection, CollectionId, ModelName;
        public bool Required;
        public bool Uninstall;
        /// <summary>The site's last summarization of this deployment, local time.</summary>
        public DateTime? Summarized;
        public int? Targeted, Success, InProgress, Errors, Other, Unknown;

        private static readonly Regex SafeId = new Regex(@"^[A-Za-z0-9_{}\-]{1,64}\z", RegexOptions.CultureInvariant);

        internal static DeploymentInfo From(IResultObject summary)
        {
            return new DeploymentInfo
            {
                FeatureType = DeploymentStatus.Int(summary, "FeatureType") ?? 0,
                AssignmentId = DeploymentStatus.Int(summary, "AssignmentID") ?? 0,
                DeploymentId = DeploymentStatus.Text(summary, "DeploymentID"),
                Software = DeploymentStatus.Text(summary, "SoftwareName") ?? "(unnamed)",
                Collection = DeploymentStatus.Text(summary, "CollectionName"),
                CollectionId = DeploymentStatus.Text(summary, "CollectionID"),
                ModelName = DeploymentStatus.Text(summary, "ModelName"),
                // DeploymentIntent 1 Required, 2 Available; DesiredConfigType 2 is an uninstall.
                Required = DeploymentStatus.Int(summary, "DeploymentIntent") == 1,
                Uninstall = DeploymentStatus.Int(summary, "DesiredConfigType") == 2,
                Summarized = DeploymentStatus.Utc(summary, "SummarizationTime")?.ToLocalTime(),
                Targeted = DeploymentStatus.Int(summary, "NumberTargeted"),
                Success = DeploymentStatus.Int(summary, "NumberSuccess"),
                InProgress = DeploymentStatus.Int(summary, "NumberInProgress"),
                Errors = DeploymentStatus.Int(summary, "NumberErrors"),
                Other = DeploymentStatus.Int(summary, "NumberOther"),
                Unknown = DeploymentStatus.Int(summary, "NumberUnknown"),
            };
        }

        /// <summary>An ID that can go into a WQL string as it is, or null: IDs come from the site, but nothing is quoted on trust.</summary>
        internal static string Safe(string id) => id != null && SafeId.IsMatch(id) ? id : null;

        /// <summary>The deployment's own row again, for a fresh summarization time and counts (Refresh).</summary>
        internal static DeploymentInfo Reread(ConnectionManagerBase connection, DeploymentInfo old)
        {
            string id = Safe(old.DeploymentId);
            if (id == null) return old;
            using (IResultObject results = connection.QueryProcessor.ExecuteQuery("SELECT * FROM SMS_DeploymentSummary WHERE DeploymentID = '" + id + "'"))
            {
                foreach (IResultObject summary in results) return From(summary);
            }
            return old;
        }

        /// <summary>True when the deployment goes to a user collection (SMS_Collection.CollectionType 1).</summary>
        internal bool UserCollection(ConnectionManagerBase connection)
        {
            string id = Safe(CollectionId);
            if (id == null) return false;
            using (IResultObject results = connection.QueryProcessor.ExecuteQuery("SELECT CollectionType FROM SMS_Collection WHERE CollectionID = '" + id + "'"))
            {
                foreach (IResultObject collection in results) return DeploymentStatus.Int(collection, "CollectionType") == 1;
            }
            return false;
        }

        internal bool OfferRetry => FeatureType == Application || FeatureType == SoftwareUpdate || FeatureType == Baseline;
    }

    /// <summary>
    /// Deployment Status: every device of one deployment and where it stands, from the site's deployment status classes
    /// (as fresh as the last summarization, which the window names). Apps, software updates and update groups,
    /// configuration baselines, packages and task sequences. Only reads; its Retry Failed button is Retry Failed
    /// Devices, with its own question.
    /// </summary>
    public static class DeploymentStatus
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(DeploymentStatus));

        internal const string Title = "Deployment Status";
        // Rows read between progress reports, so a 20,000-device deployment counts up instead of looking stuck.
        internal const int Page = 1000;

        /// <summary>
        /// Console entry point: the Layer8 menu on a deployment in Monitoring > Deployments (applications and packages)
        /// and on the Deployments tab of a software update group, a software update, a baseline or a task sequence.
        /// </summary>
        public static void Show(object sender, ScopeNode scopeNode, ActionDescription action, IResultObject selectedResultObjects, PropertyDataUpdated dataUpdatedDelegate, Status status)
        {
            SafeAction.Run(action?.DisplayName ?? Title, () =>
            {
                IResultObject summary = SummaryOf(selectedResultObjects);
                if (summary == null)
                {
                    MessageBox.Show(NoSummary, Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                DeploymentInfo deployment = DeploymentInfo.From(summary);
                string problem = Unsupported(deployment);
                if (problem != null)
                {
                    MessageBox.Show(problem, Title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                using (DeploymentStatusDialog dialog = new DeploymentStatusDialog(action, summary, deployment))
                {
                    dialog.ShowDialog();
                }
            });
        }

        internal const string NoSummary = "The site has no deployment status for this deployment yet. Run Summarization on it in Monitoring > Deployments, or wait for the next one, and try again.";

        /// <summary>
        /// The deployment's SMS_DeploymentSummary row, or null when the site has none yet. Monitoring > Deployments and
        /// the Deployments tabs of baselines and task sequences list those rows already. The Deployments tabs of a
        /// software update group and of a software update list assignments instead (SMS_UpdateGroupAssignment,
        /// SMS_UpdatesAssignment, DEV01's console 5.2609), whose summary row carries the same AssignmentID.
        /// </summary>
        internal static IResultObject SummaryOf(IResultObject selected)
        {
            if (selected == null) return null;
            if (Int(selected, "FeatureType").HasValue) return selected;
            int? assignmentId = Int(selected, "AssignmentID");
            if (!assignmentId.HasValue || assignmentId.Value <= 0) return null;
            // Not disposed: the caller reads the row after this returns (DeploymentRetry.DevicesById does the same).
            IResultObject results = selected.ConnectionManager.QueryProcessor.ExecuteQuery(string.Format(CultureInfo.InvariantCulture,
                "SELECT * FROM SMS_DeploymentSummary WHERE AssignmentID = {0} AND FeatureType = {1}", assignmentId.Value, DeploymentInfo.SoftwareUpdate));
            foreach (IResultObject summary in results) return summary;
            return null;
        }

        internal static string Unsupported(DeploymentInfo deployment)
        {
            switch (deployment.FeatureType)
            {
                case DeploymentInfo.Application:
                case DeploymentInfo.SoftwareUpdate:
                case DeploymentInfo.Baseline:
                    return deployment.AssignmentId > 0 ? null : "The site didn't say which deployment this is (no AssignmentID).";
                case DeploymentInfo.Package:
                case DeploymentInfo.TaskSequence:
                    return DeploymentInfo.Safe(deployment.DeploymentId) != null ? null : "The site didn't say which deployment this is (no DeploymentID).";
                default:
                    return Title + " works for application, software update, configuration baseline, package and task sequence deployments.";
            }
        }

        /// <summary>
        /// Every device's row for the deployment, read from the site. Runs on a background thread; progress gets the
        /// number of rows read so far, every <see cref="Page"/> rows. One row per device, or per user and device for a
        /// user deployment; a device the site lists more than once (a row per deployment type or CI) keeps its worst state.
        /// </summary>
        internal static List<StatusRow> Read(ConnectionManagerBase connection, DeploymentInfo deployment, Action<int> progress, CancellationToken token)
        {
            Rows rows = new Rows(progress, token);
            string assignment = deployment.AssignmentId.ToString(CultureInfo.InvariantCulture);
            switch (deployment.FeatureType)
            {
                case DeploymentInfo.Application:
                    rows.Query(connection, "SELECT * FROM SMS_AppDeploymentAssetDetails WHERE AssignmentID = " + assignment, row =>
                    {
                        int enforcement = Int(row, "EnforcementState") ?? 0;
                        string type = Text(row, "DTName");
                        string state = AppDiagnosis.EnforcementText(enforcement);
                        return new StatusRow
                        {
                            Id = Int(row, "MachineID") ?? 0,
                            Device = Text(row, "MachineName"),
                            User = UserText(row),
                            State = (DeployState)AppDiagnosis.StatusToState(Int(row, "AppStatusType") ?? 4),
                            LastStatus = FirstTime(row, "LastStatusTime", "StatusTime"),
                            Detail = type == null ? state : state == null ? type : type + ": " + state,
                        };
                    });
                    // An application's error codes are kept in their own class, one row per device and deployment type.
                    if (rows.Any(r => r.State == DeployState.Error))
                    {
                        rows.Each(connection, "SELECT * FROM SMS_AppDeploymentErrorAssetDetails WHERE AssignmentID = " + assignment, row =>
                        {
                            uint code = Code(row, "ErrorCode");
                            if (code == 0) return;
                            StatusRow found = rows.Find(Int(row, "MachineID") ?? 0, Text(row, "MachineName"), UserText(row));
                            if (found != null && found.Error == 0) found.Error = code;
                        });
                    }
                    rows.Unknowns(connection, assignment);
                    break;

                case DeploymentInfo.SoftwareUpdate:
                    rows.Query(connection, "SELECT * FROM SMS_SUMDeploymentAssetDetails WHERE AssignmentID = " + assignment, row =>
                    {
                        int status = Int(row, "StatusType") ?? 4;
                        string description = Text(row, "StatusDescription");
                        return new StatusRow
                        {
                            Id = Int(row, "ResourceID") ?? 0,
                            Device = Text(row, "DeviceName"),
                            State = status == 1 ? DeployState.Success : status == 2 ? DeployState.InProgress : status == 5 ? DeployState.Error : DeployState.Unknown,
                            Error = status == 5 ? Code(row, "StatusErrorCode") : 0,
                            ErrorText = status == 5 ? description : null,
                            LastStatus = FirstTime(row, "StatusTime"),
                            Detail = status == 5 ? null : description,
                        };
                    });
                    rows.Unknowns(connection, assignment);
                    break;

                case DeploymentInfo.Baseline:
                    // One row per device and CI: compliant, non-compliant (with the CI), or in error (with the CI's code).
                    bool toUsers = deployment.UserCollection(connection);
                    rows.Query(connection, "SELECT * FROM SMS_DCMDeploymentCompliantAssetDetails WHERE AssignmentID = " + assignment, row => BaselineRow(row, DeployState.Success, toUsers));
                    rows.Query(connection, "SELECT * FROM SMS_DCMDeploymentNonCompliantAssetDetails WHERE AssignmentID = " + assignment, row => BaselineRow(row, DeployState.NonCompliant, toUsers));
                    rows.Query(connection, "SELECT * FROM SMS_DCMDeploymentErrorAssetDetails WHERE AssignmentID = " + assignment, row =>
                    {
                        StatusRow error = BaselineRow(row, DeployState.Error, toUsers);
                        error.Error = Code(row, "ErrorCode");
                        error.ErrorText = Text(row, "ErrorDescription");
                        return error;
                    });
                    rows.Unknowns(connection, assignment);
                    break;

                default:
                    // Packages and task sequences: one row per device, by the deployment's (advertisement's) ID.
                    rows.Query(connection, "SELECT * FROM SMS_ClassicDeploymentAssetDetails WHERE DeploymentID = '" + DeploymentInfo.Safe(deployment.DeploymentId) + "'", row =>
                    {
                        int status = Int(row, "StatusType") ?? 4;
                        return new StatusRow
                        {
                            Id = FirstInt(row, "DeviceID", "ResourceID") ?? 0,
                            Device = Text(row, "DeviceName"),
                            State = status == 1 ? DeployState.Success : status == 2 ? DeployState.InProgress : status == 5 ? DeployState.Error : DeployState.Unknown,
                            Error = status == 5 ? FirstCode(row, "LastExitCode", "ExitCode", "LastStatusErrorCode") : 0,
                            LastStatus = FirstTime(row, "LastStatusTime", "StatusTime"),
                            Detail = FirstText(row, "LastStatusMessageIDName", "StatusDescription", "LastStatusMessageDesc"),
                        };
                    });
                    // A classic deployment has no class for the devices with no status (apps, updates and baselines have
                    // SMS_CIDeploymentUnknownAssetDetails): an Available task sequence nobody ran had no rows at all on Dec 10,
                    // while the console counted its 2 targeted devices as Unknown. Its collection's devices (ResourceType 5) stand in.
                    string collection = DeploymentInfo.Safe(deployment.CollectionId);
                    if (collection != null)
                    {
                        rows.Each(connection, "SELECT ResourceID, Name FROM SMS_FullCollectionMembership WHERE CollectionID = '" + collection + "' AND ResourceType = 5", row =>
                        {
                            int id = Int(row, "ResourceID") ?? 0;
                            string device = Text(row, "Name");
                            if (id <= 0 || rows.Find(id, device, null) != null) return;
                            rows.Add(new StatusRow { Id = id, Device = device, State = DeployState.Unknown, Detail = "No status from it yet" });
                        });
                    }
                    break;
            }
            List<StatusRow> list = rows.ToList();
            foreach (StatusRow row in list.Where(r => r.State == DeployState.Error && r.Error != 0 && string.IsNullOrWhiteSpace(r.ErrorText)))
                row.ErrorText = ErrorCodes.Describe(row.Error);
            log.InfoFormat("{0}: {1} ({2}): {3}", Title, deployment.Software, deployment.Collection,
                string.Join(", ", list.GroupBy(r => r.State).OrderBy(g => g.Key).Select(g => StateName(g.Key, true) + " " + g.Count())));
            return list;
        }

        private static StatusRow BaselineRow(IResultObject row, DeployState state, bool toUsers)
        {
            // An asset is a user when the baseline goes to a user collection. AssetType isn't used: the SDK documents
            // 0 as a user and 1 as a device, but a device collection's rows have 0 too (Layer8 Test Baseline, Dec 10).
            bool user = toUsers;
            string name = Text(row, "AssetName");
            string ci = Text(row, "CIName") ?? Text(row, "BLName");
            return new StatusRow
            {
                Id = user ? 0 : Int(row, "AssetID") ?? 0,
                Device = user ? null : name,
                User = user ? name : null,
                State = state,
                Detail = state == DeployState.Success || ci == null ? null : (state == DeployState.NonCompliant ? "Non-compliant: " : "Error: ") + ci,
            };
        }

        /// <summary>The rows being read, one per device (and user), with each device's worst state and every detail.</summary>
        private sealed class Rows : IEnumerable<StatusRow>
        {
            private readonly Dictionary<string, StatusRow> byKey = new Dictionary<string, StatusRow>(StringComparer.OrdinalIgnoreCase);
            private readonly Action<int> progress;
            private readonly CancellationToken token;
            private int read;

            public Rows(Action<int> progress, CancellationToken token)
            {
                this.progress = progress;
                this.token = token;
            }

            private static string Key(int id, string device, string user) => (id > 0 ? id.ToString(CultureInfo.InvariantCulture) : device ?? string.Empty) + "|" + (user ?? string.Empty);

            public StatusRow Find(int id, string device, string user)
            {
                if (byKey.TryGetValue(Key(id, device, user), out StatusRow row)) return row;
                // A user deployment's error row can come without the user: the device's first row then.
                return user == null ? byKey.Values.FirstOrDefault(r => r.Id == id && id > 0) : null;
            }

            public void Each(ConnectionManagerBase connection, string wql, Action<IResultObject> take)
            {
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(wql))
                {
                    foreach (IResultObject row in results)
                    {
                        token.ThrowIfCancellationRequested();
                        take(row);
                        if (++read % Page == 0) progress?.Invoke(read);
                    }
                }
            }

            public void Query(ConnectionManagerBase connection, string wql, Func<IResultObject, StatusRow> make) => Each(connection, wql, row => Add(make(row)));

            /// <summary>The devices targeted that haven't sent any status (SMS_CIDeploymentUnknownAssetDetails).</summary>
            public void Unknowns(ConnectionManagerBase connection, string assignment)
            {
                Each(connection, "SELECT * FROM SMS_CIDeploymentUnknownAssetDetails WHERE AssignmentID = " + assignment, row =>
                {
                    int id = Int(row, "MachineID") ?? 0;
                    string device = Text(row, "MachineName"), user = UserText(row);
                    if (Find(id, device, user) != null) return;
                    Add(new StatusRow { Id = id, Device = device, User = user, State = DeployState.Unknown, Detail = "No status from it yet" });
                });
            }

            public void Add(StatusRow row)
            {
                string key = Key(row.Id, row.Device, row.User);
                if (!byKey.TryGetValue(key, out StatusRow kept))
                {
                    byKey[key] = row;
                    return;
                }
                // Several rows for one device: the worst state wins, details from each are kept once.
                if (row.State < kept.State)
                {
                    kept.State = row.State;
                    kept.Error = row.Error;
                    kept.ErrorText = row.ErrorText;
                }
                if (kept.Error == 0 && row.Error != 0) { kept.Error = row.Error; kept.ErrorText = row.ErrorText; }
                if (row.LastStatus.HasValue && (!kept.LastStatus.HasValue || row.LastStatus.Value > kept.LastStatus.Value)) kept.LastStatus = row.LastStatus;
                if (kept.Device == null) kept.Device = row.Device;
                if (!string.IsNullOrEmpty(row.Detail) && (kept.Detail == null || !kept.Detail.Split(new[] { "; " }, StringSplitOptions.None).Contains(row.Detail)))
                    kept.Detail = kept.Detail == null ? row.Detail : kept.Detail + "; " + row.Detail;
            }

            public IEnumerator<StatusRow> GetEnumerator() => byKey.Values.GetEnumerator();

            IEnumerator IEnumerable.GetEnumerator() => GetEnumerator();
        }

        /// <summary>A state's name; Success reads "Compliant" for software updates and baselines, as the console says it.</summary>
        internal static string StateName(DeployState state, bool compliance)
        {
            switch (state)
            {
                case DeployState.Error: return "Error";
                case DeployState.InProgress: return "In progress";
                case DeployState.RequirementsNotMet: return "Requirements not met";
                case DeployState.NonCompliant: return "Non-compliant";
                case DeployState.Unknown: return "Unknown";
                default: return compliance ? "Compliant" : "Success";
            }
        }

        // --- Reading the site's rows: a property a site doesn't have reads as empty, rather than stopping the read -----

        private static object Value(IResultObject row, string property)
        {
            try
            {
                return row[property].ObjectValue;
            }
            catch (Exception ex) when (!(ex is OutOfMemoryException))
            {
                // A record without the property throws rather than answering null (ClientActions.ResourceId).
                return null;
            }
        }

        internal static int? Int(IResultObject row, string property)
        {
            object value = Value(row, property);
            if (value == null) return null;
            try { return Convert.ToInt32(value, CultureInfo.InvariantCulture); }
            catch (Exception ex) when (ex is FormatException || ex is OverflowException || ex is InvalidCastException) { return null; }
        }

        internal static string Text(IResultObject row, string property)
        {
            string text = Value(row, property) as string;
            return string.IsNullOrWhiteSpace(text) ? null : text.Trim();
        }

        /// <summary>
        /// The user of a user deployment's row, or null. A device deployment's rows name "(SYSTEM)" (DEV01, Dec 10),
        /// which isn't a person: it would only clutter the User column and Why.
        /// </summary>
        internal static string UserText(IResultObject row)
        {
            string user = Text(row, "UserName");
            return user == null || user.StartsWith("(", StringComparison.Ordinal) ? null : user;
        }

        /// <summary>UInt32 codes such as 0x87D00324 come back as an unsigned or a signed number, depending on the class.</summary>
        internal static uint Code(IResultObject row, string property)
        {
            object value = Value(row, property);
            if (value == null) return 0;
            try { return unchecked((uint)Convert.ToInt64(value, CultureInfo.InvariantCulture)); }
            catch (Exception ex) when (ex is FormatException || ex is OverflowException || ex is InvalidCastException) { return 0; }
        }

        /// <summary>A site time, which the site keeps in UTC and hands back unmarked (HealthCheck.SiteUtc).</summary>
        internal static DateTime? Utc(IResultObject row, string property)
        {
            object value = Value(row, property);
            DateTime when;
            if (value is DateTime time) when = time;
            else if (value is string dmtf && dmtf.Length >= 14 && DateTime.TryParseExact(dmtf.Substring(0, 14), "yyyyMMddHHmmss", CultureInfo.InvariantCulture, DateTimeStyles.None, out DateTime parsed)) when = parsed;
            else return null;
            return when.Year >= 2000 ? DateTime.SpecifyKind(when, DateTimeKind.Utc) : (DateTime?)null;
        }

        private static DateTime? FirstTime(IResultObject row, params string[] properties)
        {
            foreach (string property in properties)
            {
                DateTime? utc = Utc(row, property);
                if (utc.HasValue) return utc.Value.ToLocalTime();
            }
            return null;
        }

        private static int? FirstInt(IResultObject row, params string[] properties) => properties.Select(p => Int(row, p)).FirstOrDefault(v => v.HasValue);

        private static uint FirstCode(IResultObject row, params string[] properties) => properties.Select(p => Code(row, p)).FirstOrDefault(v => v != 0);

        private static string FirstText(IResultObject row, params string[] properties) => properties.Select(p => Text(row, p)).FirstOrDefault(v => v != null);
    }

    /// <summary>
    /// Deployment Status's window: tiles across the top count each state and show just those devices when clicked; the
    /// list below sorts, filters, copies and exports. Retry Failed (on the Error tile, for apps, updates and baselines)
    /// is Retry Failed Devices, with its own question; Why Isn't It Installed? (apps) only reads.
    /// </summary>
    internal sealed class DeploymentStatusDialog : Form
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(DeploymentStatusDialog));

        private static readonly string[] Columns = { "Device", "State", "Error code", "Error", "Last status", "User", "Details" };
        private static readonly int[] StartWidths = { 140, 120, 110, 260, 130, 140, 360 };

        private readonly ActionDescription action;
        private readonly IResultObject deploymentObject;
        private readonly ConnectionManagerBase connection;
        private DeploymentInfo deployment;
        private List<StatusRow> rows = new List<StatusRow>();
        private readonly bool compliance;

        private readonly ToolTip tips = new ToolTip();
        private readonly FlowLayoutPanel tilePanel;
        private readonly List<Tile<StatusRow>> tiles = new List<Tile<StatusRow>>();
        private readonly Tile<StatusRow> allTile;
        private readonly Tile<StatusRow> errorTile;
        private Tile<StatusRow> activeTile;
        private readonly TextBox filter;
        private readonly Label shown;
        private readonly ListView list;
        private readonly Label status;
        private readonly ProgressBar progress;
        private readonly Button refresh;
        private readonly Button retry;
        private readonly Button why;
        private CancellationTokenSource cancel;
        private bool running;
        private int sortColumn;
        private bool descending;

        public DeploymentStatusDialog(ActionDescription action, IResultObject deploymentObject, DeploymentInfo deployment)
        {
            this.action = action;
            this.deploymentObject = deploymentObject;
            this.deployment = deployment;
            connection = deploymentObject.ConnectionManager;
            compliance = deployment.FeatureType == DeploymentInfo.SoftwareUpdate || deployment.FeatureType == DeploymentInfo.Baseline;

            SuspendLayout();
            AutoScaleDimensions = new SizeF(6F, 13F);
            AutoScaleMode = AutoScaleMode.Font;
            Text = DeploymentStatus.Title + ": " + deployment.Software + " to " + deployment.Collection;
            ClientSize = new Size(1160, 600);
            MinimumSize = new Size(720, 400);
            StartPosition = FormStartPosition.CenterParent;
            ShowInTaskbar = false;
            ShowIcon = false;
            MinimizeBox = false;

            tilePanel = new FlowLayoutPanel
            {
                Dock = DockStyle.Top,
                AutoSize = true,
                AutoSizeMode = AutoSizeMode.GrowAndShrink,
                WrapContents = true,
                Padding = new Padding(9, 10, 9, 2),
            };
            allTile = AddTile("Devices", "Every device the site has status for, and every device targeted that hasn't sent any. Click to show them all", Tone.Neutral, row => true);
            allTile.Selected = true;
            AddState(DeployState.Success, Tone.Good, compliance ? "The deployment's state is reached: installed, or not needed" : "Installed, or ran successfully");
            AddState(DeployState.InProgress, Tone.Info, "Downloading, installing, waiting for a window, a deadline or a restart: the Details column says which");
            errorTile = AddState(DeployState.Error, Tone.Bad, "Failed, with the error code and what it means. Retry Failed re-runs the deployment on them");
            if (deployment.FeatureType == DeploymentInfo.Application)
                AddState(DeployState.RequirementsNotMet, Tone.Muted, "The deployment type's requirements say it doesn't apply to the device");
            if (deployment.FeatureType == DeploymentInfo.Baseline)
                AddState(DeployState.NonCompliant, Tone.Warn, "Evaluated, and a configuration item isn't in the state the baseline wants: the Details column names it");
            AddState(DeployState.Unknown, Tone.Muted, "Targeted, and no status from the device yet: offline, no client, or no policy yet");

            Panel filterBar = new Panel { Dock = DockStyle.Top, Height = 32 };
            filter = new FilterTextBox { Location = new Point(12, 6), Size = new Size(300, 20) };
            shown = new Label { Location = new Point(326, 9), AutoSize = true };
            filterBar.Controls.AddRange(new Control[] { filter, shown });

            list = new ListView
            {
                Dock = DockStyle.Fill,
                View = View.Details,
                FullRowSelect = true,
                HideSelection = false,
                MultiSelect = true,
                ShowItemToolTips = true,
            };
            typeof(Control).GetProperty("DoubleBuffered", BindingFlags.Instance | BindingFlags.NonPublic)?.SetValue(list, true, null);
            for (int i = 0; i < Columns.Length; i++) list.Columns.Add(Columns[i] + (i == 0 ? " ▲" : string.Empty), LogicalToDeviceUnits(StartWidths[i]));
            list.ListViewItemSorter = new ListViewSorter(0, false);
            Panel listPanel = new Panel { Dock = DockStyle.Fill, Padding = new Padding(12, 0, 12, 0) };
            listPanel.Controls.Add(list);

            ContextMenuStrip menu = new ContextMenuStrip();
            menu.Items.Add(new ToolStripMenuItem("Copy", null, (s, e) => CopyRows(true)));
            menu.Opening += (s, e) => e.Cancel = list.SelectedItems.Count == 0;
            list.ContextMenuStrip = menu;

            // The bottom bar, as the dashboard's and the AD Cleanup Report's: buttons stay clear of the title bar's.
            Panel bottom = new Panel { Dock = DockStyle.Bottom, Size = new Size(1160, 44) };
            Button copy = new Button { Text = "Copy", Location = new Point(12, 10), Size = new Size(75, 23) };
            Button export = new Button { Text = "Export...", Location = new Point(93, 10), Size = new Size(75, 23) };
            retry = new Button { Text = "Retry Failed...", Location = new Point(174, 10), Size = new Size(100, 23), Visible = false };
            tips.SetToolTip(retry, "Retry Failed Devices: re-runs the deployment on every device in error, after a question");
            why = new Button { Text = "Why?", Location = new Point(280, 10), Size = new Size(75, 23), Visible = deployment.FeatureType == DeploymentInfo.Application && AppDiagnosis.Unsupported(deployment) == null };
            tips.SetToolTip(why, "Why Isn't It Installed? on the selected devices, or on every device the list shows when none is selected. Only reads");
            status = new Label
            {
                Location = new Point(362, 10),
                Size = new Size(460, 23),
                Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right,
                AutoEllipsis = true,
                TextAlign = ContentAlignment.MiddleLeft,
            };
            progress = new ProgressBar { Location = new Point(832, 13), Size = new Size(150, 17), Anchor = AnchorStyles.Top | AnchorStyles.Right, Style = ProgressBarStyle.Marquee, Visible = false };
            refresh = new Button { Text = "Refresh", Location = new Point(992, 10), Size = new Size(75, 23), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            Button close = new Button { Text = "Close", DialogResult = DialogResult.Cancel, Location = new Point(1073, 10), Size = new Size(75, 23), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            bottom.Controls.AddRange(new Control[] { copy, export, retry, why, status, progress, refresh, close });

            filter.TextChanged += (s, e) => ApplyFilter();
            list.ColumnClick += (s, e) => SortBy(e.Column);
            list.KeyDown += (s, e) =>
            {
                if (e.Control && e.KeyCode == Keys.C) { CopyRows(true); e.Handled = true; }
                if (e.Control && e.KeyCode == Keys.A) { foreach (ListViewItem item in list.Items) item.Selected = true; e.Handled = true; }
            };
            copy.Click += (s, e) => CopyRows(false);
            export.Click += (s, e) => SafeAction.Run("Export", Export);
            retry.Click += (s, e) => SafeAction.Run("Retry Failed Devices", RetryClicked);
            why.Click += (s, e) => SafeAction.Run(AppDiagnosis.Title, WhyClicked);
            refresh.Click += (s, e) => Run();
            Shown += (s, e) => Run();
            FormClosing += (s, e) => cancel?.Cancel();

            Controls.AddRange(new Control[] { listPanel, filterBar, tilePanel, bottom });
            CancelButton = close;
            ResumeLayout(false);
            PerformLayout();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                cancel?.Cancel();
                tips.Dispose();
            }
            base.Dispose(disposing);
        }

        private Tile<StatusRow> AddState(DeployState state, Tone tone, string tip) => AddTile(DeploymentStatus.StateName(state, compliance), tip, tone, row => row.State == state);

        private Tile<StatusRow> AddTile(string caption, string tip, Tone tone, Func<StatusRow, bool> match)
        {
            Tile<StatusRow> tile = new Tile<StatusRow>(caption, tone, match) { Tip = tip };
            tile.Click += (s, e) => TileClicked(tile);
            tips.SetToolTip(tile, tip);
            tilePanel.Controls.Add(tile);
            tiles.Add(tile);
            return tile;
        }

        private void TileClicked(Tile<StatusRow> tile)
        {
            activeTile = tile == activeTile || tile == allTile ? null : tile;
            foreach (Tile<StatusRow> each in tiles) each.Selected = each == (activeTile ?? allTile);
            retry.Visible = activeTile == errorTile && deployment.OfferRetry;
            ApplyFilter();
        }

        private bool Matches(StatusRow row, ListViewItem item)
        {
            if (activeTile != null && !activeTile.Match(row)) return false;
            string text = filter.Text.Trim();
            if (text.Length == 0) return true;
            foreach (ListViewItem.ListViewSubItem cell in item.SubItems)
            {
                if (cell.Text.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0) return true;
            }
            return false;
        }

        private readonly Dictionary<StatusRow, ListViewItem> items = new Dictionary<StatusRow, ListViewItem>();

        private void ApplyFilter()
        {
            ListViewItem[] shownItems = rows.Where(row => Matches(row, items[row])).Select(row => items[row]).ToArray();
            list.BeginUpdate();
            IComparer sorter = list.ListViewItemSorter;
            list.ListViewItemSorter = null;
            list.Items.Clear();
            list.Items.AddRange(shownItems);
            list.ListViewItemSorter = sorter;   // setting it sorts
            list.EndUpdate();
            shown.Text = shownItems.Length == rows.Count ? string.Empty : string.Format(CultureInfo.CurrentCulture, "Showing {0:N0} of {1:N0}", shownItems.Length, rows.Count);
        }

        /// <summary>Reads the deployment's row and its devices' status on a background thread, then fills the tiles and the list.</summary>
        private void Run()
        {
            if (running) return;
            running = true;
            refresh.Enabled = false;
            progress.Visible = true;
            status.Text = "Reading the site's deployment status...";
            cancel?.Dispose();
            cancel = new CancellationTokenSource();
            CancellationToken token = cancel.Token;
            Stopwatch watch = Stopwatch.StartNew();
            DeploymentInfo current = deployment;
            Task.Run(() =>
            {
                DeploymentInfo fresh = DeploymentInfo.Reread(connection, current);
                List<StatusRow> read = DeploymentStatus.Read(connection, fresh, count => OnUi(() => status.Text = string.Format(CultureInfo.CurrentCulture, "Reading the site's deployment status: {0:N0} rows so far...", count)), token);
                return new KeyValuePair<DeploymentInfo, List<StatusRow>>(fresh, read);
            }, token).ContinueWith(task => OnUi(() =>
            {
                running = false;
                refresh.Enabled = true;
                progress.Visible = false;
                if (task.IsCanceled) return;
                if (task.IsFaulted)
                {
                    Exception root = SafeAction.Unwrap(task.Exception);
                    log.Warn(Text + ": couldn't read the deployment's status", root);
                    status.Text = "Couldn't read the deployment's status: " + root.Message.Trim();
                    tips.SetToolTip(status, status.Text);
                    return;
                }
                ShowResults(task.Result.Key, task.Result.Value, watch.Elapsed);
            }), TaskScheduler.Default);
        }

        private void ShowResults(DeploymentInfo fresh, List<StatusRow> read, TimeSpan took)
        {
            deployment = fresh;
            rows = read;
            items.Clear();
            foreach (StatusRow row in rows) items[row] = Item(row);
            foreach (Tile<StatusRow> tile in tiles) tile.Count = rows.Count(tile.Match);
            ApplyFilter();
            // Short enough for the window's opening width (1.4.0.67's longer line was cut off there); the rest is in the tooltip.
            string asOf = deployment.Summarized.HasValue ? "As of " + deployment.Summarized.Value.ToString("g", CultureInfo.CurrentCulture) : "As of the last summarization";
            string console = deployment.Targeted.HasValue ? string.Format(CultureInfo.CurrentCulture, " The console counts {0:N0} targeted.", deployment.Targeted.Value) : string.Empty;
            status.Text = string.Format(CultureInfo.CurrentCulture, "{0}: {1:N0} rows.{2}", asOf, rows.Count, console);
            tips.SetToolTip(status, string.Format(CultureInfo.CurrentCulture,
                "{0}, the site's last summarization of this deployment. {1:N0} rows, read in {2:0.0} s.{3}\n\nThe site summarizes deployment status every so often, so a device that changed in the last few minutes may not show it yet. Last status is filled in where the site keeps a time per device: software update deployments.",
                asOf, rows.Count, took.TotalSeconds, console));
        }

        /// <summary>One row of the list. The time shows in local time and sorts by its value; the code sorts as a number.</summary>
        private ListViewItem Item(StatusRow row)
        {
            ListViewItem item = new ListViewItem(row.Device ?? string.Empty) { Tag = row, ToolTipText = row.Detail ?? string.Empty };
            item.SubItems.Add(DeploymentStatus.StateName(row.State, compliance)).Tag = (int)row.State;
            ListViewItem.ListViewSubItem code = item.SubItems.Add(row.Error == 0 ? string.Empty : ErrorCodes.Format(row.Error));
            if (row.Error != 0) code.Tag = (long)row.Error;
            item.SubItems.Add(row.ErrorText ?? string.Empty);
            ListViewItem.ListViewSubItem time = item.SubItems.Add(row.LastStatus.HasValue ? row.LastStatus.Value.ToString("g", CultureInfo.CurrentCulture) : string.Empty);
            if (row.LastStatus.HasValue) time.Tag = row.LastStatus.Value;
            item.SubItems.Add(row.User ?? string.Empty);
            item.SubItems.Add(row.Detail ?? string.Empty);
            return item;
        }

        private void SortBy(int column)
        {
            descending = column == sortColumn && !descending;
            sortColumn = column;
            for (int i = 0; i < Columns.Length; i++)
            {
                list.Columns[i].Text = Columns[i] + (i == column ? (descending ? " ▼" : " ▲") : string.Empty);
            }
            list.ListViewItemSorter = new ListViewSorter(column, descending);   // setting it sorts
        }

        private IEnumerable<string[]> TableRows(bool selectedOnly)
        {
            yield return Columns;
            IEnumerable<ListViewItem> chosen = selectedOnly && list.SelectedItems.Count > 0
                ? list.SelectedItems.Cast<ListViewItem>()
                : list.Items.Cast<ListViewItem>();
            foreach (ListViewItem item in chosen)
            {
                string[] row = new string[Columns.Length];
                for (int i = 0; i < row.Length; i++) row[i] = i < item.SubItems.Count ? item.SubItems[i].Text : string.Empty;
                yield return row;
            }
        }

        private void CopyRows(bool selectedOnly)
        {
            StringBuilder text = new StringBuilder();
            foreach (string[] row in TableRows(selectedOnly)) text.AppendLine(string.Join("\t", row));
            Clipboard.SetDataObject(text.ToString(), true, 10, 100);
        }

        private void Export()
        {
            string name = DeploymentStatus.Title + " " + deployment.Software;
            foreach (char bad in Path.GetInvalidFileNameChars()) name = name.Replace(bad, '-');
            using (SaveFileDialog save = new SaveFileDialog
            {
                Title = "Export " + DeploymentStatus.Title,
                Filter = "CSV files (*.csv)|*.csv",
                FileName = string.Format(CultureInfo.InvariantCulture, "{0} {1:yyyy-MM-dd HHmm}.csv", name, DateTime.Now),
            })
            {
                if (save.ShowDialog(this) != DialogResult.OK) return;
                StringBuilder csv = new StringBuilder();
                // Device, user and deployment type names come from the site; CsvField keeps one starting with = from running as a formula.
                foreach (string[] row in TableRows(false)) csv.AppendLine(string.Join(",", row.Select(DeviceProgressDialog.CsvField)));
                File.WriteAllText(save.FileName, csv.ToString(), new UTF8Encoding(true));
                log.InfoFormat("{0}: exported {1} row(s) to {2}", Text, list.Items.Count, save.FileName);
            }
        }

        /// <summary>Retry Failed Devices, as on the menu: it finds the devices in error again and asks first.</summary>
        private void RetryClicked()
        {
            DeploymentRetry.Retry(action, deploymentObject);
            Run();
        }

        /// <summary>Why Isn't It Installed? on the selected rows, or every row the list shows.</summary>
        private void WhyClicked()
        {
            IEnumerable<ListViewItem> chosen = list.SelectedItems.Count > 0 ? list.SelectedItems.Cast<ListViewItem>() : list.Items.Cast<ListViewItem>();
            AppDiagnosis.Run(action, connection, deployment, chosen.Select(item => (StatusRow)item.Tag), this);
        }

        // The reads run on a background thread. Anything that touches the window goes back to its thread, and does
        // nothing once the window has closed.
        private void OnUi(Action update)
        {
            try
            {
                if (IsDisposed || !IsHandleCreated) return;
                BeginInvoke(update);
            }
            catch (ObjectDisposedException) { }
            catch (InvalidOperationException) { }
        }
    }
}
