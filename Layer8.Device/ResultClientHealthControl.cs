using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.DialogFramework;
using System;
using System.ComponentModel;
using System.Drawing;
using System.Windows.Forms;
using System.Net;
using System.Management;
using System.IO;
using System.Xml.Linq;
using System.Collections.Generic;
using System.Linq;
using System.Globalization;

namespace Layer8.Device.PropertiesDialog
{
    public partial class ResultClientHealthControl : SmsPageControl
    {
        private BackgroundWorker backgroundWorker;

        private readonly ListSorting sorting;


        public ResultClientHealthControl(SmsPageData pageData)
          : base(pageData)
        {
            InitializeComponent();

            buttonRefresh.Image = new Icon(Properties.Resources.reload, new Size(16, 16)).ToBitmap();
            buttonEval.Image = new Icon(Properties.Resources.activate, new Size(16, 16)).ToBitmap();

            Title = "Client Health";
            // Sorts numbers by value and names the way Explorer does, not by the console's text sort (issue #3).
            sorting = new ListSorting(listViewClientHealth);
        }

        public override void InitializePageControl()
        {
            base.InitializePageControl();

            if(!PropertyManager["IsClient"].BooleanValue)
            {
                buttonRefresh.Enabled = false;
            }

            Initialized = true;
        }

        private void ButtonSURefresh_Click(object sender, EventArgs e)
        {
            listViewClientHealth.IsLoading = true;
            listViewClientHealth.UpdateColumnWidth(columnHeaderDescription);
            listViewClientHealth.Items.Clear();
            
            backgroundWorker = new BackgroundWorker();
            backgroundWorker.DoWork += new DoWorkEventHandler(InfoWorker_DoWork);
            backgroundWorker.RunWorkerCompleted += new RunWorkerCompletedEventHandler(InfoWorker_RunWorkerCompleted);
            backgroundWorker.WorkerSupportsCancellation = false;
            backgroundWorker.WorkerReportsProgress = false;
            buttonRefresh.Enabled = false;
            UseWaitCursor = true;
            backgroundWorker.RunWorkerAsync();
        }

        private void InfoWorker_DoWork(object sender, DoWorkEventArgs e)
        {
            CredentialCache netCache = new CredentialCache();

            try
            {
                netCache.Add(new Uri(string.Format(@"\\{0}", Utility.ComputerName(PropertyManager["Name"].StringValue))), "Digest", CredentialCache.DefaultNetworkCredentials);

                string clientHealthFile = string.Format(@"\\{0}\admin$\CCM\CcmEvalReport.xml", Utility.ComputerName(PropertyManager["Name"].StringValue));

                // Read on this background thread; RunWorkerCompleted fills the tab on the UI thread.
                List<ListViewItem> rows = new List<ListViewItem>();
                string lastEvaluation;
                if (File.Exists(clientHealthFile))
                {
                    // The device writes this file, so it's read without DTDs.
                    XElement clientHealth = Utility.LoadXml(clientHealthFile);
                    XNamespace ns = clientHealth.GetDefaultNamespace();

                    foreach (XElement node in clientHealth.Descendants(ns + "HealthCheck"))
                    {
                        rows.Add(new ListViewItem()
                        {
                            Text = (string)node.Attribute("Description") ?? "(no description)",
                            SubItems = { node.Value }
                        });
                    }

                    XElement summary = clientHealth.Descendants(ns + "Summary").FirstOrDefault();
                    string evaluationTime = (string)summary?.Attribute("EvaluationTime");
                    lastEvaluation = DateTime.TryParse(evaluationTime, out DateTime time)
                        ? time.ToString(CultureInfo.CurrentUICulture.DateTimeFormat)
                        : "Not in CcmEvalReport.xml";
                }
                else
                {
                    lastEvaluation = "CcmEvalReport.xml has not been generated";
                }
                e.Result = Tuple.Create(rows, lastEvaluation);
            }
            catch (Exception ex)
            {
                throw new InvalidOperationException(string.Format("{0}: {1}", ex.GetType().Name, ex.Message));
            }
            finally
            {
                if (Utility.IsComputerName(PropertyManager["Name"].StringValue))
                    netCache.Remove(new Uri(string.Format(@"\\{0}", PropertyManager["Name"].StringValue)), "Digest");
            }
        }

        private void InfoWorker_RunWorkerCompleted(object sender, RunWorkerCompletedEventArgs e)
        {
            try
            {
                if (e.Error != null)
                    SccmExceptionDialog.ShowDialog(this, e.Error, "Error");
                else if (e.Result is Tuple<List<ListViewItem>, string> health)
                {
                    listViewClientHealth.Items.AddRange(health.Item1.ToArray());
                    labelLastScan.Text = health.Item2;
                }
            }
            finally
            {
                if (sender as BackgroundWorker == backgroundWorker)
                {
                    backgroundWorker.Dispose();
                    backgroundWorker = null;
                    UseWaitCursor = false;
                    listViewClientHealth.IsLoading = false;
                    sorting.Apply();
                    listViewClientHealth.UpdateColumnWidth(columnHeaderDescription);
                    buttonRefresh.Enabled = true;
                }
            }
        }

        private void ButtonEval_Click(object sender, EventArgs e)
        {
            buttonEval.Enabled = false;
            UseWaitCursor = true;

            try
            {
                // The same path as the menu's Run Client Health Check: the checked name, an encrypted WMI connection
                // with a timeout, the device's own Windows folder, hidden, and Win32_Process.Create's answer checked.
                string result = ClientActions.StartHealthCheck(PropertyManager["Name"].StringValue);
                MessageBox.Show(this, result, "Client Health", MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
            catch (Exception ex) when (ex is ManagementException || ex is UnauthorizedAccessException || ex is System.Runtime.InteropServices.COMException ||
                                       ex is ArgumentException || ex is InvalidOperationException || ex is FileNotFoundException)
            {
                MessageBox.Show(this, "Couldn't start the health check: " + ex.Message, "Client Health", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            finally
            {
                UseWaitCursor = false;
                buttonEval.Enabled = true;
            }
        }

        private void ListView_CopyKeyEvent(object sender, EventArgs e)
        {
            Utility.CopyToClipboard((ListView)sender);
        }
    }
}
