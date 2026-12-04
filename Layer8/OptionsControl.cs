using Microsoft.ConfigurationManagement.AdminConsole;
using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

namespace Layer8
{
    /// <summary>
    /// The General page of Layer8 Settings: how many devices a run contacts at once, the quick offline check,
    /// and the log level. Saved per Windows user (see Layer8Settings); changes apply to the next action started.
    /// This page replaced Quick Tools' Auto Updates page, whose update check Layer8 turned off.
    /// </summary>
    public partial class OptionsControl : SmsPageControl
    {
        private static readonly Logger log = Layer8Log.GetLogger(typeof(OptionsControl));

        // Set while the page fills its controls, so filling them doesn't count as a change.
        private bool loading;

        public OptionsControl(SmsPageData pageData)
          : base(pageData)
        {
            InitializeComponent();

            Title = "General";
        }

        public override void InitializePageControl()
        {
            base.InitializePageControl();

            // A failed save names this control to the console's property sheet, which only knows controls added here.
            ControlsInspector.AddControl(numericDevicesAtOnce, new ControlDataStateEvaluator(() => ControlDataState.Valid), "Layer8 couldn't save its settings");

            LoadValues();

            Initialized = true;
        }

        /// <summary>Fills the page from the saved settings: when it opens, and after an import.</summary>
        private void LoadValues()
        {
            loading = true;

            numericDevicesAtOnce.Minimum = Layer8Settings.MinDevicesAtOnce;
            numericDevicesAtOnce.Maximum = Layer8Settings.MaxDevicesAtOnce;
            numericDevicesAtOnce.Value = Layer8Settings.DevicesAtOnce;

            numericConfirmAbove.Minimum = Layer8Settings.MinConfirmAbove;
            numericConfirmAbove.Maximum = Layer8Settings.MaxConfirmAbove;
            numericConfirmAbove.Value = Layer8Settings.ConfirmAbove;

            checkReachable.Checked = Layer8Settings.CheckReachable;
            numericReachableSeconds.Minimum = Layer8Settings.MinReachableSeconds;
            numericReachableSeconds.Maximum = Layer8Settings.MaxReachableSeconds;
            numericReachableSeconds.Value = Layer8Settings.ReachableSeconds;

            comboLogLevel.Items.Clear();
            foreach (string level in Enum.GetNames(typeof(LogLevel)))
            {
                comboLogLevel.Items.Add(level);
            }
            comboLogLevel.SelectedItem = Layer8Settings.LogLevel.ToString();

            labelLogFile.Text = Layer8Log.LogFile;

            UpdateEnabled();

            loading = false;

            Dirty = false;
        }

        protected override bool ApplyChanges(out Control errorControl, out bool showError)
        {
            // Nothing changed on this page: nothing to write, and an import made since stays as imported.
            if (!Dirty) return base.ApplyChanges(out errorControl, out showError);
            try
            {
                Layer8Settings.DevicesAtOnce = (int)numericDevicesAtOnce.Value;
                Layer8Settings.ConfirmAbove = (int)numericConfirmAbove.Value;
                Layer8Settings.CheckReachable = checkReachable.Checked;
                Layer8Settings.ReachableSeconds = (int)numericReachableSeconds.Value;
                if (comboLogLevel.SelectedItem is string level && Enum.TryParse(level, out LogLevel parsed))
                {
                    Layer8Settings.LogLevel = parsed;
                }
            }
            catch (Exception ex) when (ex is UnauthorizedAccessException || ex is System.Security.SecurityException || ex is IOException)
            {
                log.Error("Couldn't save the settings", ex);
                MessageBox.Show(this, "Layer8 couldn't save its settings:\n\n" + ex.Message, "Layer8", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                errorControl = numericDevicesAtOnce;
                showError = false;
                return false;
            }

            log.InfoFormat("Settings saved: {0} devices at once; ask above {1}; offline check {2}, {3} s; log level {4}",
                (int)numericDevicesAtOnce.Value, (int)numericConfirmAbove.Value, checkReachable.Checked ? "on" : "off", (int)numericReachableSeconds.Value, comboLogLevel.SelectedItem);

            Dirty = false;

            return base.ApplyChanges(out errorControl, out showError);
        }

        private void UpdateEnabled()
        {
            labelReachableSeconds.Enabled = checkReachable.Checked;
            numericReachableSeconds.Enabled = checkReachable.Checked;
        }

        private void Setting_Changed(object sender, EventArgs e)
        {
            UpdateEnabled();
            if (!loading)
            {
                Dirty = true;
            }
        }

        private void ButtonExport_Click(object sender, EventArgs e)
        {
            SafeAction.Run("Export Settings", () =>
            {
                if (Dirty)
                {
                    MessageBox.Show(this, "Click Apply first: the file holds the saved settings, not the ones changed on this page.", "Export Settings", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                using (SaveFileDialog dialog = new SaveFileDialog { Title = "Export Layer8 Settings", Filter = "Layer8 settings (*.xml)|*.xml", FileName = "Layer8 Settings.xml", OverwritePrompt = true })
                {
                    if (dialog.ShowDialog(this) != DialogResult.OK) return;
                    Layer8Settings.Export(dialog.FileName);
                    log.InfoFormat("Settings exported to {0}", dialog.FileName);
                    MessageBox.Show(this, "Saved to " + dialog.FileName + ".\n\nAnother admin imports it from Layer8 Settings > General > Import.", "Export Settings", MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
            });
        }

        /// <summary>
        /// Imports a settings file another admin exported. Asks first: it replaces this account's settings. The pages
        /// already opened in this window still show the old values, so it says to close and reopen the window.
        /// </summary>
        private void ButtonImport_Click(object sender, EventArgs e)
        {
            SafeAction.Run("Import Settings", () =>
            {
                using (OpenFileDialog dialog = new OpenFileDialog { Title = "Import Layer8 Settings", Filter = "Layer8 settings (*.xml)|*.xml|All files (*.*)|*.*", CheckFileExists = true })
                {
                    if (dialog.ShowDialog(this) != DialogResult.OK) return;
                    if (MessageBox.Show(this, "Replace your Layer8 settings with the ones in " + Path.GetFileName(dialog.FileName) + "?\n\nYour log level stays as it is. Changes on these pages that haven't been applied are kept.",
                                        "Import Settings", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
                    System.Collections.Generic.List<string> lines = Layer8Settings.Import(dialog.FileName);
                    log.InfoFormat("Settings imported from {0}: {1}", dialog.FileName, string.Join("; ", lines));
                    if (!Dirty) LoadValues();
                    MessageBox.Show(this, string.Join("\n", lines) + "\n\nClose Layer8 Settings and open it again to see every page with the imported values.",
                                    "Import Settings", MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
            });
        }

        private void ButtonOpenLogFolder_Click(object sender, EventArgs e)
        {
            SafeAction.Run("Open Log Folder", () =>
            {
                Directory.CreateDirectory(Layer8Log.LogFolder);
                // The full path, rather than leave Windows to search the working folder and PATH for explorer.exe.
                string explorer = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe");
                using (Process.Start(explorer, "\"" + Layer8Log.LogFolder + "\"")) { }
            });
        }
    }
}
