using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.DialogFramework;
using Microsoft.ConfigurationManagement.AdminConsole.WizardFramework;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Security.AccessControl;
using System.Text;
using System.Windows.Forms;
using System.Xml.Linq;

namespace Layer8.DriverManager
{
    public partial class HPDriverPackGeneralPage : SmsPageControl
    {
        private BackgroundWorker progressWorker;
        private ProgressInformationDialog progressInformationDialog;
        private readonly ModifyRegistry registry = new ModifyRegistry();
        private bool valiadated = false;
        private bool downloadedCatalog = false;
        private bool processedCatalog = false;

        public HPDriverPackGeneralPage(SmsPageData pageData)
            : base(pageData)
        {
            FormTitle = "HP Driver Pack";
            Title = "General";
            Headline = "Select OS and Architecture to narrow down selections";

            InitializeComponent();

            pageData.ProgressBarStyle = ProgressBarStyle.Continuous;
        }

        public override void InitializePageControl()
        {
            base.InitializePageControl();
            Initialized = true;

            labelInformation.Text = "Welcome to the HP Driver Pack Download tool.\r\n\r\nThis tool gives you a quick way to download HP ConfigMgr Driver Packages.\r\n\r\nSelect the required Operating System and Architecture and the next page will show you available downloads for your models. ";

            buttonOptions.Image = new Icon(Properties.Resources.options, new Size(16, 16)).ToBitmap();
            comboBoxOS.SelectedIndex = 0;
        }

        protected override void ApplyChanges()
        {
            base.ApplyChanges();
        }

        public override void PostApply(BackgroundWorker worker, DoWorkEventArgs e)
        {
            base.PostApply(worker, e);
        }

        public override void OnAddSummary(SummaryRequestHandler handler)
        {
            base.OnAddSummary(handler);
        }

        public override bool OnNavigating(NavigationType navigationType)
        {
            // The left pane's page links and the Summary button move on even while Next is greyed out, past this page's
            // checks (found November 29). Refuse here too, whichever way the wizard is asked to move.
            if (!nextAllowed) return false;
            if (navigationType != NavigationType.Forward || valiadated)
            {
                return base.OnNavigating(navigationType);
            }

            return base.OnNavigating(navigationType);
        }

        /// <summary>Whether this page's checks passed: Next's state, kept so OnNavigating can refuse what Next would.</summary>
        private bool nextAllowed;

        private void AllowNext(bool allowed)
        {
            nextAllowed = allowed;
            ((SmsWizardPage)Parent).WizardForm.EnableButton(ButtonType.Next, allowed);
        }

        public override void OnActivated()
        {
            base.OnActivated();

            bool flag;
            StringBuilder sb = new StringBuilder();

            if (string.IsNullOrEmpty(registry.ReadString("HPCatalogURI")))
            {
                flag = false;
                comboBoxOS.Enabled = false;
                sb.AppendLine("No HP Catalog URL specified!");
            }
            // check if we already process the catalog xml, then enabled the wizard
            else if (processedCatalog)
            {
                flag = true;
                comboBoxOS.Enabled = true;
            }
            // check if we already have the file and its not older than 1 hour
            else if (!string.IsNullOrEmpty(registry.ReadString("HPCatalogDownloadTime")))
            {
                flag = false;
                comboBoxOS.Enabled = true;

                string cabFile = Path.Combine(Path.GetTempPath(), "HPClientDriverPackCatalog.cab");

                DateTime date1 = DateTime.Now;
                DateTime date2 = Utility.ParseSavedTime(registry.ReadString("HPCatalogDownloadTime")).AddHours(1);
                int result = DateTime.Compare(date1, date2);

                if (File.Exists(cabFile) && result < 0)
                {
                    downloadedCatalog = true;
                    if (processedCatalog = ProcessCatalog())
                    {
                        flag = true;
                    }
                }
                else if (File.Exists(cabFile))
                { 
                    long fileSize = new FileInfo(cabFile).Length;
                    long webSize = Utility.GetFileSize(registry.ReadString("HPCatalogURI"));

                    if (fileSize == webSize)
                    {
                        downloadedCatalog = true;
                        registry.Write("HPCatalogDownloadTime", DateTime.Now.ToString("o", System.Globalization.CultureInfo.InvariantCulture));

                        if (processedCatalog = ProcessCatalog())
                        {
                            flag = true;
                        }
                    }
                }
            }
            else
            {
                flag = false;
                comboBoxOS.Enabled = true;
            }

            if (string.IsNullOrEmpty(registry.ReadString("DriverSourceFolder")))
            {
                flag = false;
                sb.AppendLine("No driver source structure specified!");
            }
            else if (!Utility.CheckFolderPermissions(registry.ReadString("DriverSourceFolder"), FileSystemRights.Modify))
            {
                flag = false;
                sb.AppendLine("Access denied to source folder");
            }

            if (string.IsNullOrEmpty(registry.ReadString("TempDownloadPath")))
            {
                flag = false;
                sb.AppendLine("No temporary download folder specified!");
            }

            // enabled disable wizard next button
            AllowNext(flag);
            labelOptions.Text = sb.ToString();
        }

        public override bool OnDeactivate()
        {
            UserData["OS"] = comboBoxOS.Text;

            return base.OnDeactivate();
        }

        private void ProgressWorker_DoWork(object sender, DoWorkEventArgs e)
        {
            e.Result = DownloadCatalog((BackgroundWorker)sender);
        }

        private void ProgressWorker_ProgressChanged(object sender, ProgressChangedEventArgs e)
        {
            progressInformationDialog.UpdateProgressText(e.UserState as string);
        }

        private void ProgressWorker_RunWorkerCompleted(object sender, RunWorkerCompletedEventArgs e)
        {
            // Read e.Result only when the work succeeded: after an error it throws, which used to leave the progress
            // dialog open and the wizard stuck with no message. Now the error is logged and shown below.
            bool succeeded = e.Error == null && !e.Cancelled && e.Result is bool workResult && workResult;
            if (e.Error != null)
            {
                Layer8.Layer8Log.GetLogger(GetType()).Error("Downloading the HP driver pack catalog failed", e.Error);
            }
            progressInformationDialog.Result = succeeded;
            valiadated = succeeded;
            progressInformationDialog.UpdateProgressValue(100);
            progressInformationDialog.CloseDialog();

            try
            {
                if (e.Error != null)
                {
                    using (SccmExceptionDialog sccmExceptionDialog = new SccmExceptionDialog(e.Error))
                    {
                        sccmExceptionDialog.ShowDialog();
                    }
                }
            }
            finally
            {
                if (sender as BackgroundWorker == progressWorker)
                {
                    progressWorker.Dispose();
                    progressWorker = null;
                    UseWaitCursor = false;
                }
            }
        }

        private bool DownloadCatalog(BackgroundWorker progressWorker)
        {
            progressWorker.ReportProgress(0, "Downloading HPClientDriverPackCatalog.cab...");

            if (downloadedCatalog == false)
            {
                Uri HPXMLCabinetSource = new Uri(registry.ReadString("HPCatalogURI"));
                string tempFile = Path.Combine(Path.GetTempPath(), "HPClientDriverPackCatalog.cab");

                Layer8.Layer8Log.GetLogger(GetType()).InfoFormat("Downloading the HP catalog from {0}", HPXMLCabinetSource);
                using (WebClient client = new WebClient())
                {
                    client.DownloadFile(HPXMLCabinetSource, tempFile);
                }
                Layer8.Layer8Log.GetLogger(GetType()).InfoFormat("Downloaded the HP catalog ({0})", Utility.FormatBytes(new FileInfo(tempFile).Length));

                downloadedCatalog = true;

                registry.Write("HPCatalogDownloadTime", DateTime.Now.ToString("o", System.Globalization.CultureInfo.InvariantCulture));
            }

            progressWorker.ReportProgress(100, "Done");

            return true;
        }

        private void ButtonOptions_Click(object sender, EventArgs e)
        {
            ShowDialog("Layer8Options", PropertyManager);

            OnActivated();
        }

        private void ComboBoxOS_Click(object sender, EventArgs e)
        {
            if (!(sender as ComboBox).Enabled)
                return;

            if (downloadedCatalog == false)
            {
                (sender as ComboBox).Enabled = false;

                progressInformationDialog = new ProgressInformationDialog
                {
                    Title = "Downloading Catalog",
                };

                progressWorker = new BackgroundWorker();
                progressWorker.DoWork += new DoWorkEventHandler(ProgressWorker_DoWork);
                progressWorker.ProgressChanged += new ProgressChangedEventHandler(ProgressWorker_ProgressChanged);
                progressWorker.RunWorkerCompleted += new RunWorkerCompletedEventHandler(ProgressWorker_RunWorkerCompleted);
                progressWorker.WorkerReportsProgress = true;
                UseWaitCursor = true;
                progressWorker.RunWorkerAsync();

                progressInformationDialog.ShowDialog(this);
                if (!progressInformationDialog.Result)
                {
                    return;
                }
            }

            if (processedCatalog == false)
            {
                processedCatalog = ProcessCatalog();

                OnActivated();
            }
        }
        private bool ProcessCatalog()
        {
            string tempFile = Path.Combine(Path.GetTempPath(), "HPClientDriverPackCatalog.cab");
            string[] catalogFiles;
            try
            {
                // The packs come from the catalog: only HP's.
                catalogFiles = Authenticode.ExtractSignedCab(tempFile, Path.Combine(Path.GetTempPath(), "Layer8", "HPClientDriverPackCatalog"), Authenticode.HPSigner, "HP");
            }
            catch (InvalidOperationException ex)
            {
                // Download it again next time rather than use this copy.
                Authenticode.Discard(tempFile);
                downloadedCatalog = false;
                Layer8.Layer8Log.GetLogger(GetType()).Warn("HP's catalog wasn't used: " + ex.Message);
                MessageBox.Show(this, ex.Message + "\r\n\r\nClick the Windows version box to download it again.", "HP Driver Packs", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return false;
            }
            foreach (string catalogFile in catalogFiles)
            {
                using (Stream stream = File.OpenRead(catalogFile))
                {
                    XElement catalog = Utility.LoadXml(stream);

                    comboBoxOS.Items.Clear();

                    List<XElement> nodeList = catalog.Element("HPClientDriverPackCatalog").Element("OSList").Elements("OS").ToList();
                    foreach (XElement node in nodeList)
                    {
                        string os = node.Element("Name").Value;

                        comboBoxOS.Items.Add(os);
                        comboBoxOS.SelectedIndex = 0;
                    }
                }
            }

            return true;
        }
    }
}
