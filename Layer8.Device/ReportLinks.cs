using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.Schema;
using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Windows.Forms;

namespace Layer8.Device
{
    /// <summary>
    /// The address of a Layer8 report on a report server, with the device or collection it opens on. Kept apart from
    /// ReportLinks, with nothing from the console in it, so Reports\Test\Test-Layer8ReportLinks.ps1 builds exactly the
    /// addresses the menu opens.
    /// </summary>
    public static class ReportUrl
    {
        /// <summary>The reports the menus open: the names Reports\Rdl gives them, which the deploy keeps on the server.</summary>
        public static readonly string[] Reports = { "Device one-pager", "Device details", "Dashboard", "Executive summary", "Client health", "Software updates", "Pending restarts", "Application deployments", "Installed software", "Windows releases", "Battery health" };

        /// <summary>The menu entry that opens the whole Layer8 folder rather than one report.</summary>
        public const string AllReports = "All Layer8 reports";

        /// <summary>Which reports take a device name; the rest take a collection ID.</summary>
        public static bool IsDeviceReport(string report) => string.Equals(report, "Device one-pager", StringComparison.Ordinal) || string.Equals(report, "Device details", StringComparison.Ordinal);

        /// <summary>In the reports since their first release (1.6.0): when it's in the folder, the Layer8 reports are deployed.</summary>
        public const string FirstReport = "Device one-pager";

        /// <summary>Whether a folder listing (ListFolder's page) has the report. It links each item by its name: >Device one-pager&lt;.</summary>
        public static bool Lists(string listing, string report) =>
            (listing ?? string.Empty).IndexOf(">" + WebUtility.HtmlEncode(report) + "<", StringComparison.OrdinalIgnoreCase) >= 0;

        /// <summary>
        /// Whether the deployed device reports take a record ID. 1.6.0's don't, and the report server refuses an address
        /// with a parameter the report doesn't have. Device details came in the same release as the record ID.
        /// </summary>
        public static bool TakesRecordId(string listing) => Lists(listing, "Device details");

        /// <summary>The Layer8 folder under the reporting point's root folder: /ConfigMgr_LAB/Layer8.</summary>
        public static string Folder(string rootFolder) => "/" + (rootFolder ?? string.Empty).Trim('/') + "/Layer8";

        /// <summary>
        /// http://cm01/ReportServer?/ConfigMgr_LAB/Layer8/Device%20one-pager&amp;rs:Command=Render&amp;DeviceName=DEV02.
        /// A device report also gets the record's ResourceID (0 for none), so a name on two records opens the one that was
        /// clicked. Only the device or the collection ID goes on the address: never UserSIDs or UserTokenSIDs, which the
        /// reports keep internal, so the report server applies the signed-in admin's own role-based access.
        /// </summary>
        public static string Build(string reportServerUri, string rootFolder, string report, string value, int recordId)
        {
            if (string.IsNullOrWhiteSpace(reportServerUri)) throw new ArgumentException("No report server address.", nameof(reportServerUri));
            if (!Reports.Contains(report)) throw new ArgumentException("Not a Layer8 report: " + report, nameof(report));
            string path = string.Join("/", (Folder(rootFolder) + "/" + report).Split('/').Select(Uri.EscapeDataString));
            string parameter = IsDeviceReport(report) ? "DeviceName" : "CollID";
            return reportServerUri.Trim().TrimEnd('/') + "?" + path + "&rs:Command=Render&" + parameter + "=" + Uri.EscapeDataString(value ?? string.Empty) +
                (IsDeviceReport(report) && recordId > 0 ? "&RecordID=" + recordId.ToString(CultureInfo.InvariantCulture) : string.Empty);
        }

        /// <summary>
        /// The Layer8 folder for a person to browse: the web portal's folder page (http://cm01/Reports/browse/ConfigMgr_LAB/Layer8)
        /// when the site publishes the portal's address, else the report server's own folder listing.
        /// </summary>
        public static string Browse(string reportManagerUri, string reportServerUri, string rootFolder)
        {
            if (!string.IsNullOrWhiteSpace(reportManagerUri))
            {
                string path = string.Join("/", Folder(rootFolder).Split('/').Select(Uri.EscapeDataString));
                return reportManagerUri.Trim().TrimEnd('/') + "/browse" + path;
            }
            return ListFolder(reportServerUri, rootFolder);
        }

        /// <summary>
        /// The web portal's address worked out from the report server's, for sites that leave ReportManagerUri empty (the
        /// lab does): http://cm01/ReportServer is served beside http://cm01/Reports, and a named instance's
        /// ReportServer_SSRS beside Reports_SSRS. Null when the address doesn't end that way.
        /// </summary>
        public static string PortalFromServer(string reportServerUri)
        {
            if (string.IsNullOrWhiteSpace(reportServerUri)) return null;
            string uri = reportServerUri.Trim().TrimEnd('/');
            int slash = uri.LastIndexOf('/');
            if (slash < 0) return null;
            string last = uri.Substring(slash + 1);
            if (!last.StartsWith("ReportServer", StringComparison.OrdinalIgnoreCase)) return null;
            string rest = last.Substring("ReportServer".Length);
            if (rest.Length > 0 && rest[0] != '_') return null;
            return uri.Substring(0, slash + 1) + "Reports" + rest;
        }

        /// <summary>The URL-access address that lists the Layer8 folder, to check a report is there before opening it.</summary>
        public static string ListFolder(string reportServerUri, string rootFolder)
        {
            string path = string.Join("/", Folder(rootFolder).Split('/').Select(Uri.EscapeDataString));
            return reportServerUri.Trim().TrimEnd('/') + "?" + path + "&rs:Command=ListChildren";
        }
    }

    /// <summary>
    /// Layer8 > Reports: opens a Layer8 report in the browser, on the site's own report server, already on the device
    /// or collection that was right-clicked. The reports are optional and installed apart from Layer8 (Layer8 Reports
    /// zip, Deploy-Layer8Reports.ps1); until they are, the menu says so instead of opening a browser error. The console
    /// never reads the site database for this: the report server does, with the admin's own role-based access.
    /// </summary>
    public static class ReportLinks
    {
        private static readonly Logger log = Layer8Log.GetLogger(typeof(ReportLinks));

        /// <summary>Each folder's listing and when it was read, kept for ten minutes so a second click doesn't ask again.</summary>
        private static readonly Dictionary<string, KeyValuePair<DateTime, string>> found = new Dictionary<string, KeyValuePair<DateTime, string>>(StringComparer.OrdinalIgnoreCase);
        private static readonly TimeSpan keepFound = TimeSpan.FromMinutes(10);

        /// <summary>Console entry point. DialogId names the report.</summary>
        public static void Open(object sender, ScopeNode scopeNode, ActionDescription action, IResultObject selectedObjects, PropertyDataUpdated dataUpdatedDelegate, Status status)
        {
            SafeAction.Run(action?.DisplayName ?? "Layer8 Reports", () => OpenCore(action, selectedObjects));
        }

        private static void OpenCore(ActionDescription action, IResultObject selected)
        {
            string report = action?.DialogId;
            string title = report ?? "Layer8 Reports";
            if (report == ReportUrl.AllReports)
            {
                OpenFolder(selected, title);
                return;
            }
            if (!ReportUrl.Reports.Contains(report)) throw new InvalidOperationException("This menu entry names no Layer8 report (" + (report ?? "nothing") + ").");

            string value = null;
            int recordId = 0;
            if (ReportUrl.IsDeviceReport(report))
            {
                foreach (IResultObject device in selected)
                {
                    value = device["Name"].StringValue;
                    recordId = ClientActions.ResourceId(device);
                    break;
                }
            }
            else if (selected.ObjectClass == "SMS_Collection")
            {
                value = selected["CollectionID"].StringValue;
            }
            if (string.IsNullOrWhiteSpace(value))
            {
                MessageBox.Show("Select one " + (ReportUrl.IsDeviceReport(report) ? "device" : "collection") + " first.", title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            Cursor previous = Cursor.Current;
            Cursor.Current = Cursors.WaitCursor;
            string url;
            try
            {
                ReportServer server = Find(selected.ConnectionManager, out string problem);
                if (server == null)
                {
                    MessageBox.Show(problem, title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                if (!IsDeployed(server, report, out string listing, out problem))
                {
                    MessageBox.Show(problem, title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                url = ReportUrl.Build(server.Uri, server.RootFolder, report, value, ReportUrl.TakesRecordId(listing) ? recordId : 0);
            }
            finally
            {
                Cursor.Current = previous;
            }

            Launch(title, url);
        }

        /// <summary>All Layer8 reports: the Layer8 folder in the browser, when the reports are there.</summary>
        private static void OpenFolder(IResultObject selected, string title)
        {
            Cursor previous = Cursor.Current;
            Cursor.Current = Cursors.WaitCursor;
            string url;
            try
            {
                ReportServer server = Find(selected.ConnectionManager, out string problem);
                if (server == null)
                {
                    MessageBox.Show(problem, title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                if (!IsDeployed(server, ReportUrl.FirstReport, out _, out problem))
                {
                    MessageBox.Show(problem, title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }
                string portal = server.PortalUri;
                if (string.IsNullOrWhiteSpace(portal))
                {
                    // The site doesn't publish the portal: try the usual address beside the report server.
                    string guess = ReportUrl.PortalFromServer(server.Uri);
                    if (guess != null && Answers(ReportUrl.Browse(guess, server.Uri, server.RootFolder))) portal = guess;
                }
                url = ReportUrl.Browse(portal, server.Uri, server.RootFolder);
            }
            finally
            {
                Cursor.Current = previous;
            }
            Launch(title, url);
        }

        /// <summary>Whether an address answers 200 with the admin's own sign-in, within 10 seconds.</summary>
        private static bool Answers(string address)
        {
            try
            {
                HttpWebRequest request = (HttpWebRequest)WebRequest.Create(address);
                request.UseDefaultCredentials = true;
                request.Timeout = 10000;
                request.ReadWriteTimeout = 10000;
                using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
                {
                    return response.StatusCode == HttpStatusCode.OK;
                }
            }
            catch (WebException ex)
            {
                log.Debug("Layer8 Reports: " + address + " didn't answer", ex);
                return false;
            }
        }

        private static void Launch(string title, string url)
        {
            log.InfoFormat("{0}: opening {1}", title, url);
            try
            {
                using (Process.Start(new ProcessStartInfo(url) { UseShellExecute = true })) { }
            }
            catch (Exception ex) when (ex is System.ComponentModel.Win32Exception || ex is InvalidOperationException)
            {
                log.Warn(title + ": couldn't open " + url, ex);
                MessageBox.Show("Windows couldn't open the browser: " + ex.Message + "\n\nThe report's address:\n" + url, title, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        /// <summary>A reporting point's report server address and root folder (ConfigMgr_&lt;site&gt;).</summary>
        internal sealed class ReportServer
        {
            public string Uri { get; set; }
            public string RootFolder { get; set; }
            /// <summary>The web portal (ReportManagerUri), for browsing the folder. Null when the site doesn't publish it.</summary>
            public string PortalUri { get; set; }
        }

        /// <summary>
        /// The site's reporting services point, read the way Deploy-Layer8Reports.ps1 reads it: SMS_SCI_SysResUse, role
        /// "SMS SRS Reporting Point", ReportServerUri and RootFolder in its Props. The connected site's own point first.
        /// Layer8 Settings > Reports can name the report server instead (the root folder stays ConfigMgr_&lt;site&gt;).
        /// Null, with a plain reason, when there's none.
        /// </summary>
        internal static ReportServer Find(ConnectionManagerBase connection, out string problem)
        {
            problem = null;
            // The site the console is connected to. Only used to pick that site's point first, and for the root
            // folder's name when Layer8 Settings names the report server.
            string siteCode = null;
            try { siteCode = connection.NamedValueDictionary["ConnectedSiteCode"]?.ToString(); }
            catch (Exception ex) when (ex is KeyNotFoundException || ex is InvalidCastException) { log.Debug("Layer8 Reports: no ConnectedSiteCode on the connection", ex); }

            string overrideUri = Layer8Settings.ReportServerUrl;
            List<ReportServer> points = new List<ReportServer>();
            using (IResultObject results = connection.QueryProcessor.ExecuteQuery("SELECT * FROM SMS_SCI_SysResUse WHERE RoleName = 'SMS SRS Reporting Point'"))
            {
                foreach (IResultObject role in results)
                {
                    role.Get();   // Props comes with the full object
                    string uri = null, root = null, portal = null;
                    foreach (IResultObject prop in role.GetArrayItems("Props"))
                    {
                        string name = prop["PropertyName"].StringValue;
                        string text = prop["Value2"].StringValue;
                        if (string.IsNullOrEmpty(text)) text = prop["Value1"].StringValue;
                        if (string.Equals(name, "ReportServerUri", StringComparison.OrdinalIgnoreCase)) uri = text;
                        else if (string.Equals(name, "RootFolder", StringComparison.OrdinalIgnoreCase)) root = text;
                        else if (string.Equals(name, "ReportManagerUri", StringComparison.OrdinalIgnoreCase)) portal = text;
                    }
                    ReportServer point = new ReportServer { Uri = uri, RootFolder = root, PortalUri = portal };
                    if (string.Equals(role["SiteCode"].StringValue, siteCode, StringComparison.OrdinalIgnoreCase)) points.Insert(0, point);
                    else points.Add(point);
                }
            }

            if (!string.IsNullOrEmpty(overrideUri))
            {
                string root = points.Select(p => p.RootFolder).FirstOrDefault(r => !string.IsNullOrEmpty(r)) ?? (siteCode == null ? null : "ConfigMgr_" + siteCode);
                if (root == null) { problem = "Layer8 couldn't read this site's code to find its report folder."; return null; }
                return new ReportServer { Uri = overrideUri, RootFolder = root };
            }
            ReportServer first = points.FirstOrDefault(p => !string.IsNullOrEmpty(p.Uri) && !string.IsNullOrEmpty(p.RootFolder));
            if (first == null)
            {
                problem = "This site has no reporting services point, so there's no report server to open the Layer8 reports on.\n\n" +
                          "If the report server isn't a site role here, enter its address in Layer8 Settings > Reports.";
            }
            return first;
        }

        /// <summary>
        /// Whether the report is in the Layer8 folder, as the signed-in admin sees it (URL access, their own Windows
        /// sign-in), and the folder's listing. False, with the reason in plain words, when it isn't, or the server can't be reached.
        /// </summary>
        internal static bool IsDeployed(ReportServer server, string report, out string listing, out string problem)
        {
            problem = null;
            string folder = ReportUrl.Folder(server.RootFolder);
            string key = server.Uri + "|" + folder;
            lock (found)
            {
                // A kept listing without the report is read again: the reports may have been deployed since.
                if (found.TryGetValue(key, out KeyValuePair<DateTime, string> kept) && DateTime.UtcNow - kept.Key < keepFound && ReportUrl.Lists(kept.Value, report))
                {
                    listing = kept.Value;
                    return true;
                }
            }

            listing = null;
            string address = ReportUrl.ListFolder(server.Uri, server.RootFolder);
            try
            {
                HttpWebRequest request = (HttpWebRequest)WebRequest.Create(address);
                request.UseDefaultCredentials = true;
                request.Timeout = 15000;
                request.ReadWriteTimeout = 15000;
                using (WebResponse response = request.GetResponse())
                using (System.IO.StreamReader reader = new System.IO.StreamReader(response.GetResponseStream()))
                {
                    listing = reader.ReadToEnd();
                }
            }
            catch (WebException ex) when (ex.Response is HttpWebResponse http)
            {
                log.Warn("Layer8 Reports: " + address + " answered " + (int)http.StatusCode, ex);
                problem = (http.StatusCode == HttpStatusCode.Unauthorized || http.StatusCode == HttpStatusCode.Forbidden)
                    ? "The report server " + server.Uri + " didn't let you open " + folder + ". Ask a ConfigMgr admin for a role that can run reports."
                    : NotDeployed(server, folder);
                return false;
            }
            catch (WebException ex)
            {
                log.Warn("Layer8 Reports: couldn't reach " + address, ex);
                problem = "Layer8 couldn't reach the report server " + server.Uri + ": " + ex.Message +
                          "\n\nIf the site publishes the wrong address, enter the right one in Layer8 Settings > Reports.";
                return false;
            }

            if (!ReportUrl.Lists(listing, report))
            {
                problem = ReportUrl.Lists(listing, ReportUrl.FirstReport) ? Older(server, folder, report) : NotDeployed(server, folder);
                return false;
            }
            lock (found) { found[key] = new KeyValuePair<DateTime, string>(DateTime.UtcNow, listing); }
            return true;
        }

        private static string Older(ReportServer server, string folder, string report) =>
            report + " isn't with the other Layer8 reports on this site's report server (" + server.Uri + ", folder " + folder + "). They're probably from an older release.\n\n" +
            "To update them, download Layer8-Reports from the Layer8 releases on GitHub and run Deploy-Layer8Reports.ps1 again.";

        private static string NotDeployed(ReportServer server, string folder) =>
            "The Layer8 reports aren't on this site's report server yet (" + server.Uri + ", folder " + folder + ").\n\n" +
            "They're optional and free: download Layer8-Reports from the Layer8 releases on GitHub and run Deploy-Layer8Reports.ps1. " +
            "Nothing else in Layer8 needs them.";
    }
}
