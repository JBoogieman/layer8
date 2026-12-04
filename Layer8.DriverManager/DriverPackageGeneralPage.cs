using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.DialogFramework;
using Microsoft.ConfigurationManagement.AdminConsole.WizardFramework;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Security.AccessControl;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

namespace Layer8.DriverManager
{
    public partial class DriverPackageGeneralPage : SmsPageControl
    {
        private BackgroundWorker progressWorker;
        private ProgressInformationDialog progressInformationDialog;
        private readonly ModifyRegistry registry = new ModifyRegistry();
        private bool valiadated = false;

        public DriverPackageGeneralPage(SmsPageData pageData)
            : base(pageData)
        {
            FormTitle = "Driver Package Manager";
            Title = "General";
            Headline = "Information";

            InitializeComponent();

            pageData.ProgressBarStyle = ProgressBarStyle.Continuous;
        }

        public override void InitializePageControl()
        {
            base.InitializePageControl();

            ShowSourceFolder();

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
                Title = "Processing Driver Packages",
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

            if (string.IsNullOrEmpty(registry.ReadString("DriverPackageFolder")))
            {
                flag = false;
                sb.AppendLine("No driver package path specified!");
            }
            else if (!Utility.CheckFolderPermissions(registry.ReadString("DriverPackageFolder"), FileSystemRights.Modify))
            {
                flag = false;
                sb.AppendLine("Access denied to driver package folder");
            }

            // ConfigMgr reads the drivers and writes the packages as the SMS provider's computer account, not as you, so
            // an admin share (\\server\C$) only works if that account is an administrator on that computer. A warning,
            // not a stop: some sites do make it one.
            string adminShare = new[] { registry.ReadString("DriverSourceFolder"), registry.ReadString("DriverPackageFolder") }
                .FirstOrDefault(IsAdminShare);
            if (adminShare != null)
            {
                sb.AppendLine(string.Format(
                    "{0} is an admin share. ConfigMgr uses these folders as the site server's computer account, not as you, " +
                    "so the import fails unless that account is an administrator there. A normal share where it has Full Control works everywhere.",
                    adminShare));
            }

            AllowNext(flag);

            // Options may have just changed the folder.
            ShowSourceFolder();
            labelOptions.MaximumSize = new Size(Math.Max(150, ClientSize.Width - labelOptions.Left - 18), 0);
            labelOptions.Text = sb.ToString();
        }

        private void ShowSourceFolder()
        {
            labelInformation.Text = string.Format("Welcome to the Driver Package Manager Import tool.\r\n\r\nThis tool gives you a quick way to work with your driver packages as no ConfigMgr skill are required. Just create your driver structure and manage all drivers and packages on a storage level.\r\n\r\nThe tool will import your driver packages from {0}.", registry.ReadString("DriverSourceFolder"));
        }

        /// <summary>True for a path on an admin share, such as \\server\C$\Drivers.</summary>
        internal static bool IsAdminShare(string path)
        {
            return !string.IsNullOrEmpty(path) && Regex.IsMatch(path, @"^\\\\[^\\]+\\[A-Za-z]\$(\\|$)");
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
                Layer8.Layer8Log.GetLogger(GetType()).Error("Reading the driver source folder failed", e.Error);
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

            List<DriverPackage> driverPackages = new List<DriverPackage>();

            string sourceDirectory = registry.ReadString("DriverSourceFolder");
            UserData["sourceDirectory"] = sourceDirectory;
            string packageDirectory = registry.ReadString("DriverPackageFolder");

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
                    progressWorker.ReportProgress(start, string.Format("Processing Driver Packages for Vendor: {0}", name));
                    // create vendor object
                    Vendor vendor = new Vendor(progressWorker, ConnectionManager, vendorDirectory)
                    {
                        ProgressStart = start,
                        TotalVendors = totalVendors
                    };
                    // get driver packages for vendor
                    if (vendor.GetDriverPackages(progressInformationDialog))
                    {
                        foreach (DriverPackage package in vendor.DriverPackages)
                        {
                            driverPackages.Add(package);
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
                int totalDriverPackges = subdirectoryEntries.Length;
                int num = 0;
                foreach (string driverPackageDirectory in subdirectoryEntries)
                {
                    string driverPackageName = new DirectoryInfo(driverPackageDirectory).Name;
                    int start = 100 / totalDriverPackges * num;
                    progressWorker.ReportProgress(start, string.Format("Processing Driver Packages: {0}", driverPackageName));
                    // create vendor object

                    string vendor = driverPackageName.Split(new[] { '-' }, 2)[0];
                    string targetDirectory = Path.Combine(packageDirectory, driverPackageName);

                    DriverPackage package = new DriverPackage(ConnectionManager, driverPackageName, driverPackageDirectory, targetDirectory)
                    {
                        Vendor = vendor
                    };

                    driverPackages.Add(package);

                    ++num;

                    if (progressInformationDialog.ReceivedRequestToClose)
                        return false;
                }
                flag = true;
            }

            UserData["DriverPackages"] = driverPackages;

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
