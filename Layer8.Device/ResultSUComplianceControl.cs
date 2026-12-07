using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.DialogFramework;
using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;
using System.Management;

namespace Layer8.Device.PropertiesDialog
{
    public partial class ResultSUComplianceControl : SmsPageControl
    {
        private BackgroundWorker backgroundWorker;

        private readonly ListSorting sorting;


        public ResultSUComplianceControl(SmsPageData pageData)
          : base(pageData)
        {
            InitializeComponent();

            buttonSURefresh.Image = new Icon(Properties.Resources.reload, new Size(16, 16)).ToBitmap();

            Title = "Software Updates Compliance";
            // Sorts numbers by value and names the way Explorer does, not by the console's text sort (issue #3).
            sorting = new ListSorting(listViewSoftwareUpdates);
        }

        public override void InitializePageControl()
        {
            base.InitializePageControl();

            if (!PropertyManager["IsClient"].BooleanValue)
            {
                buttonSURefresh.Enabled = false;
            }

            Initialized = true;
        }

        private void ButtonSURefresh_Click(object sender, EventArgs e)
        {
            listViewSoftwareUpdates.IsLoading = true;
            listViewSoftwareUpdates.UpdateColumnWidth(columnHeaderAssignment);
            listViewSoftwareUpdates.Items.Clear();

            backgroundWorker = new BackgroundWorker();
            backgroundWorker.DoWork += new DoWorkEventHandler(InfoWorker_DoWork);
            backgroundWorker.RunWorkerCompleted += new RunWorkerCompletedEventHandler(InfoWorker_RunWorkerCompleted);
            backgroundWorker.WorkerSupportsCancellation = false;
            backgroundWorker.WorkerReportsProgress = false;
            buttonSURefresh.Enabled = false;
            UseWaitCursor = true;
            backgroundWorker.RunWorkerAsync();
        }

        // What the background read found; RunWorkerCompleted shows it on the UI thread.
        private sealed class ComplianceData
        {
            public readonly List<ListViewItem> Rows = new List<ListViewItem>();
            public string LastScan;
            public string CabSource;
            public string CabVersion;
        }

        private void InfoWorker_DoWork(object sender, DoWorkEventArgs e)
        {
            try
            {
                string host = PropertyManager["Name"].StringValue;
                ComplianceData data = new ComplianceData();

                ManagementScope scope = Utility.GetWMIScope(host, @"ccm\SoftwareUpdates\DeploymentAgent");
                ObjectQuery query = new ObjectQuery("SELECT * FROM CCM_AssignmentCompliance");
                List<ManagementObject> compliance = Utility.SearchWMIToList(scope, query);
                // it is faster to run two separate queries than one. SELECT SMS_AuthorizationList.LocalizedDisplayName FROM SMS_UpdateGroupAssignment JOIN SMS_AuthorizationList ON SMS_AuthorizationList.CI_ID = SMS_UpdateGroupAssignment.AssignedUpdateGroup WHERE SMS_UpdateGroupAssignment.AssignmentUniqueID =          
                List<IResultObject> assignments = Utility.SearchWMIToList(ConnectionManager, "SELECT * FROM SMS_UpdateGroupAssignment");
                List<IResultObject> updateGroups = Utility.SearchWMIToList(ConnectionManager, "SELECT * FROM SMS_AuthorizationList");
                // Updates deployed on their own, without a group, are SMS_UpdatesAssignment: LAB's only update
                // deployment on Nov 30 was one, and this tab listed nothing for it.
                List<IResultObject> singleUpdates = Utility.SearchWMIToList(ConnectionManager, "SELECT AssignmentUniqueID, AssignmentName FROM SMS_UpdatesAssignment");

                foreach (ManagementObject item in compliance)
                {
                    string id = item.Properties["AssignmentId"].Value as string;
                    string name = null;
                    var assignment = assignments.FirstOrDefault(x => string.Equals(x.Properties["AssignmentUniqueID"].StringValue, id, StringComparison.OrdinalIgnoreCase));
                    if (assignment != null)
                    {
                        var updateGroup = updateGroups.FirstOrDefault(x => x.Properties["CI_ID"].IntegerValue.Equals(assignment.Properties["AssignedUpdateGroup"].IntegerValue));
                        if (updateGroup != null) name = updateGroup["LocalizedDisplayName"].StringValue;
                    }
                    if (name == null)
                    {
                        var single = singleUpdates.FirstOrDefault(x => string.Equals(x.Properties["AssignmentUniqueID"].StringValue, id, StringComparison.OrdinalIgnoreCase));
                        if (single != null) name = single["AssignmentName"].StringValue;
                    }
                    // A deployment the client still has a policy for but the site doesn't (deleted since) is shown by its ID.
                    data.Rows.Add(new ListViewItem()
                    {
                        Text = name ?? id + " (not on the site)",
                        SubItems = {
                            ((bool)item.Properties["IsCompliant"].Value ? "Compliant" : "Non-Compliant")
                        }
                    });
                }

                // A client that has never scanned has neither of these yet. These overloads return null when nothing
                // matches; the (host, namespace, class) one throws "Unexpected WMI query failure" instead.
                ManagementObject lastscan = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, @"ccm\scanagent"), "SELECT * FROM CCM_ScanUpdateSourceHistory");
                data.LastScan = lastscan?["LastCompletionTime"] != null
                    ? ManagementDateTimeConverter.ToDateTime(lastscan["LastCompletionTime"].ToString()).ToString("g")
                    : "No scan yet";

                ManagementObject scansource = Utility.GetFirstWMIInstance(Utility.GetWMIScope(host, @"ccm\SoftwareUpdates\WUAhandler"), "SELECT * FROM CCM_UpdateSource");
                data.CabSource = scansource?["ContentLocation"]?.ToString() ?? string.Empty;
                data.CabVersion = scansource?["ContentVersion"]?.ToString() ?? string.Empty;

                e.Result = data;
            }
            catch (ManagementException ex)
            {
                // Shown by RunWorkerCompleted; a message box from this background thread would have no owner.
                throw new InvalidOperationException("An error occurred while querying for WMI data: " + ex.Message, ex);
            }
            catch (UnauthorizedAccessException unauthorizedErr)
            {
                throw new InvalidOperationException("Connection error (user name or password might be incorrect): " + unauthorizedErr.Message, unauthorizedErr);
            }
            catch (Exception ex)
            {
                throw new InvalidOperationException(string.Format("{0}: {1}", ex.GetType().Name, ex.Message));
            }
        }

        private void InfoWorker_RunWorkerCompleted(object sender, RunWorkerCompletedEventArgs e)
        {
            try
            {
                if (e.Error != null)
                    SccmExceptionDialog.ShowDialog(this, e.Error, "Error");
                else if (e.Result is ComplianceData data)
                {
                    listViewSoftwareUpdates.Items.AddRange(data.Rows.ToArray());
                    labelLastScan.Text = data.LastScan;
                    labelCABSource.Text = data.CabSource;
                    labelCABVersion.Text = data.CabVersion;
                }
            }
            finally
            {
                if (sender as BackgroundWorker == backgroundWorker)
                {
                    backgroundWorker.Dispose();
                    backgroundWorker = null;
                    UseWaitCursor = false;
                    listViewSoftwareUpdates.IsLoading = false;
                    sorting.Apply();
                    listViewSoftwareUpdates.UpdateColumnWidth(columnHeaderAssignment);
                    buttonSURefresh.Enabled = true;
                }
            }
        }

        private void ListView_CopyKeyEvent(object sender, EventArgs e)
        {
            Utility.CopyToClipboard((ListView)sender);
        }
    }
}
