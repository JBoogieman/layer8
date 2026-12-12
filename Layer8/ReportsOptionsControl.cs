using Microsoft.ConfigurationManagement.AdminConsole;
using System;
using System.Drawing;
using System.IO;
using System.Windows.Forms;

namespace Layer8
{
    /// <summary>
    /// The Reports page of Layer8 Settings: the report server Layer8 > Reports opens the Layer8 reports on. Empty
    /// (the default) means the site's own reporting services point. Saved per Windows user like the other pages (see
    /// Layer8Settings). Laid out in code to match the AD Cleanup Report page.
    /// </summary>
    public class ReportsOptionsControl : SmsPageControl
    {
        private static readonly Logger log = Layer8Log.GetLogger(typeof(ReportsOptionsControl));

        private readonly TextBox textReportServer;

        // Set while the page fills its controls, so filling them doesn't count as a change.
        private bool loading;

        public ReportsOptionsControl(SmsPageData pageData)
          : base(pageData)
        {
            SuspendLayout();
            AutoScaleDimensions = new SizeF(6F, 13F);
            AutoScaleMode = AutoScaleMode.Font;
            Size = new Size(380, 450);

            GroupBox server = new GroupBox
            {
                Text = "Report server",
                Location = new Point(10, 10),
                Size = new Size(360, 150),
                Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right,
                TabIndex = 0,
            };
            Label labelServer = new Label { Text = "Open the Layer8 reports on:", AutoSize = true, Location = new Point(12, 26), TabIndex = 0 };
            textReportServer = new TextBox
            {
                Location = new Point(12, 44),
                Size = new Size(336, 20),
                Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right,
                TabIndex = 1,
            };
            Label labelHelp = new Label
            {
                Text = "Empty: the site's own reporting services point, found the way Deploy-Layer8Reports.ps1 finds it. Only for a site whose report server isn't a site role, or one with more than one: its ReportServer address, such as http://cm01/ReportServer. The reports stay in ConfigMgr_<site>/Layer8.",
                Location = new Point(12, 72),
                Size = new Size(336, 70),
                Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right,
                TabIndex = 2,
            };
            server.Controls.AddRange(new Control[] { labelServer, textReportServer, labelHelp });

            Label labelSavedFor = new Label
            {
                Text = "Saved for your Windows account. The Layer8 reports are optional and installed apart from Layer8.",
                Location = new Point(10, 172),
                Size = new Size(360, 30),
                Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right,
                TabIndex = 1,
            };

            Controls.Add(server);
            Controls.Add(labelSavedFor);
            textReportServer.TextChanged += Setting_Changed;
            ResumeLayout(false);

            Title = "Reports";
        }

        public override void InitializePageControl()
        {
            base.InitializePageControl();

            loading = true;
            textReportServer.Text = Layer8Settings.ReportServerUrl ?? string.Empty;

            // The console's property sheet only knows controls added here, and marks the one ApplyChanges names when a save fails.
            ControlsInspector.AddControl(textReportServer, new ControlDataStateEvaluator(() =>
                string.IsNullOrWhiteSpace(textReportServer.Text) || Layer8Settings.IsReportServerUrl(textReportServer.Text) ? ControlDataState.Valid : ControlDataState.Invalid),
                "An http or https address, such as http://cm01/ReportServer, or empty");

            loading = false;

            Dirty = false;

            Initialized = true;
        }

        protected override bool ApplyChanges(out Control errorControl, out bool showError)
        {
            // Nothing changed on this page: nothing to write, and settings imported on the General page stay as imported.
            if (!Dirty) return base.ApplyChanges(out errorControl, out showError);
            string text = textReportServer.Text.Trim();
            if (text.Length > 0 && !Layer8Settings.IsReportServerUrl(text))
            {
                errorControl = textReportServer;
                showError = true;
                return false;
            }
            try
            {
                Layer8Settings.ReportServerUrl = text;
            }
            catch (Exception ex) when (ex is UnauthorizedAccessException || ex is System.Security.SecurityException || ex is IOException)
            {
                log.Error("Couldn't save the Reports settings", ex);
                MessageBox.Show(this, "Layer8 couldn't save its settings:\n\n" + ex.Message, "Layer8", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                errorControl = textReportServer;
                showError = false;
                return false;
            }

            log.InfoFormat("Reports settings saved: report server {0}", text.Length == 0 ? "(the site's own)" : text);

            Dirty = false;

            return base.ApplyChanges(out errorControl, out showError);
        }

        private void Setting_Changed(object sender, EventArgs e)
        {
            if (!loading)
            {
                Dirty = true;
            }
        }
    }
}
