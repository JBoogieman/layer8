using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;

namespace Layer8.Device
{
    /// <summary>The vendors Warranty knows a page for. Anything else is Other.</summary>
    public enum WarrantyVendor
    {
        Other,
        Dell,
        Lenovo,
        HP,
    }

    /// <summary>What the site's hardware inventory says about one device, for Warranty.</summary>
    public sealed class WarrantyFacts
    {
        public string Manufacturer { get; set; }
        public string Model { get; set; }
        public string Serial { get; set; }
        public WarrantyVendor Vendor { get; set; }
        /// <summary>False when the serial is missing or a placeholder ("To be filled by O.E.M.", a VM's).</summary>
        public bool SerialUsable { get; set; }
        /// <summary>False when the site has no hardware inventory for the device yet.</summary>
        public bool HasInventory { get; set; }
    }

    /// <summary>
    /// A vendor's warranty dates for one serial. Part A (1.4.0) has no source that fills it in: every device's
    /// warranty is checked on the vendor's own page. Part B adds IWarrantyLookup sources, each with the admin's own
    /// key, and WarrantyReader.Columns shows what they find.
    /// </summary>
    public sealed class WarrantyDates
    {
        public DateTime? ShipDate { get; set; }
        public DateTime? End { get; set; }
        public string Entitlement { get; set; }
        /// <summary>Where the dates came from, such as "Dell API" or "cache, 2 days old".</summary>
        public string Source { get; set; }
    }

    /// <summary>
    /// A source of warranty dates, for Part B: one per vendor API, each with the admin's own key. None ships in
    /// 1.4.0, and WarrantyReader.Lookups is empty, so nothing calls a vendor.
    /// </summary>
    public interface IWarrantyLookup
    {
        WarrantyVendor Vendor { get; }
        /// <summary>False when the admin hasn't entered a key for it.</summary>
        bool Configured { get; }
        /// <summary>The dates for each serial it found, by serial. A serial it didn't find is left out.</summary>
        IDictionary<string, WarrantyDates> Lookup(IList<string> serials);
    }

    /// <summary>
    /// Warranty: each device's manufacturer, model and serial from the site's hardware inventory (never the device
    /// itself, so offline devices answer too), and a link to the vendor's warranty page for that serial. Read-only.
    /// </summary>
    public static class WarrantyReader
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(WarrantyReader));

        /// <summary>Part B's sources. Empty in 1.4.0: nothing calls a vendor.</summary>
        internal static readonly List<IWarrantyLookup> Lookups = new List<IWarrantyLookup>();

        // The Warranty column's words.
        internal const string CheckOnPage = "Check on the vendor's page";
        internal const string CheckOnHpPage = "Check on HP's page (the serial is copied for you)";
        internal const string NoSerial = "No usable serial in inventory";
        internal const string OtherVendor = "No warranty page for this manufacturer";
        internal const string NoInventory = "No hardware inventory yet";
        internal const string NoRecord = "No site record";

        // HP's lookup page takes no serial in its address, so Open Vendor Page opens it and puts the serial on the clipboard.
        internal const string HpPage = "https://support.hp.com/us-en/check-warranty";

        // Placeholder serials firmware and hypervisors report. Compared without case, spaces or dots.
        private static readonly HashSet<string> Placeholders = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "", "0", "00000000", "123456789", "1234567890", "none", "na", "n/a", "default", "defaultstring",
            "tobefilledbyoem", "systemserialnumber", "chassisserialnumber", "serialnumber", "notapplicable",
            "notspecified", "invalid", "oem", "xxxxxxxx",
        };

        // What a real serial looks like: letters, digits and dashes, 4 to 30 of them. Anything else (a VM's
        // "VMware-56 4d ..." or a QEMU UUID with spaces) gets no link. Checked before the serial goes in an address.
        private static readonly Regex SerialShape = new Regex(@"^[A-Za-z0-9-]{4,30}\z", RegexOptions.CultureInvariant);

        /// <summary>The vendor a manufacturer name means, as hardware inventory spells it ("Dell Inc.", "LENOVO", "HP", "Hewlett-Packard").</summary>
        internal static WarrantyVendor VendorOf(string manufacturer)
        {
            string name = (manufacturer ?? string.Empty).Trim();
            if (name.StartsWith("Dell", StringComparison.OrdinalIgnoreCase)) return WarrantyVendor.Dell;
            if (name.StartsWith("Lenovo", StringComparison.OrdinalIgnoreCase)) return WarrantyVendor.Lenovo;
            // HPE is Hewlett Packard Enterprise (servers), a different company with a different lookup.
            if (name.Equals("HP", StringComparison.OrdinalIgnoreCase) || name.StartsWith("HP ", StringComparison.OrdinalIgnoreCase) ||
                name.StartsWith("Hewlett-Packard", StringComparison.OrdinalIgnoreCase) || name.Equals("Hewlett Packard", StringComparison.OrdinalIgnoreCase))
                return WarrantyVendor.HP;
            return WarrantyVendor.Other;
        }

        /// <summary>True for a serial a vendor could know: the right shape and not a placeholder.</summary>
        internal static bool IsUsableSerial(string serial)
        {
            string text = (serial ?? string.Empty).Trim();
            if (!SerialShape.IsMatch(text)) return false;
            string squeezed = text.Replace("-", string.Empty);
            if (Placeholders.Contains(squeezed)) return false;
            // All one character (0000000, FFFFFFFF): firmware that was never given a serial.
            return squeezed.Distinct().Count() > 1;
        }

        /// <summary>
        /// Copy Serials' list: each usable serial once, trimmed, in the order given. Placeholders ("To be filled by
        /// O.E.M.", a VM's) are left out, since a vendor's bulk lookup can't use them.
        /// </summary>
        internal static List<string> SerialsToCopy(IEnumerable<string> serials)
        {
            return serials.Where(IsUsableSerial).Select(serial => serial.Trim()).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        }

        /// <summary>
        /// The vendor's warranty page for a serial, or null when there's no page (another vendor, or no usable
        /// serial). HP's page can't take the serial in its address, so HP gets its lookup page and copySerial is true.
        /// </summary>
        internal static string VendorPage(WarrantyVendor vendor, string serial, out bool copySerial)
        {
            copySerial = false;
            if (!IsUsableSerial(serial)) return null;
            string tag = Uri.EscapeDataString(serial.Trim());
            switch (vendor)
            {
                case WarrantyVendor.Dell:
                    return "https://www.dell.com/support/home/en-us/product-support/servicetag/" + tag.ToUpperInvariant() + "/overview";
                case WarrantyVendor.Lenovo:
                    return "https://pcsupport.lenovo.com/us/en/products/" + tag.ToUpperInvariant() + "/warranty";
                case WarrantyVendor.HP:
                    copySerial = true;
                    return HpPage;
                default:
                    return null;
            }
        }

        /// <summary>
        /// One device's facts from the site: manufacturer and model from Computer System, Lenovo's friendly model name
        /// from Computer System Product (its Model is the machine type, 21BY...), and the serial from System Enclosure,
        /// or BIOS when the enclosure's is a placeholder. All three classes are in the default hardware inventory.
        /// </summary>
        internal static WarrantyFacts ReadSite(ConnectionManagerBase connection, int resourceId)
        {
            WarrantyFacts facts = new WarrantyFacts();
            string id = resourceId.ToString(CultureInfo.InvariantCulture);
            Query(connection, "SELECT Manufacturer, Model FROM SMS_G_System_COMPUTER_SYSTEM WHERE ResourceID = " + id, row =>
            {
                facts.HasInventory = true;
                facts.Manufacturer = HealthCheck.SiteText(row, "Manufacturer");
                facts.Model = HealthCheck.SiteText(row, "Model");
            });
            facts.Vendor = VendorOf(facts.Manufacturer);

            if (facts.Vendor == WarrantyVendor.Lenovo)
            {
                string friendly = null;
                Query(connection, "SELECT Version FROM SMS_G_System_COMPUTER_SYSTEM_PRODUCT WHERE ResourceID = " + id, row => friendly = friendly ?? HealthCheck.SiteText(row, "Version"));
                if (friendly != null && facts.Model != null && !friendly.Equals(facts.Model, StringComparison.OrdinalIgnoreCase))
                    facts.Model = friendly + " (" + facts.Model + ")";
            }

            // The enclosure's serial first, then the BIOS's when the enclosure has none that's usable. A placeholder is
            // still shown (it says why there's no page), but a usable serial wins.
            foreach (string inventoryClass in new[] { "SMS_G_System_SYSTEM_ENCLOSURE", "SMS_G_System_PC_BIOS" })
            {
                if (IsUsableSerial(facts.Serial)) break;
                Query(connection, "SELECT SerialNumber FROM " + inventoryClass + " WHERE ResourceID = " + id, row =>
                {
                    string serial = HealthCheck.SiteText(row, "SerialNumber");
                    if (serial == null || IsUsableSerial(facts.Serial)) return;
                    if (IsUsableSerial(serial) || facts.Serial == null) facts.Serial = serial;
                });
            }
            facts.HasInventory |= facts.Serial != null;
            facts.SerialUsable = IsUsableSerial(facts.Serial);
            return facts;
        }

        // Runs each row of a query through read while the result set is open, then closes it. A class the site
        // doesn't inventory throws; that's no rows here, logged.
        private static void Query(ConnectionManagerBase connection, string query, Action<IResultObject> read)
        {
            try
            {
                using (IResultObject results = connection.QueryProcessor.ExecuteQuery(query))
                {
                    foreach (IResultObject row in results) read(row);
                }
            }
            catch (SmsQueryException ex)
            {
                log.Warn("Warranty: the site refused " + query, ex);
            }
        }

        /// <summary>
        /// What the Warranty column says for a device: where to check, or why there's nowhere to. Part B's dates
        /// replace it when a source found the serial.
        /// </summary>
        internal static string Advice(WarrantyFacts facts)
        {
            if (!facts.HasInventory) return NoInventory;
            if (!facts.SerialUsable) return NoSerial;
            switch (facts.Vendor)
            {
                case WarrantyVendor.Dell:
                case WarrantyVendor.Lenovo:
                    return CheckOnPage;
                case WarrantyVendor.HP:
                    return CheckOnHpPage;
                default:
                    return OtherVendor;
            }
        }

        /// <summary>One device's answer as Warranty's columns, which sort, copy and export like Quick Status's.</summary>
        internal static DeviceColumns Columns(WarrantyFacts facts)
        {
            DeviceColumns columns = new DeviceColumns();
            string advice = Advice(facts);
            columns.Add("Manufacturer", facts.Manufacturer)
                   .Add("Model", facts.Model)
                   .Add("Serial", facts.Serial)
                   .Add("Warranty", advice);
            if (!facts.HasInventory) columns.Status = NoInventory;
            columns.Summary = string.Join("; ", new[] { facts.Manufacturer, facts.Model, facts.Serial, advice }.Where(part => !string.IsNullOrEmpty(part)));
            return columns;
        }

        /// <summary>The answer for a record with no ResourceID: nothing at the site to read.</summary>
        internal static DeviceColumns NoRecordColumns()
        {
            DeviceColumns columns = new DeviceColumns { Status = NoRecord, Summary = NoRecord };
            columns.Add("Warranty", NoRecord);
            return columns;
        }
    }
}
