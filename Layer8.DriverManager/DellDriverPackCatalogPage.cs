using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Threading;
using System.Windows.Forms;
using System.Xml.Linq;

namespace Layer8.DriverManager
{
    public partial class DellDriverPackCatalogPage : SmsPageControl
    {
        #region Private
        private BackgroundWorker backgroundWorker;
        private readonly ModifyRegistry registry = new ModifyRegistry();
        private XElement catalog;
        private WebClient webClient;
        private readonly Queue<KeyValuePair<DellDriverPackage, Uri>> _downloadUrls = new Queue<KeyValuePair<DellDriverPackage, Uri>>();
        private bool queueFinished = false;
        private readonly Queue<KeyValuePair<DellDriverPackage, string>> _extractFiles = new Queue<KeyValuePair<DellDriverPackage, string>>();
        private bool extractQueueFinished = false;
        private readonly Dictionary<string, string> error = new Dictionary<string, string>();
        private readonly List<string> successful = new List<string>();
        private readonly DriverPackDownloads downloads = new DriverPackDownloads();
        private int totalPacks;
        private int downloadedPacks = 0;
        private int extractedPacks;
        private string currentDownloadFileName;
        private string currentModel;
        private DellDriverPackage currentPackage;
        private string os;
        private string structure;
        private string tempFolderPath;
        private string sourceFolderPath;
        #endregion

        public DellDriverPackCatalogPage(SmsPageData pageData)
            : base(pageData)
        {
            Title = "Select Driver Pack";
            Headline = "Select driver pack to download";

            InitializeComponent();
        }

        public override void InitializePageControl()
        {
            base.InitializePageControl();

            ControlsInspector.AddControl(dataGridViewDriverPackages, new ControlDataStateEvaluator(ValidateSelectedPack), "Select driver pack to download");
            dataGridViewDriverPackages.SelectionMode = DataGridViewSelectionMode.FullRowSelect;

            Initialized = false;
        }

        protected override void ApplyChanges()
        {
            base.ApplyChanges();
        }

        public override void PostApply(BackgroundWorker worker, DoWorkEventArgs e)
        {
            try
            {
                backgroundWorker = worker;

                worker.ReportProgress(0, "Queuing the driver pack downloads...");

                List<DellDriverPackage> packages = (List<DellDriverPackage>)UserData["DriverPackItems"];

                foreach (DellDriverPackage package in packages)
                {
                    // Refused before the download, not after it: a pack is 0.5 to 3 GB, not worth fetching to throw away.
                    if (package.Unsupported != null)
                    {
                        error[package.Model] = package.Unsupported;
                        Layer8.Layer8Log.GetLogger(GetType()).Warn("Dell driver pack " + package.Model + ": " + package.Unsupported);
                        continue;
                    }

                    // Dell serves driver packs over https.
                    Uri uri = new Uri(string.Format("https://{0}/{1}", UserData["baseLocation"], package.Url));

                    _downloadUrls.Enqueue(new KeyValuePair<DellDriverPackage, Uri>(package, uri));
                }
                totalPacks = _downloadUrls.Count;

                // DownloadFiles does nothing with an empty queue, so with every pack refused nothing would end the wait.
                if (_downloadUrls.Count == 0) queueFinished = true;
                else DownloadFiles();

                do // wait for all the download to finish
                {
                    Thread.Sleep(1000);
                } while (queueFinished == false);

                worker.ReportProgress(50, "Unpacking the driver packs...");

                ExtractFiles();

                do // wait for all the extractions to finish
                {
                    Thread.Sleep(500);
                } while (extractQueueFinished == false);

                // Only now: several models can share one download.
                downloads.DeleteImported(tempFolderPath);

                PrepareCompletion(successful, error);
                base.PostApply(worker, e);
            }
            catch (Exception ex)
            {
                PrepareError(ex.Message);
                throw;
            }
        }

        public override void OnAddSummary(SummaryRequestHandler handler)
        {
            base.OnAddSummary(handler);

            List<DellDriverPackage> list = new List<DellDriverPackage>();
            foreach (DataGridViewRow dataGridViewRow in dataGridViewDriverPackages.Rows)
            {
                if (Convert.ToBoolean(dataGridViewRow.Cells[columnSelected.Name].Value) == true)
                {
                    if (dataGridViewRow.Tag is DellDriverPackage pack)
                    {
                        list.Add(pack);
                    }
                }
            }
            UserData["DriverPackItems"] = list;

            AddAction("GeneralDescription", string.Format("The following driver pack(s) will be imported ({0}):", list.Count));
            AddAction("DriverPackInformation", string.Empty);

            foreach (DellDriverPackage package in list)
            {
                AddActionDetailMessage("DriverPackInformation", package.Name);
            }
        }

        private void PrepareCompletion(List<string> successful, Dictionary<string, string> error)
        {
            RemoveAllSummary();

            if (successful.Count > 0)
            {
                AddAction("GeneralDescription", string.Format("The following driver pack(s) was imported ({0}):", successful.Count));
                UpdateActionStatus("GeneralDescription", SmsSummaryAction.ActionStatus.CompleteWithSuccess);
                AddAction("DriverPackInformation", string.Empty);
                foreach (string message in successful)
                    AddActionDetailMessage("DriverPackInformation", message);

                AddAction("EmptyLine", string.Empty);
            }

            if (error.Count > 0)
            {
                AddAction("ErrorDescription", string.Format("The following driver pack(s) failed to import ({0}):", error.Count));
                UpdateActionStatus("ErrorDescription", SmsSummaryAction.ActionStatus.CompleteWithErrors);
                AddAction("ErrorInformation", string.Empty);
                foreach (KeyValuePair<string, string> item in error)
                {
                    AddActionDetailMessage("ErrorInformation", string.Format("{0}:\n - {1}", item.Key, item.Value));
                }
            }
        }

        private void PrepareError(string errorMessage)
        {
            RemoveAllSummary();
            AddAction("ErrorInfo", errorMessage);
            UpdateActionStatus("ErrorInfo", SmsSummaryAction.ActionStatus.CompleteWithErrors);
        }

        private void RemoveAllSummary()
        {
            foreach (string id in Enumerable.ToList(Enumerable.Select(GetSummaryItems(), i => i.Id)))
                RemoveItem(id);
        }

        public override void OnActivated()
        {
            base.OnActivated();

            os = string.Format("Win{0}-{1}", UserData["OS"].ToString().Split(' ')[1].Replace(".", ""), UserData["Architecture"].ToString());

            structure = registry.ReadString("LegacyFolderStructure");
            sourceFolderPath = registry.ReadString("DriverSourceFolder");
            tempFolderPath = registry.ReadString("TempDownloadPath");

            ProcessCatalog();

            Utility.UpdateDataGridViewColumnsSize(dataGridViewDriverPackages, columnPack);
        }

        public override bool OnDeactivate()
        {
            dataGridViewDriverPackages.EndEdit();
            return base.OnDeactivate();
        }

        private void ProcessCatalog()
        {
            dataGridViewDriverPackages.Rows.Clear();

            bool known = false;
            string prefix = string.IsNullOrEmpty(registry.ReadString("DellFolderPrefix")) ? "Dell" : registry.ReadString("DellFolderPrefix");

            string tempFile = Path.Combine(Path.GetTempPath(), "DriverPackCatalog.cab");
            string[] catalogFiles;
            try
            {
                // The packs, and the hash each one is checked against, come from the catalog: only Dell's.
                catalogFiles = Authenticode.ExtractSignedCab(tempFile, Path.Combine(Path.GetTempPath(), "Layer8", "DellDriverPackCatalog"), Authenticode.DellSigner, "Dell");
            }
            catch (InvalidOperationException ex)
            {
                Authenticode.Discard(tempFile);
                Layer8.Layer8Log.GetLogger(GetType()).Warn("Dell's catalog wasn't used: " + ex.Message);
                MessageBox.Show(this, ex.Message + "\r\n\r\nGo back and Layer8 downloads it again.", "Dell Driver Packs", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            foreach (string catalogFile in catalogFiles)
            {
                using (Stream stream = File.OpenRead(catalogFile))
                {
                    catalog = Utility.LoadXml(stream);
                    XNamespace ns = catalog.GetDefaultNamespace();
                    // Get download base location from DriverPackCatalog.xml 
                    UserData["baseLocation"] = catalog.Attribute("baseLocation").Value;

                    IEnumerable<XElement> nodeList = catalog.Elements(ns + "DriverPackage").Where(
                            x => x.Element(ns + "SupportedOperatingSystems").Elements(ns + "OperatingSystem").Any( 
                                y => y.Attribute("osCode").Value == UserData["OS"].ToString().Replace(" ", string.Empty) &&
                                y.Attribute("osArch").Value == UserData["Architecture"].ToString()
                            )
                        );
                    foreach (XElement node in nodeList)
                    {
                        DellDriverPackage package = new DellDriverPackage(node)
                        {
                            Vendor = prefix
                        };
                        package.GenerateModelFolderName(os, structure);

                        DataGridViewRow dataGridViewRow = new DataGridViewRow();
                        dataGridViewRow.CreateCells(dataGridViewDriverPackages);

                        dataGridViewRow.Cells[0].Value = false;
                        dataGridViewRow.Cells[1].Value = package.Model;
                        dataGridViewRow.Cells[2].Value = package.Version;
                        dataGridViewRow.Cells[3].Value = Utility.FormatBytes(package.Size);

                        dataGridViewRow.Tag = package;
                        dataGridViewDriverPackages.Rows.Add(dataGridViewRow);
                    }
                }
            }

            string query = "SELECT DISTINCT Model FROM SMS_G_System_COMPUTER_SYSTEM WHERE Manufacturer = 'Dell Inc.'";
            List<IResultObject> models = Utility.SearchWMIToList(ConnectionManager, query);

            foreach (IResultObject model in models)
            {
                DataGridViewRow row = dataGridViewDriverPackages.Rows
                    .Cast<DataGridViewRow>()
                    .Where(r => r.Cells[1].Value.ToString().Equals(model["Model"].StringValue, StringComparison.CurrentCultureIgnoreCase))
                    .FirstOrDefault();

                if (row != null)
                {
                    row.Cells[0].Value = true;
                    row.Cells[4].Value = "Model detected";
                    known = true;
                }
            }

            foreach (DataGridViewRow dataGridViewRow in dataGridViewDriverPackages.Rows)
            {
                DellDriverPackage package = (DellDriverPackage)dataGridViewRow.Tag;

                string path = Path.Combine(sourceFolderPath, package.FolderName);

                if (Directory.Exists(path))
                {
                    string[] fileList = Directory.GetFiles(path, "*.version");
                    if (File.Exists(Path.Combine(path, package.VersionFile)))
                    {
                        dataGridViewRow.Cells[0].Value = false;
                        dataGridViewRow.Cells[4].Value = "Downloaded";
                    }
                    else if (fileList.Length > 0)
                    {
                        dataGridViewRow.Cells[0].Value = false;
                        dataGridViewRow.Cells[4].Value = "New version";
                    }
                }
            }

            dataGridViewDriverPackages.Sort(known ? columnStatus : columnPack, known ? ListSortDirection.Descending : ListSortDirection.Ascending);

            Initialized = true;
        }

        private void DownloadFiles()
        {
            if (_downloadUrls.Any())
            {
                KeyValuePair<DellDriverPackage, Uri> data = _downloadUrls.Dequeue();

                DellDriverPackage package = data.Key;
                Uri url = data.Value;

                string filename = Path.GetFileName(url.LocalPath);

                currentDownloadFileName = Path.Combine(registry.ReadString("TempDownloadPath"), filename);
                currentModel = package.Model;
                currentPackage = package;

                // check if file already exists and is the same size as the one that will be downloaded
                if (File.Exists(currentDownloadFileName))
                {
                    long fileSize = new FileInfo(currentDownloadFileName).Length;
                    long webSize = Utility.GetFileSize(url);

                    if (fileSize == webSize)
                    {
                        _extractFiles.Enqueue(new KeyValuePair<DellDriverPackage, string>(package, currentDownloadFileName));

                        CheckDownloadQueueCompleted();

                        return;
                    }
                }

                // ServicePointManager.SecurityProtocol is left as it is: it's process-wide, and the console (.NET 4.7.2)
                // already lets Windows pick TLS 1.2 or 1.3. Set to Tls12 here, it held the whole console to TLS 1.2.
                webClient = new WebClient();
                webClient.DownloadProgressChanged += Client_DownloadProgressChanged;
                webClient.DownloadFileCompleted += Client_DownloadFileCompleted;
                webClient.DownloadFileAsync(url, currentDownloadFileName);

                return;
            }
        }

        private void Client_DownloadProgressChanged(object sender, DownloadProgressChangedEventArgs e)
        {
            // TotalBytesToReceive is -1 when the server sends no length; the division is in doubles, so packs past the
            // first move the bar too.
            double bytesIn = e.BytesReceived;
            double totalBytes = e.TotalBytesToReceive > 0 ? e.TotalBytesToReceive : 1;
            double percentage = Math.Min(100, bytesIn / totalBytes * 100);
            double start = 100.0 / Math.Max(1, totalPacks) * downloadedPacks;
            backgroundWorker.ReportProgress(Convert.ToInt32((start + (percentage / Math.Max(1, totalPacks))) * 0.5),
                string.Format("Downloading: {0} - {1} of {2}", currentModel, Utility.FormatBytes(bytesIn, "0"), Utility.FormatBytes(totalBytes, "0")));
        }

        private void Client_DownloadFileCompleted(object sender, AsyncCompletedEventArgs e)
        {
            try
            {
                if (e.Error != null)
                {
                    error[currentModel] = "Couldn't download the driver pack: " + e.Error.Message;
                    Layer8.Layer8Log.GetLogger(GetType()).Warn("Dell driver pack " + currentModel + ": couldn't download it: " + e.Error.Message);
                }
                else
                {
                    // add the downloaded file into the extraction list
                    _extractFiles.Enqueue(new KeyValuePair<DellDriverPackage, string>(currentPackage, currentDownloadFileName));
                }
            }
            finally
            {
                if (sender as WebClient == webClient)
                {
                    webClient.Dispose();
                    webClient = null;

                    CheckDownloadQueueCompleted();
                }
            }
        }

        private void CheckDownloadQueueCompleted()
        {
            // if queue is still active download next file
            if (_downloadUrls.Count > 0)
            {
                ++downloadedPacks;
                DownloadFiles();
            }
            else
            {
                // all downloads are done, kill of the while loop
                queueFinished = true;
            }
        }

        /// <summary>
        /// Has a Dell .exe pack unpack itself into folder. It runs Dell's own program, so it runs from a copy in a folder
        /// of its own (Authenticode.RunCopy), and only once that copy matches the SHA-256 in Dell's signed catalog and
        /// carries a signature Windows trusts from Dell. It runs as the console does: nothing asks for more rights. It
        /// has to exit 0 and leave drivers (.inf files) behind, or it counts as failed: a partial or empty folder would
        /// be copied in with its .version file and reported as imported.
        /// </summary>
        private static void RunDellExtract(string pack, string catalogHash, string folder)
        {
            // Emptied first: a run that failed halfway left its files here.
            if (Directory.Exists(folder)) Directory.Delete(folder, true);
            Directory.CreateDirectory(folder);

            Stopwatch watch = Stopwatch.StartNew();
            // Dell's biggest packs are 3 GB: an hour is far past any real unpack, and stops a hung one holding the wizard.
            int exitCode = Authenticode.RunCopy(pack, copy =>
            {
                Authenticode.RequireHash(copy, catalogHash, "Dell", required: true);
                Authenticode.RequireSignedBy(copy, Authenticode.DellSigner, "Dell");
            }, DellDriverPackage.ExtractArguments(folder), elevate: false, timeout: TimeSpan.FromHours(1));
            Layer8.Layer8Log.GetLogger(typeof(DellDriverPackCatalogPage)).InfoFormat("Dell pack {0} unpacked into {1}, exit code {2}, in {3:0} s", Path.GetFileName(pack), folder, exitCode, watch.Elapsed.TotalSeconds);
            if (exitCode != 0)
                throw new IOException(string.Format("Dell's pack exited with code {0}, so what it unpacked may be incomplete and isn't used.", exitCode));
            int drivers = Directory.GetFiles(folder, "*.inf", SearchOption.AllDirectories).Length;
            if (drivers == 0)
                throw new IOException(string.Format("Dell's pack (exit code {0}) unpacked no drivers (.inf files) into {1}.", exitCode, folder));
        }

        private void ExtractFiles()
        {
            if (_extractFiles.Any())
            {
                KeyValuePair<DellDriverPackage, string> data = _extractFiles.Dequeue();

                // add model so we can re-use it in functions
                DellDriverPackage package = data.Key;
                currentModel = package.Model;

                backgroundWorker.ReportProgress(ExtractProgress(0), string.Format("Unpacking {0}...", currentModel));
                // generate model folder name

                // hp sp extract does not work directly to network share, put in temp folder first and than copy to share
                string tempFolder = Path.Combine(tempFolderPath, "extract", package.FolderName);
                string destinationFolder = Path.Combine(sourceFolderPath, package.FolderName);

                try
                {
                    // The folder names come from the vendor's catalog: never delete or fill a folder outside the two it belongs in.
                    if (!Utility.IsInside(sourceFolderPath, destinationFolder) || !Utility.IsInside(Path.Combine(tempFolderPath, "extract"), tempFolder))
                        throw new InvalidOperationException(string.Format("{0} isn't a folder inside {1}, so Layer8 won't replace it", package.FolderName, sourceFolderPath));
                    // The drivers end up on every device the package goes to, so the pack has to be the file Dell's
                    // signed catalog describes: not one tampered with on the way, or one left in the download folder
                    // under the same name. Locked from the check until it's unpacked.
                    // Emptied first: a run that failed halfway left its files here, and they were copied in with
                    // this pack, old .version files among them.
                    using (Authenticode.Lock(data.Value))
                    {
                        Authenticode.RequireHash(data.Value, package.CatalogHash, "Dell", required: true);
                        if (package.IsExe) RunDellExtract(data.Value, package.CatalogHash, tempFolder);
                        else Utility.ExtractCab(data.Value, tempFolder, clearDestination: true);
                    }

                    backgroundWorker.ReportProgress(ExtractProgress(0.5), string.Format("Copying {0} to the source folder...", currentModel));

                    if (!Directory.Exists(tempFolder))
                        throw new DirectoryNotFoundException("Temp folder not found " + tempFolder);

                    // add a version file to the folder so we can check later if there is an update to the download
                    string versionFile = Path.Combine(tempFolderPath, "extract", package.FolderName, package.VersionFile);
                    File.Create(versionFile).Close();

                    // Wipe the old source folder (Options)
                    if (registry.ReadBool("WipeSource") && Directory.Exists(destinationFolder))
                        Directory.Delete(destinationFolder, true);

                    // remove old version file
                    if (Directory.Exists(destinationFolder))
                    {
                        string[] fileList = Directory.GetFiles(destinationFolder, "*.version");
                        foreach (string file in fileList)
                        {
                            File.Delete(file);
                        }
                    }

                    Utility.Copy(tempFolder, destinationFolder, true);

                    Directory.Delete(tempFolder, true);
                }
                catch (Exception ex)
                {
                    error[package.Model] = "Couldn't extract the driver pack: " + ex.Message;
                    // In the log too, not only on the Completion page: a pack refused on its hash or signature is worth finding later.
                    Layer8.Layer8Log.GetLogger(GetType()).Warn("Dell driver pack " + package.Model + ": " + ex.Message);
                    Utility.DeleteTempFolder(Path.Combine(tempFolderPath, "extract"), tempFolder);
                    downloads.Failed(data.Value, currentModel);

                    CheckExtractQueueCompleted();

                    return;
                }

                // Its drivers are in the source folder now. The download goes when the run is done, unless a pack that
                // failed used it too: that one keeps it for a retry.
                downloads.Imported(data.Value, currentModel);
                successful.Add(currentModel);

                CheckExtractQueueCompleted();

                return;
            }
            // fix if all download fails, dont get stuck in this loop
            else if (_extractFiles.Count == 0)
            {
                extractQueueFinished = true;

                return;
            }
        }

        /// <summary>The bar's second half: step 0 when a pack starts unpacking, 0.5 when it's being copied.</summary>
        private int ExtractProgress(double step)
        {
            return Convert.ToInt32(50 + 50.0 * (extractedPacks + step) / Math.Max(1, totalPacks));
        }

        private void CheckExtractQueueCompleted()
        {
            ++extractedPacks;
            // if queue is still active extract next file
            if (_extractFiles.Count > 0)
            {
                ExtractFiles();
            }
            else
            {
                // all downloads are done, kill of the while loop
                extractQueueFinished = true;
            }
        }

        private ControlDataState ValidateSelectedPack()
        {
            foreach (DataGridViewRow dataGridViewRow in dataGridViewDriverPackages.Rows)
            {
                if (Convert.ToBoolean(dataGridViewRow.Cells[0].Value, CultureInfo.InvariantCulture))
                {
                    return ControlDataState.Valid;
                }
            }
            return ControlDataState.Invalid;
        }

        private void DataGridViewDriverPackages_CurrentCellDirtyStateChanged(object sender, EventArgs e)
        {
            if (!dataGridViewDriverPackages.IsCurrentCellDirty)
                return;
            dataGridViewDriverPackages.CommitEdit(DataGridViewDataErrorContexts.Commit);
        }

        private void DataGridViewDriverPackages_CellValueChanged(object sender, DataGridViewCellEventArgs e)
        {
            ControlsInspector.InspectAll();
            Dirty = !ReadOnly;
        }

        private void DataGridViewDriverPackages_RowsAdded(object sender, DataGridViewRowsAddedEventArgs e)
        {
            Utility.UpdateDataGridViewColumnsSize(dataGridViewDriverPackages, columnPack);
        }

        private void ButtonDeselectAll_Click(object sender, EventArgs e)
        {
            dataGridViewDriverPackages.Focus();
            dataGridViewDriverPackages.BeginEdit(true);
            bool flag = sender == buttonDeselectAll;
            foreach (DataGridViewRow dataGridViewRow in dataGridViewDriverPackages.Rows)
                dataGridViewRow.Cells[0].Value = flag ? false : true;
            dataGridViewDriverPackages.EndEdit();
        }

        private void ContextMenuStrip1_Opening(object sender, CancelEventArgs e)
        {
            if (dataGridViewDriverPackages.SelectedRows.Count == 0 || dataGridViewDriverPackages.SelectedRows.Count > 1)
                e.Cancel = true;
        }

        private void DataGridViewDriverPackages_CellMouseDown(object sender, DataGridViewCellMouseEventArgs e)
        {
            if (e.ColumnIndex != -1 && e.RowIndex != -1 && e.Button == MouseButtons.Right)
            {
                dataGridViewDriverPackages.ClearSelection();
                dataGridViewDriverPackages.Rows[e.RowIndex].Selected = true;
            }
        }
        private void DataGridViewDriverPackages_KeyUp(object sender, KeyEventArgs e)
        {
            Utility.SelectDataGridViewWithSpace(e, (DataGridView)sender, columnSelected);
        }

        private void ReleaseNotesToolStripMenuItem_Click(object sender, EventArgs e)
        {
            foreach (DataGridViewRow row in dataGridViewDriverPackages.SelectedRows)
            {
                if (row.Tag is DellDriverPackage package)
                {
                    Process process = new Process();
                    try
                    {
                        // The link comes from the vendor's catalog: open it only as a web page, never as a
                        // program or a file path.
                        if (!Authenticode.IsWebLink(package.ReleaseNotesUrl)) continue;
                        process.StartInfo.FileName = package.ReleaseNotesUrl;
                        process.StartInfo.UseShellExecute = true;
                        process.Start();
                    }
                    catch (Win32Exception) { }
                    finally
                    {
                        process?.Dispose();
                    }
                }
            }
        }
    }
}
