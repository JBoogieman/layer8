using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Management;

namespace Layer8.Device
{
    /// <summary>
    /// Whether a device's physical disks say they're failing, for the Health Dashboard's Disk health tile. Two
    /// sources Windows already keeps: Storage Management's own verdict on each disk (MSFT_PhysicalDisk, Windows 8 and
    /// later) and, where the disk reports it, the SMART failure prediction (MSStorageDriver_FailurePredictStatus).
    /// Read only.
    /// </summary>
    internal static class DiskHealth
    {
        private static readonly Layer8.Logger log = Layer8.Layer8Log.GetLogger(typeof(DiskHealth));

        /// <summary>
        /// MSFT_PhysicalDisk.OperationalStatus values that mean trouble, worded for the column: CIM's standard ones. The
        /// rest (OK, starting, in service and Storage's own codes above 0xD000) don't add a word; a disk in real trouble
        /// also says so in HealthStatus, which this counts anyway.
        /// </summary>
        private static readonly Dictionary<int, string> BadStates = new Dictionary<int, string>
        {
            { 3, "degraded" },
            { 5, "predictive failure" },
            { 6, "error" },
            { 7, "non-recoverable error" },
            { 13, "lost communication" },
            { 16, "a part it depends on is in error" },
        };

        /// <summary>
        /// What's wrong with one disk by Storage Management's figures, or null when nothing is: HealthStatus 1
        /// (Warning) or 2 (Unhealthy), and any of the operational states above. 0 (Healthy) and 5 (Unknown) say
        /// nothing wrong; Unknown is what a disk Windows can't ask says.
        /// </summary>
        internal static string Problem(int? healthStatus, IEnumerable<int> operationalStatus)
        {
            List<string> parts = new List<string>();
            if (healthStatus == 1) parts.Add("warning");
            else if (healthStatus == 2) parts.Add("unhealthy");
            foreach (int state in operationalStatus ?? Enumerable.Empty<int>())
            {
                if (BadStates.TryGetValue(state, out string word) && !parts.Contains(word)) parts.Add(word);
            }
            return parts.Count == 0 ? null : string.Join(", ", parts);
        }

        /// <summary>
        /// The Disk health cell, and whether it counts on the tile: "OK (2 disks)", or each failing disk by its model
        /// and why ("Samsung SSD 860: unhealthy, predictive failure"). A device whose Storage namespace can't be read
        /// throws, so the dashboard names it under Couldn't check instead of calling it healthy.
        /// </summary>
        internal static InfoCell Read(string host, out bool failing)
        {
            failing = false;
            ManagementScope storage = Utility.GetWMIScope(host, @"Microsoft\Windows\Storage");
            List<string> problems = new List<string>();
            int disks = 0;
            foreach (ManagementObject disk in Utility.SearchWMIToList(storage, "SELECT FriendlyName, Model, HealthStatus, OperationalStatus FROM MSFT_PhysicalDisk"))
            {
                using (disk)
                {
                    disks++;
                    int? health = disk["HealthStatus"] == null ? (int?)null : Convert.ToInt32(disk["HealthStatus"], CultureInfo.InvariantCulture);
                    IEnumerable<int> states = (disk["OperationalStatus"] as Array)?.Cast<object>().Select(each => Convert.ToInt32(each, CultureInfo.InvariantCulture)) ?? Enumerable.Empty<int>();
                    string problem = Problem(health, states);
                    if (problem != null) problems.Add(DiskName(disk["FriendlyName"] as string, disk["Model"] as string) + ": " + problem);
                }
            }

            // SMART's own prediction, where the disk and its driver report it. Virtual disks and many NVMe drivers don't:
            // no answer here is not a failure, and not a reason the check couldn't be read.
            foreach (string instance in SmartPredictsFailure(host))
            {
                problems.Add(SmartName(instance) + ": SMART predicts failure");
            }

            if (problems.Count > 0)
            {
                failing = true;
                return new InfoCell(string.Join("; ", problems), 0);
            }
            if (disks == 0) return new InfoCell("No disks listed", 2);
            return new InfoCell(disks == 1 ? "OK" : "OK (" + disks + " disks)", 1);
        }

        /// <summary>The instance names of the disks whose SMART data predicts a failure. Empty where SMART can't be read.</summary>
        private static List<string> SmartPredictsFailure(string host)
        {
            List<string> failing = new List<string>();
            try
            {
                ManagementScope wmi = Utility.GetWMIScope(host, "wmi");
                foreach (ManagementObject status in Utility.SearchWMIToList(wmi, "SELECT InstanceName, PredictFailure FROM MSStorageDriver_FailurePredictStatus"))
                {
                    using (status)
                    {
                        if (status["PredictFailure"] is bool predicts && predicts) failing.Add(status["InstanceName"] as string ?? "A disk");
                    }
                }
            }
            catch (ManagementException ex)
            {
                // "Not supported" on virtual disks and many NVMe drives.
                log.DebugFormat("Disk health on {0}: no SMART prediction: {1}", host, ex.Message);
            }
            return failing;
        }

        /// <summary>A disk's name for the column: its friendly name, else its model, else "A disk".</summary>
        internal static string DiskName(string friendlyName, string model)
        {
            string name = string.IsNullOrWhiteSpace(friendlyName) ? model : friendlyName;
            return string.IsNullOrWhiteSpace(name) ? "A disk" : name.Trim();
        }

        /// <summary>
        /// A disk's model from SMART's instance name, "SCSI\Disk&amp;Ven_Samsung&amp;Prod_SSD_860\4&amp;..._0": "Samsung SSD 860".
        /// The name as it is when it doesn't look like that.
        /// </summary>
        internal static string SmartName(string instance)
        {
            if (string.IsNullOrWhiteSpace(instance)) return "A disk";
            string[] parts = instance.Split('\\');
            if (parts.Length < 2) return instance.Trim();
            List<string> words = new List<string>();
            foreach (string piece in parts[1].Split('&'))
            {
                if (piece.StartsWith("Ven_", StringComparison.OrdinalIgnoreCase) || piece.StartsWith("Prod_", StringComparison.OrdinalIgnoreCase))
                {
                    string word = piece.Substring(piece.IndexOf('_') + 1).Replace('_', ' ').Trim();
                    if (word.Length > 0) words.Add(word);
                }
            }
            return words.Count == 0 ? instance.Trim() : string.Join(" ", words);
        }
    }

    /// <summary>
    /// A device's batteries: how many, and the full charge they hold now against what they were built to hold, from
    /// the batteries' own figures in root\wmi (Windows' battery report uses the same two). System Information's
    /// Overview and the Health Dashboard's Battery worn tile both read it here.
    /// </summary>
    internal sealed class BatteryHealth
    {
        /// <summary>Batteries Windows lists (Win32_Battery); 0 for a desktop or a VM.</summary>
        public int Count;
        /// <summary>The batteries' designed and full-charge capacities added up, in mWh; 0 when they don't report them.</summary>
        public double Designed, Full;

        /// <summary>Full charge as a share of design capacity, rounded down; null when either figure is missing.</summary>
        public int? Percent => HealthPercent(Designed, Full);

        internal static int? HealthPercent(double designed, double full) =>
            designed > 0 && full > 0 ? (int?)Math.Floor(full * 100 / designed) : null;

        /// <summary>Worn: holds less than this share of what it was built to hold. A battery without figures isn't counted.</summary>
        internal static bool IsWorn(double designed, double full, int wornPercent)
        {
            int? percent = HealthPercent(designed, full);
            return percent.HasValue && percent.Value < wornPercent;
        }

        /// <summary>
        /// Reads the device's batteries. The capacities need root\wmi, which some batteries don't fill in: then Designed
        /// and Full stay 0, and the count alone still answers "is there a battery".
        /// </summary>
        internal static BatteryHealth Read(string host, ManagementScope cimv2)
        {
            BatteryHealth battery = new BatteryHealth();
            foreach (ManagementObject each in Utility.SearchWMIToList(cimv2, "SELECT DeviceID FROM Win32_Battery"))
            {
                using (each) battery.Count++;
            }
            if (battery.Count == 0) return battery;
            try
            {
                ManagementScope wmi = Utility.GetWMIScope(host, "wmi");
                foreach (ManagementObject each in Utility.SearchWMIToList(wmi, "SELECT DesignedCapacity FROM BatteryStaticData"))
                {
                    using (each) battery.Designed += Convert.ToDouble(each["DesignedCapacity"] ?? 0, CultureInfo.InvariantCulture);
                }
                foreach (ManagementObject each in Utility.SearchWMIToList(wmi, "SELECT FullChargedCapacity FROM BatteryFullChargedCapacity"))
                {
                    using (each) battery.Full += Convert.ToDouble(each["FullChargedCapacity"] ?? 0, CultureInfo.InvariantCulture);
                }
            }
            catch (ManagementException)
            {
                // Some batteries don't report their capacities.
                battery.Designed = battery.Full = 0;
            }
            return battery;
        }

        /// <summary>"health 72% (holds 36,000 of the 50,000 mWh it was built for)", or null without the figures.</summary>
        public string HealthText() => Percent.HasValue
            ? string.Format(CultureInfo.CurrentCulture, "health {0}% (holds {1:N0} of the {2:N0} mWh it was built for)", Percent.Value, Full, Designed)
            : null;
    }
}
