using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.DialogFramework;
using Microsoft.ConfigurationManagement.AdminConsole.WizardFramework;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.IO;
using System.Security.AccessControl;
using System.Text;
using System.Windows.Forms;


namespace Layer8.DriverManager
{
    public partial class LegacyPackageGeneralPage : SmsPageControl
    {
        private BackgroundWorker progressWorker;
        private ProgressInformationDialog progressInformationDialog;
        private readonly ModifyRegistry registry = new ModifyRegistry();
        private bool valiadated = false;

        public LegacyPackageGeneralPage(SmsPageData pageData)
            : base(pageData)
        {
            FormTitle = "Driver Legacy Package Manager";
            Title = "General";
            Headline = "Information";

            InitializeComponent();

            pageData.ProgressBarStyle = ProgressBarStyle.Continuous;
        }

        public override void InitializePageControl()
        {
            base.InitializePageControl();

            labelInformation.Text = string.Format("Welcome to the Driver Legacy Package Import tool.\r\n\r\nThis tool gives you a quick way to work with your drivers as no ConfigMgr skill are required. Just create your driver structure and manage all drivers on a storage level.\r\n\r\nThe tool will import your drivers and create packages from {0}.", registry.ReadString("DriverSourceFolder"));

            Initialized = true;

            buttonOptions.Image = new Icon(Properties.Resources.options, new Size(16, 16)).ToBitmap();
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

            progressInformationDialog = new ProgressInformationDialog
            {
                Title = "Processing Driver Source Folder",
                Height = 130,
                ProgressBarStyle = ProgressBarStyle.Continuous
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
                return false;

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

            bool flag = true;
            StringBuilder sb = new StringBuilder();

            if (string.IsNullOrEmpty(registry.ReadString("DriverSourceFolder")))
            {
                flag = false;
                sb.AppendLine("No driver source path specified!");
            }
            else if (!Utility.CheckFolderPermissions(registry.ReadString("DriverSourceFolder"), FileSystemRights.Modify))
            {
                flag = false;
                sb.AppendLine("Access denied to driver source folder");
            }

            if (string.IsNullOrEmpty(registry.ReadString("LegacyPackageFolder")))
            {
                flag = false;
                sb.AppendLine("No legacy package path specified!");
            }
            else if (!Utility.CheckFolderPermissions(registry.ReadString("LegacyPackageFolder"), FileSystemRights.Modify))
            {
                flag = false;
                sb.AppendLine("Access denied to legacy package folder");
            }
            else if (Layer8.DriverManager.Package.FoldersOverlap(registry.ReadString("DriverSourceFolder"), registry.ReadString("LegacyPackageFolder")))
            {
                // Each package's folder is emptied before the copy: in the same folder, that deletes the driver source.
                flag = false;
                sb.AppendLine("The legacy package folder overlaps the driver source folder");
            }

            AllowNext(flag);

            labelOptions.Text = sb.ToString();
        }

        private void ProgressWorker_DoWork(object sender, DoWorkEventArgs e)
        {
            e.Result = ProcessSource((BackgroundWorker)sender);
        }

        private void ProgressWorker_ProgressChanged(object sender, ProgressChangedEventArgs e)
        {
            progressInformationDialog.UpdateProgressText(e.UserState as string);
            progressInformationDialog.UpdateProgressValue(e.ProgressPercentage);
        }

        private void ProgressWorker_RunWorkerCompleted(object sender, RunWorkerCompletedEventArgs e)
        {
            // Read e.Result only when the work succeeded: after an error it throws, which used to leave the progress
            // dialog open and the wizard stuck with no message. Now the error is logged and shown below.
            bool succeeded = e.Error == null && !e.Cancelled && e.Result is bool workResult && workResult;
            if (e.Error != null)
            {
                Layer8.Layer8Log.GetLogger(GetType()).Error("Reading the legacy package source folder failed", e.Error);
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

        private bool ProcessSource(BackgroundWorker progressWorker)
        {
            bool flag;

            List<LegacyPackage> packages = new List<LegacyPackage>();

            string sourceDirectory = registry.ReadString("DriverSourceFolder");
            UserData["sourceDirectory"] = sourceDirectory;
            string legacyDirectory = registry.ReadString("LegacyPackageFolder");

            progressWorker.ReportProgress(0, "Validating source folder");

            if (registry.ReadBool("LegacyFolderStructure"))
            {
                string[] subdirectoryEntries = Directory.GetDirectories(sourceDirectory, "*", SearchOption.TopDirectoryOnly);
                int totalVendors = subdirectoryEntries.Length;
                int num = 0;
                foreach (string vendorDirectory in subdirectoryEntries)
                {
                    string name = new DirectoryInfo(vendorDirectory).Name;
                    int start = 100 / totalVendors * num;
                    progressWorker.ReportProgress(start, string.Format("Processing Driver Source for Vendor: {0}", name));
                    // create vendor object
                    Vendor vendor = new Vendor(progressWorker, ConnectionManager, vendorDirectory)
                    {
                        ProgressStart = start,
                        TotalVendors = totalVendors
                    };
                    // get driver packages for vendor
                    if (vendor.GetLegacyPackages(progressInformationDialog))
                    {
                        foreach (LegacyPackage package in vendor.LegacyPackages)
                        {
                            packages.Add(package);
                        }
                    }
                    ++num;

                    if (progressInformationDialog.ReceivedRequestToClose)
                        return false;
                }

                flag = true;
            }
            else
            {
                string[] subdirectoryEntries = Directory.GetDirectories(sourceDirectory, "*", SearchOption.TopDirectoryOnly);
                int totalPackges = subdirectoryEntries.Length;
                int num = 0;
                foreach (string packageDirectory in subdirectoryEntries)
                {
                    string packageName = new DirectoryInfo(packageDirectory).Name;
                    int start = 100 / totalPackges * num;
                    progressWorker.ReportProgress(start, string.Format("Processing Driver Source: {0}", packageName));
                    // create vendor object
                    string vendor = packageName.Split(new[] { '-' }, 2)[0];
                    string targetDirectory = Path.Combine(legacyDirectory, packageName);

                    LegacyPackage package = new LegacyPackage(ConnectionManager, packageName, packageDirectory, targetDirectory)
                    {
                        Vendor = vendor
                    };

                    packages.Add(package);

                    ++num;

                    if (progressInformationDialog.ReceivedRequestToClose)
                        return false;
                }
                flag = true;
            }

            UserData["LegacyPackages"] = packages;

            progressWorker.ReportProgress(100, "Done");

            return flag;
        }

        private void ButtonOptions_Click(object sender, EventArgs e)
        {
            ShowDialog("Layer8Options", PropertyManager);

            OnActivated();
        }
    }
}
