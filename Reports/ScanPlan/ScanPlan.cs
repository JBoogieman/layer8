// The thinking behind New-ScanPlan.ps1: reads a vulnerability scan's CSV, boils it down to fixes, and works out from
// what the site knows what each device needs. No file is written, no site is read and nothing is changed here; the
// script feeds it. C# 5 only, because Windows PowerShell 5.1 compiles it as it starts.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace ScanPlanner
{
    /// <summary>One entry of scan-rules.json: a program or setting findings are about.</summary>
    public sealed class Rule
    {
        public string Name;
        public string Kind;                 // app, windows, office, upgrade or setting
        public string Do;
        public Regex Finding;
        public string[] Installed = new string[0];
        public Regex NotInstalled;
        public Regex[] App = new Regex[0];
        public Regex NotApp;
        public Regex VersionFromName;
        public bool Branches;

        public static Regex Pattern(string text)
        {
            return string.IsNullOrEmpty(text) ? null : new Regex(text, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        }
    }

    /// <summary>Version numbers as text that sorts: 8.0.22 comes after 8.0.9, and 1.1.1w after 1.1.1.</summary>
    public static class Versions
    {
        private const int Parts = 6;
        private static readonly Regex Number = new Regex(@"\d+(?:[._]\d+)+[a-z]?(?![a-z\d])", RegexOptions.IgnoreCase);
        private static readonly Regex OldJava = new Regex(@"^1\.([5-9])\.0(?:[._](\d+))?");

        /// <summary>Every version number in a piece of text, in order.</summary>
        public static List<string> In(string text)
        {
            List<string> found = new List<string>();
            if (string.IsNullOrEmpty(text)) return found;
            foreach (Match match in Number.Matches(text)) found.Add(Tidy(match.Value));
            return found;
        }

        /// <summary>Java's 1.8.0_471 is what Add/Remove Programs and newer findings call 8.0.471.</summary>
        public static string Tidy(string version)
        {
            Match java = OldJava.Match(version);
            return java.Success ? java.Groups[1].Value + ".0." + (java.Groups[2].Success ? java.Groups[2].Value : "0") : version;
        }

        public static string Key(string version)
        {
            string[] keys = new string[Parts];
            int count = 0;
            if (version != null)
            {
                foreach (Match part in Regex.Matches(version, @"\d+|[a-z]$", RegexOptions.IgnoreCase))
                {
                    if (count == Parts) break;
                    string text = part.Value;
                    if (!char.IsDigit(text[0])) text = (char.ToLowerInvariant(text[0]) - 'a' + 1).ToString(CultureInfo.InvariantCulture);
                    text = text.TrimStart('0');
                    keys[count++] = text.Length > 10 ? text.Substring(0, 10) : text.PadLeft(10, '0');
                }
            }
            while (count < Parts) keys[count++] = "0000000000";
            return string.Join(".", keys);
        }

        public static int Major(string version)
        {
            Match first = Regex.Match(version ?? "", @"\d+");
            int major;
            return first.Success && int.TryParse(first.Value, NumberStyles.None, CultureInfo.InvariantCulture, out major) ? major : -1;
        }

        /// <summary>143 or 143.0 for 143.0.7499.109: it could be the same version, but doesn't say.</summary>
        public static bool Short(string version, string full)
        {
            return version != null && full != null && full.StartsWith(version.TrimEnd('.') + ".", StringComparison.Ordinal);
        }
    }

    /// <summary>A CSV file, a row at a time: quotes, line breaks inside quotes, and commas, semicolons or tabs.</summary>
    public sealed class CsvFile : IDisposable
    {
        private readonly StreamReader reader;
        private readonly char[] buffer = new char[65536];
        private readonly StringBuilder field = new StringBuilder();
        private int length;
        private int position;
        private char separator = ',';

        public List<string> Header { get; private set; }

        public CsvFile(string path)
        {
            // Shared, so a file that's open in Excel can still be read.
            reader = new StreamReader(new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete), Encoding.UTF8, true);
            string start = Peek();
            separator = new[] { ',', ';', '\t' }.OrderByDescending(c => start.Count(x => x == c)).First();
            // Title lines above the column names have fewer than two cells; Excel's own "sep=," line does too.
            List<string> row;
            do { row = Next(); }
            while (row != null && (row.Count(cell => cell.Trim().Length > 0) < 2 || row[0].StartsWith("sep=", StringComparison.OrdinalIgnoreCase)));
            Header = row == null ? new List<string>() : row.Select(cell => cell.Trim()).ToList();
        }

        public void Dispose()
        {
            reader.Dispose();
        }

        private string Peek()
        {
            Fill();
            return new string(buffer, 0, Math.Min(length, 8192));
        }

        private bool Fill()
        {
            length = reader.Read(buffer, 0, buffer.Length);
            position = 0;
            return length > 0;
        }

        private int Read()
        {
            if (position >= length && !Fill()) return -1;
            return buffer[position++];
        }

        private int Look()
        {
            if (position >= length && !Fill()) return -1;
            return buffer[position];
        }

        /// <summary>The next row's cells, or null at the end of the file. Empty lines are skipped.</summary>
        public List<string> Next()
        {
            List<string> row = new List<string>();
            bool quoted = false, any = false;
            field.Length = 0;
            while (true)
            {
                int next = Read();
                if (next < 0)
                {
                    if (!any) return null;
                    row.Add(field.ToString());
                    return row;
                }
                char c = (char)next;
                if (quoted)
                {
                    if (c != '"') field.Append(c);
                    else if (Look() == '"') { Read(); field.Append('"'); }
                    else quoted = false;
                }
                else if (c == '"' && field.Length == 0) { quoted = true; any = true; }
                else if (c == separator) { row.Add(field.ToString()); field.Length = 0; any = true; }
                else if (c == '\n' || c == '\r')
                {
                    if (!any) continue;
                    row.Add(field.ToString());
                    return row;
                }
                else { field.Append(c); any = true; }
            }
        }
    }

    /// <summary>A device as the site knows it.</summary>
    public sealed class Device
    {
        public int Id;
        public string Name;
        public bool Client;
        public bool Active;
        public string Build;
        public string LastContact;
    }

    public enum State
    {
        Todo, Failing, Waiting, Installed, OwnCopy, NotSeen, Fixed, NotFound, NoClient, NotActive
    }

    /// <summary>One device that needs one fix.</summary>
    public sealed class Hit
    {
        public string Name;
        public Device Device;
        public State State;
        public string Detail = "";
        public string Installed = "";
        public string Target;
        public string TargetKey = "";
        public bool Over;
        public bool Own;
        public int Family;
        public int Patch;
        public bool PatchUnknown;
        public int Severity;
        public bool Exploited;
        public bool New;
        public string Why;                  // why its install fails
    }

    public sealed class Status
    {
        public int Value;                   // AppStatusType: 1 installed, 3 requirements not met, 5 failed, anything else not yet
        public bool Required;
        public uint Error;
        public string Collection;
    }

    /// <summary>An application, package or update of the site that carries a program.</summary>
    public sealed class Software
    {
        public string Kind;                 // application, package or update
        public string Name;
        public string Version;
        public string VersionKey;
        public string Id;
        public bool Deployed;
        public bool Read;                   // its deployments' status has been read
        public Dictionary<int, Status> Statuses = new Dictionary<int, Status>();
    }

    public sealed class Program
    {
        public string Name;
        public string Version;
        public string Key;
    }

    /// <summary>What the site has about one program: who has it installed, and what could deploy it.</summary>
    public sealed class Product
    {
        public string Name;
        public Rule Rule;
        public string[] Installed;
        public Dictionary<int, List<Program>> Programs = new Dictionary<int, List<Program>>();
        public List<Software> Software = new List<Software>();
    }

    /// <summary>One line of the plan.</summary>
    public sealed class Fix
    {
        public int Number;
        public string Name;                 // stays the same from week to week, so runs can be compared
        public string Kind;
        public Product Product;
        public string Version;
        public string VersionKey = "";
        public bool Over;
        public int Major = -1;
        public string Do;
        public int Severity;
        public bool Ransomware;
        public DateTime? Due;
        public HashSet<string> Cves = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        public HashSet<string> ExploitedCves = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        public bool Exploited;
        public SortedSet<string> Findings = new SortedSet<string>(StringComparer.OrdinalIgnoreCase);
        public Dictionary<string, Hit> Hits = new Dictionary<string, Hit>(StringComparer.OrdinalIgnoreCase);
        public List<Software> Ready = new List<Software>();
        public Software Best;               // what to deploy
        public Software Older;              // the newest the site has, when that's not new enough
        public Software Unsure;             // its version isn't known well enough to say
        public int[] Counts = new int[10];
        public int Open;
        public int New, Still, Gone;
        public bool PastDue;
        public string Action;
        public List<Step> Steps = new List<Step>();

        public string Title
        {
            get { return Version == null ? Name : Program + (Over ? " newer than " : " ") + Version; }
        }

        /// <summary>The program without its branch, for next to a version: .NET 8.0.22, not .NET 8 8.0.22.</summary>
        public string Program
        {
            get { return Major < 0 ? Name : Product.Name; }
        }

        public int Count(State state) { return Counts[(int)state]; }
    }

    /// <summary>A sentence of a fix, and the devices it's about.</summary>
    public sealed class Step
    {
        public string Action;
        public string Text;
        public State[] States;
        public int Count;
        public string List;                 // the list file the script wrote for it
    }

    public sealed class ExploitedFlaw
    {
        public DateTime Due;
        public bool Ransomware;
    }

    public sealed class Planner
    {
        /// <summary>A finding as the scan reports it, before findings become fixes.</summary>
        private sealed class Finding
        {
            public string Name;
            public string Solution = "";
            public int Severity;
            public bool Exploited;
            public HashSet<string> Cves = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            public Dictionary<string, FoundOn> Devices = new Dictionary<string, FoundOn>(StringComparer.OrdinalIgnoreCase);
        }

        private sealed class FoundOn
        {
            public List<string> Targets;
            public bool Over;
            public int Paths, OwnPaths;
            public int Family, Patch;
        }

        // Column names with everything but letters and digits taken out, best first.
        private static readonly string[] HostNames =
        {
            "netbiosname", "netbios", "assetnetbiosname", "dnsname", "fqdn", "assetfqdn", "assethostname", "hostname", "assetname", "asset", "host", "computername",
            "computer", "devicename", "device", "machinename", "servername", "system", "ipaddress", "assetipv4", "assetdisplayipv4address", "ip",
        };
        private static readonly string[] NameNames = { "pluginname", "definitionname", "name", "finding", "findingname", "vulnerabilityname", "vulnerability", "vulnerabilitytitle", "title" };
        private static readonly string[] CveNames = { "cve", "cves", "definitioncve", "cveid", "cveids" };
        private static readonly string[] SolutionNames = { "solution", "definitionsolution", "stepstoremediate", "remediation" };
        private static readonly string[] OutputNames = { "pluginoutput", "output", "plugintext", "results", "evidence" };
        private static readonly string[] SeverityNames = { "risk", "severity", "definitionseverity", "riskfactor" };
        private static readonly string[] StateNames = { "state", "vulnerabilitystate", "vulnstate", "status" };
        private static readonly string[] ExploitedNames = { "cisakev", "inthecisakevcatalog", "knownexploited", "cisaknownexploited" };

        private static readonly Regex FixedLine = Rule.Pattern(@"^[ \t]*(?:Fixed|Should be|Minimum(?: fixed)?|Recommended|Patched)\b[^:\r\n]{0,30}:[ \t]*(.+)$");
        private static readonly Regex InstalledLine = Rule.Pattern(@"^[ \t]*(?:(?:Installed|Remote|Current|Detected|Reported|Product|Running|File)[ \t]+)?(?:version|build|file version|product version)[ \t]*:[ \t]*(.+)$");
        private static readonly Regex PathLine = Rule.Pattern(@"^[ \t]*(?:Path|File ?name|Location|Install(?:ed)? (?:path|location))[ \t]*:[ \t]*(.+)$");
        private static readonly Regex OwnPath = Rule.Pattern(@"^[a-z]:\\Users\\(?!Public\\|All Users\\)");
        private static readonly Regex WindowsBuild = Rule.Pattern(@"\b10\.0\.(\d{5})\.(\d+)\b");
        private static readonly Regex Below = Rule.Pattern(@"(<=|<|prior to|before)\s*(?:version\s*)?v?\d");
        private static readonly Regex UpgradeTo = Rule.Pattern(@"(?:upgrade|update) to .{0,80}?(\d+(?:\.\d+)+[a-z]?)\b");
        private static readonly Regex Dead = Rule.Pattern(@"\b(?:Unsupported|SEoL|End[ -]of[ -]Life|End[ -]of[ -]Support|no longer supported)\b");
        private static readonly Regex Cve = Rule.Pattern(@"CVE-\d{4}-\d{4,}");
        private static readonly Regex Address = Rule.Pattern(@"^(?:\d{1,3}\.){3}\d{1,3}$|^[0-9a-f]*:[0-9a-f:]+$");

        private readonly List<Rule> rules;
        private readonly Dictionary<string, ExploitedFlaw> exploited;
        private readonly Dictionary<uint, string> errors;
        private readonly Dictionary<string, Finding> findings = new Dictionary<string, Finding>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, Device> devices = new Dictionary<string, Device>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, Product> products = new Dictionary<string, Product>(StringComparer.OrdinalIgnoreCase);

        public List<Fix> Fixes = new List<Fix>();
        public HashSet<string> ScannedDevices = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        public List<string> Header = new List<string>();
        public string HostColumns = "", FindingColumn = "";
        public int Rows, SkippedInfo, SkippedFixed, SkippedNoDevice;
        public List<string> GoneFixes = new List<string>();
        public int GoneDevices;              // devices of fixes that are gone altogether
        public bool Compared;

        public Planner(IEnumerable<Rule> rules, Dictionary<string, ExploitedFlaw> exploited, Dictionary<uint, string> errors)
        {
            this.rules = rules.ToList();
            this.exploited = exploited;
            this.errors = errors;
        }

        public ICollection<Product> Products { get { return products.Values; } }

        // ---- 1. The scan file ----

        private static string Plain(string column)
        {
            return new string(column.ToLowerInvariant().Where(char.IsLetterOrDigit).ToArray());
        }

        private static List<int> Find(List<string> header, string[] names)
        {
            List<string> plain = header.Select(Plain).ToList();
            return names.Select(name => plain.IndexOf(name)).Where(index => index >= 0).Distinct().ToList();
        }

        private static int First(List<string> header, string[] names)
        {
            List<int> found = Find(header, names);
            return found.Count == 0 ? -1 : found[0];
        }

        private static string Cell(List<string> row, int index)
        {
            return index >= 0 && index < row.Count ? row[index].Trim() : "";
        }

        /// <summary>LAB\PC1, PC1.lab.local and PC1 are the same device. Windows names are 15 characters at most.</summary>
        public static string ShortName(string name)
        {
            name = (name ?? "").Trim();
            if (Address.IsMatch(name)) return name;
            int slash = name.LastIndexOf('\\');
            if (slash >= 0) name = name.Substring(slash + 1);
            int dot = name.IndexOf('.');
            if (dot > 0) name = name.Substring(0, dot);
            if (name.Length > 15) name = name.Substring(0, 15);
            return name.ToUpperInvariant();
        }

        /// <summary>4 critical to 1 low, 0 for one that's only information, -1 when the file doesn't say.</summary>
        private static int SeverityOf(string text)
        {
            switch (text.ToLowerInvariant())
            {
                case "4": case "critical": return 4;
                case "3": case "high": return 3;
                case "2": case "medium": return 2;
                case "1": case "low": return 1;
                case "0": case "info": case "informational": case "none": return 0;
                default: return -1;
            }
        }

        /// <summary>Reads the file. Returns null, or what's wrong with it.</summary>
        public string Load(string path, string hostColumn)
        {
            using (CsvFile file = new CsvFile(path))
            {
                Header = file.Header;
                if (Header.Count == 0) return "The file is empty.";
                List<int> hosts = Find(Header, HostNames);
                if (!string.IsNullOrEmpty(hostColumn))
                {
                    int chosen = Header.FindIndex(column => string.Equals(column, hostColumn.Trim(), StringComparison.OrdinalIgnoreCase));
                    if (chosen < 0) return "There's no column named '" + hostColumn + "'.";
                    hosts = new List<int> { chosen };
                }
                if (hosts.Count == 0) return "None of the columns looks like the device's name. Say which one is with -HostColumn.";
                int name = First(Header, NameNames), cve = First(Header, CveNames), solution = First(Header, SolutionNames), output = First(Header, OutputNames);
                int severity = First(Header, SeverityNames), state = First(Header, StateNames), known = First(Header, ExploitedNames);
                if (hosts.Contains(name)) name = -1;
                if (name < 0 && cve < 0) return "None of the columns looks like the finding's name or its CVE.";
                HostColumns = string.Join(", ", hosts.Select(index => Header[index]));
                FindingColumn = Header[name >= 0 ? name : cve];

                List<string> row;
                while ((row = file.Next()) != null)
                {
                    Rows++;
                    string stateText = Cell(row, state).ToLowerInvariant();
                    if (stateText == "fixed" || stateText == "remediated" || stateText == "closed") { SkippedFixed++; continue; }
                    int level = SeverityOf(Cell(row, severity));
                    if (level == 0) { SkippedInfo++; continue; }
                    string title = Cell(row, name);
                    if (title.Length == 0) title = Cell(row, cve);

                    string device = "";
                    foreach (int index in hosts)
                    {
                        string found = Cell(row, index);
                        if (found.Length == 0) continue;
                        found = ShortName(found);
                        bool address = Address.IsMatch(found);
                        if (device.Length == 0 || !address) device = found;
                        if (!address) break;
                    }
                    if (device.Length == 0 || title.Length == 0) { SkippedNoDevice++; continue; }
                    ScannedDevices.Add(device);

                    Finding finding;
                    if (!findings.TryGetValue(title, out finding)) findings[title] = finding = new Finding { Name = title, Severity = -1 };
                    if (finding.Solution.Length == 0) finding.Solution = Cell(row, solution);
                    if (level > finding.Severity) finding.Severity = level;
                    foreach (Match match in Cve.Matches(Cell(row, cve))) finding.Cves.Add(match.Value.ToUpperInvariant());
                    string flag = Cell(row, known).ToLowerInvariant();
                    if (flag == "yes" || flag == "true" || flag == "1") finding.Exploited = true;

                    FoundOn on;
                    bool firstRow = !finding.Devices.TryGetValue(device, out on);
                    if (firstRow) finding.Devices[device] = on = new FoundOn();
                    string text = Cell(row, output);
                    // A finding with several CVEs comes as a row each, with the same output.
                    if (text.Length > 0 && (firstRow || on.Targets == null)) ReadOutput(text, on);
                }
            }
            return findings.Count == 0 && Rows == 0 ? "The file has column names but no rows." : null;
        }

        /// <summary>What the scanner saw on the device: the version it has, the one it should have, and where.</summary>
        private static void ReadOutput(string output, FoundOn on)
        {
            List<string> installed = new List<string>();
            foreach (Match line in Lines(InstalledLine, output)) installed.AddRange(Versions.In(line.Groups[1].Value).Take(1));
            int block = 0;
            foreach (Match line in Lines(FixedLine, output))
            {
                Match windows = WindowsBuild.Match(line.Groups[1].Value);
                if (windows.Success)
                {
                    on.Family = Family(int.Parse(windows.Groups[1].Value, CultureInfo.InvariantCulture));
                    on.Patch = Math.Max(on.Patch, int.Parse(windows.Groups[2].Value, CultureInfo.InvariantCulture));
                }
                List<string> offered = Versions.In(line.Groups[1].Value);
                if (offered.Count == 0) { block++; continue; }
                if (on.Targets == null) on.Targets = new List<string>();
                on.Targets.Add(Choose(offered, block < installed.Count ? installed[block] : null));
                if (line.Groups[1].Value.IndexOf("greater than", StringComparison.OrdinalIgnoreCase) >= 0) on.Over = true;
                block++;
            }
            foreach (Match line in Lines(PathLine, output))
            {
                on.Paths++;
                if (OwnPath.IsMatch(line.Groups[1].Value)) on.OwnPaths++;
            }
        }

        private static IEnumerable<Match> Lines(Regex pattern, string text)
        {
            foreach (string line in text.Split('\n'))
            {
                Match match = pattern.Match(line.TrimEnd('\r'));
                if (match.Success) yield return match;
            }
        }

        /// <summary>"8.0.22 / 9.0.11": the one for the version it has, or else the newest.</summary>
        private static string Choose(List<string> offered, string installed)
        {
            string same = installed == null ? null : offered.FirstOrDefault(v => Versions.Major(v) == Versions.Major(installed));
            return same ?? offered.OrderByDescending(Versions.Key, StringComparer.Ordinal).First();
        }

        /// <summary>Windows releases that take the same update, and so share the number after the build.</summary>
        public static int Family(int build)
        {
            if (build >= 19041 && build <= 19045) return 19041;
            if (build == 22631) return 22621;
            if (build == 26200 || build == 26300) return 26100;
            return build;
        }

        // ---- 2. Findings to fixes ----

        /// <summary>"Curl 7.84 &lt;= 8.2.1 Header DoS" is about Curl.</summary>
        private static string ProgramOf(string finding)
        {
            string name = Regex.Replace(finding, @"\s*\((?:Chromium|Windows|Win|credentialed check|x64|x86|uncredentialed check)[^)]*\)", " ", RegexOptions.IgnoreCase);
            name = Regex.Replace(name, @"^Security Updates? for\s+", "", RegexOptions.IgnoreCase);
            name = Dead.Replace(name, " ");
            // A version ends the name: "7.84 <=", "5.x <", "< 8". A plain number before other words stays ("Visual C++ 2015 x64").
            name = Regex.Replace(name, @"\s*(?:\bversions?\s+)?(?:\bv?\d+(?:\.(?:\d+|x))+[a-z]?\s*|\b\d+\s+)?(?:/|<|\bprior to\b|\bbefore\b).*$", "", RegexOptions.IgnoreCase);
            name = Regex.Replace(name, @"\s+v?\d+(?:\.(?:\d+|x))+.*$", "", RegexOptions.IgnoreCase);
            name = Regex.Replace(name, @"\s*(?:\bMultiple\b|\bVulnerabilit|\bRCE\b|\bDoS\b|\bRemote Code\b|\bInformation Disclosure\b|\bPrivilege Escalation\b|\bElevation of\b|\bInstalled\b|\bDetection\b|\bVersion\b|\bSecurity Update\b|\().*$", "", RegexOptions.IgnoreCase);
            return Regex.Replace(name, @"\s+", " ").Trim(' ', '-', ':', ',', '.');
        }

        private Product ProductFor(Rule rule, string name)
        {
            string key = rule == null ? name : rule.Name;
            Product product;
            if (!products.TryGetValue(key, out product))
            {
                product = new Product { Name = key, Rule = rule, Installed = rule == null ? new[] { name + "%" } : rule.Installed };
                products[key] = product;
            }
            return product;
        }

        private Fix FixFor(Dictionary<string, Fix> all, string name, string kind, Product product, Finding finding, string action)
        {
            Fix fix;
            if (!all.TryGetValue(name, out fix)) all[name] = fix = new Fix { Name = name, Kind = kind, Product = product, Do = action };
            fix.Findings.Add(finding.Name);
            fix.Severity = Math.Max(fix.Severity, finding.Severity);
            if (finding.Exploited) fix.Exploited = true;
            foreach (string cve in finding.Cves)
            {
                fix.Cves.Add(cve);
                ExploitedFlaw flaw;
                if (!exploited.TryGetValue(cve, out flaw)) continue;
                fix.Exploited = true;
                fix.ExploitedCves.Add(cve);
                if (flaw.Ransomware) fix.Ransomware = true;
                if (!fix.Due.HasValue || flaw.Due < fix.Due.Value) fix.Due = flaw.Due;
            }
            return fix;
        }

        private bool IsExploited(Finding finding)
        {
            return finding.Exploited || finding.Cves.Any(exploited.ContainsKey);
        }

        private Hit HitFor(Fix fix, string device, Finding finding, FoundOn on)
        {
            Hit hit;
            if (!fix.Hits.TryGetValue(device, out hit)) fix.Hits[device] = hit = new Hit { Name = device, Own = true };
            hit.Severity = Math.Max(hit.Severity, finding.Severity);
            if (IsExploited(finding)) hit.Exploited = true;
            // Its own copy only when every place the scan names is in somebody's profile.
            if (on.Paths == 0 || on.OwnPaths < on.Paths) hit.Own = false;
            return hit;
        }

        private static string FirstSentence(string text)
        {
            text = Regex.Replace(text ?? "", @"\s+", " ").Trim();
            if (text.Length == 0 || text.Equals("n/a", StringComparison.OrdinalIgnoreCase)) return null;
            Match end = Regex.Match(text, @"^.{20,240}?[.!](?=\s|$)");
            if (end.Success) return end.Value;
            return text.Length > 240 ? text.Substring(0, 237).TrimEnd() + "..." : text;
        }

        public void Boil()
        {
            Dictionary<string, Fix> all = new Dictionary<string, Fix>(StringComparer.OrdinalIgnoreCase);
            List<KeyValuePair<Finding, Product>> noVersion = new List<KeyValuePair<Finding, Product>>();
            foreach (Finding finding in findings.Values)
            {
                Rule rule = rules.FirstOrDefault(r => r.Finding.IsMatch(finding.Name));
                string kind = rule == null ? "app" : rule.Kind;
                if (kind == "app" && Dead.IsMatch(finding.Name))
                {
                    string dead = rule == null ? ProgramOf(finding.Name) : rule.Name;
                    if (dead.Length < 2) dead = finding.Name;
                    Fix old = FixFor(all, dead + ", no longer supported", "upgrade", ProductFor(rule, dead), finding, "It gets no more fixes. Remove it, or move to a version that's still supported.");
                    foreach (KeyValuePair<string, FoundOn> on in finding.Devices) HitFor(old, on.Key, finding, on.Value);
                    continue;
                }
                if (kind == "windows") { BoilWindows(all, finding, rule); continue; }
                if (kind != "app")
                {
                    Fix other = FixFor(all, rule.Name, kind, null, finding, rule.Do);
                    foreach (KeyValuePair<string, FoundOn> on in finding.Devices) HitFor(other, on.Key, finding, on.Value);
                    continue;
                }

                // A program: from here on it takes a version. The device's own output says it best, then the finding's name, then its solution.
                string fromName = null;
                bool overName = false;
                Match below = Below.Match(finding.Name);
                if (below.Success)
                {
                    List<string> named = Versions.In(finding.Name.Substring(below.Index));
                    if (named.Count == 0)
                    {
                        // "Some Program < 8"
                        Match whole = Regex.Match(finding.Name.Substring(below.Index + below.Groups[1].Length), @"\d+");
                        if (whole.Success) named.Add(whole.Value);
                    }
                    if (named.Count > 0) fromName = Choose(named, null);
                    overName = below.Groups[1].Value == "<=";
                }
                if (fromName == null)
                {
                    Match upgrade = UpgradeTo.Match(finding.Solution);
                    if (upgrade.Success) fromName = Versions.Tidy(upgrade.Groups[1].Value);
                }
                bool any = fromName != null || finding.Devices.Values.Any(on => on.Targets != null);
                string program = rule == null ? ProgramOf(finding.Name) : rule.Name;
                if (rule == null && (!any || program.Length < 2))
                {
                    Fix setting = FixFor(all, finding.Name, "setting", null, finding, FirstSentence(finding.Solution) ?? "Read the finding: the scan gives no version that fixes it.");
                    foreach (KeyValuePair<string, FoundOn> on in finding.Devices) HitFor(setting, on.Key, finding, on.Value);
                    continue;
                }
                Product product = ProductFor(rule, program);
                if (!any) { noVersion.Add(new KeyValuePair<Finding, Product>(finding, product)); continue; }
                foreach (KeyValuePair<string, FoundOn> on in finding.Devices)
                {
                    bool own = on.Value.Targets != null;
                    if (!own && fromName == null) fromName = finding.Devices.Values.Where(d => d.Targets != null).SelectMany(d => d.Targets).OrderByDescending(Versions.Key, StringComparer.Ordinal).First();
                    foreach (string target in own ? on.Value.Targets.Distinct() : new[] { fromName })
                    {
                        bool branches = rule != null && rule.Branches;
                        int major = Versions.Major(target);
                        Fix fix = FixFor(all, branches ? product.Name + " " + major : product.Name, "app", product, finding, null);
                        if (branches) fix.Major = major;
                        Hit hit = HitFor(fix, on.Key, finding, on.Value);
                        string key = Versions.Key(target);
                        bool over = own ? on.Value.Over : overName;
                        int newer = string.CompareOrdinal(key, hit.TargetKey);
                        if (newer > 0) { hit.Target = target; hit.TargetKey = key; hit.Over = over; }
                        else if (newer == 0 && over) hit.Over = true;
                        newer = string.CompareOrdinal(key, fix.VersionKey);
                        if (newer > 0) { fix.Version = target; fix.VersionKey = key; fix.Over = over; }
                        else if (newer == 0 && over) fix.Over = true;
                    }
                }
            }

            // A finding with no version anywhere joins the fix the same program already has.
            foreach (KeyValuePair<Finding, Product> pair in noVersion)
            {
                List<Fix> same = all.Values.Where(fix => fix.Kind == "app" && fix.Product == pair.Value && fix.Version != null).OrderByDescending(fix => fix.VersionKey, StringComparer.Ordinal).ToList();
                foreach (KeyValuePair<string, FoundOn> on in pair.Key.Devices)
                {
                    Fix joined = same.FirstOrDefault(fix => fix.Hits.ContainsKey(on.Key)) ?? same.FirstOrDefault();
                    string name = joined == null ? pair.Value.Name : joined.Name;
                    HitFor(FixFor(all, name, "app", pair.Value, pair.Key, null), on.Key, pair.Key, on.Value);
                }
            }
            foreach (Fix fix in all.Values.Where(f => f.Kind == "app" && f.Version != null))
            {
                foreach (Hit hit in fix.Hits.Values.Where(h => h.Target == null))
                {
                    hit.Target = fix.Version;
                    hit.TargetKey = fix.VersionKey;
                    hit.Over = fix.Over;
                }
            }
            Fixes = all.Values.ToList();
            findings.Clear();
        }

        private void BoilWindows(Dictionary<string, Fix> all, Finding finding, Rule rule)
        {
            Fix fix = FixFor(all, rule.Name, "windows", null, finding, rule.Do);
            // Some devices' output doesn't give the build it should be; the others with the same finding and release do.
            Dictionary<int, int> known = finding.Devices.Values.Where(on => on.Family > 0).GroupBy(on => on.Family).ToDictionary(g => g.Key, g => g.Max(on => on.Patch));
            foreach (KeyValuePair<string, FoundOn> on in finding.Devices)
            {
                Hit hit = HitFor(fix, on.Key, finding, on.Value);
                hit.Own = false;
                int family = on.Value.Family, patch = on.Value.Patch;
                Device device;
                int build, now;
                if (family == 0 && devices.TryGetValue(on.Key, out device) && BuildOf(device, out build, out now) && known.TryGetValue(Family(build), out patch)) family = Family(build);
                if (family == 0) { hit.PatchUnknown = true; continue; }
                hit.Family = family;
                hit.Patch = Math.Max(hit.Patch, patch);
            }
        }

        // ---- 3. What the site knows ----

        public void AddDevice(int id, string name, bool client, bool active, string build, string lastContact)
        {
            string key = ShortName(name);
            Device old;
            // An old record of a reinstalled device has the same name; the one with a working client is the real one.
            if (devices.TryGetValue(key, out old) && (old.Client ? 2 : 0) + (old.Active ? 1 : 0) >= (client ? 2 : 0) + (active ? 1 : 0)) return;
            devices[key] = new Device { Id = id, Name = name, Client = client, Active = active, Build = build, LastContact = lastContact };
        }

        private static bool BuildOf(Device device, out int build, out int patch)
        {
            build = patch = 0;
            Match match = WindowsBuild.Match(device.Build ?? "");
            return match.Success && int.TryParse(match.Groups[1].Value, out build) && int.TryParse(match.Groups[2].Value, out patch);
        }

        public void AddProgram(Product product, int id, string name, string version)
        {
            Rule rule = product.Rule;
            if (rule != null && rule.NotInstalled != null && rule.NotInstalled.IsMatch(name)) return;
            if (rule != null && rule.VersionFromName != null)
            {
                Match match = rule.VersionFromName.Match(name);
                if (match.Success) version = string.Join(".0.", match.Groups.Cast<Group>().Skip(1).Where(g => g.Success).Select(g => g.Value));
            }
            List<Program> programs;
            if (!product.Programs.TryGetValue(id, out programs)) product.Programs[id] = programs = new List<Program>();
            if (!programs.Any(p => p.Version == version)) programs.Add(new Program { Name = name, Version = version, Key = Versions.Key(version) });
        }

        /// <summary>An application, package or update of the site: kept for each program whose name it has.</summary>
        public void AddSoftware(string kind, string name, string version, string id, bool deployed)
        {
            if (string.IsNullOrWhiteSpace(name)) return;
            Software software = null;
            foreach (Product product in products.Values)
            {
                Rule rule = product.Rule;
                bool match = rule != null && rule.App.Length > 0
                    ? rule.App.All(word => word.IsMatch(name)) && (rule.NotApp == null || !rule.NotApp.IsMatch(name))
                    : Regex.IsMatch(name, @"(?<![A-Za-z0-9])" + Regex.Escape(product.Name) + @"(?![A-Za-z])", RegexOptions.IgnoreCase);
                if (!match) continue;
                if (software == null)
                {
                    string number = Versions.In(version).FirstOrDefault() ?? Versions.In(name).OrderByDescending(v => v.Length).FirstOrDefault();
                    if (number == null)
                    {
                        Match whole = Regex.Match(string.IsNullOrWhiteSpace(version) ? name : version, @"(?<![\w-])\d+(?![\w-])");
                        if (whole.Success) number = whole.Value;
                    }
                    software = new Software { Kind = kind, Name = name.Trim(), Version = number, VersionKey = Versions.Key(number), Id = id, Deployed = deployed };
                }
                product.Software.Add(software);
            }
        }

        /// <summary>Works out which of the site's applications, packages and updates are new enough for each fix.</summary>
        public void Match()
        {
            foreach (Fix fix in Fixes.Where(f => f.Kind == "app" && f.Version != null))
            {
                IEnumerable<Software> all = fix.Product.Software;
                foreach (Software software in all.OrderByDescending(s => s.VersionKey, StringComparer.Ordinal))
                {
                    if (software.Version == null || Versions.Short(software.Version, fix.Version)) { if (fix.Unsure == null) fix.Unsure = software; continue; }
                    // .NET 9 doesn't fix .NET 8, so a program with several branches needs an app for the same one.
                    if (fix.Major >= 0 && Versions.Major(software.Version) != fix.Major && fix.Product.Rule.VersionFromName != null) continue;
                    if (Reaches(software.VersionKey, fix.VersionKey, fix.Over)) fix.Ready.Add(software);
                    else if (fix.Older == null) fix.Older = software;
                }
                fix.Best = fix.Ready.OrderByDescending(s => s.Kind == "application" ? 2 : s.Kind == "update" ? 1 : 0)
                    .ThenByDescending(s => s.Deployed).ThenByDescending(s => s.VersionKey, StringComparer.Ordinal).FirstOrDefault();
            }
        }

        private static bool Reaches(string key, string target, bool over)
        {
            int compared = string.CompareOrdinal(key, target);
            return over ? compared > 0 : compared >= 0;
        }

        public void AddStatus(Software software, int id, int status, bool required, uint error, string collection)
        {
            Status old;
            if (!software.Statuses.TryGetValue(id, out old))
            {
                software.Statuses[id] = new Status { Value = status, Required = required, Error = error, Collection = collection };
                return;
            }
            // More than one row or deployment: installed beats failed beats waiting, and a required one beats an available one.
            if (Rank(status) > Rank(old.Value)) { old.Value = status; old.Collection = collection; old.Error = error; }
            if (required) old.Required = true;
            if (error != 0 && old.Error == 0) old.Error = error;
        }

        // ---- 4. What each device needs ----

        public void Judge(DateTime today)
        {
            foreach (Fix fix in Fixes)
            {
                foreach (Hit hit in fix.Hits.Values)
                {
                    Device device;
                    if (devices.TryGetValue(hit.Name, out device)) hit.Device = device;
                    hit.State = JudgeHit(fix, hit);
                    fix.Counts[(int)hit.State]++;
                }
                fix.Open = fix.Counts.Take((int)State.Fixed).Sum();
                fix.PastDue = fix.Open > 0 && fix.Due.HasValue && fix.Due.Value.Date < today.Date;
                Write(fix);
            }
            Fixes = Fixes.OrderByDescending(f => f.Open > 0).ThenByDescending(f => f.Exploited).ThenByDescending(f => f.PastDue).ThenByDescending(f => f.Severity)
                .ThenByDescending(f => f.Open).ThenByDescending(f => f.Hits.Count).ThenBy(f => f.Name, StringComparer.OrdinalIgnoreCase).ToList();
            for (int i = 0; i < Fixes.Count; i++) Fixes[i].Number = i + 1;
        }

        private State JudgeHit(Fix fix, Hit hit)
        {
            if (hit.Device == null) return State.NotFound;
            if (!hit.Device.Client) return State.NoClient;

            State found = State.Todo;
            if (fix.Kind == "windows")
            {
                int build, patch;
                if (BuildOf(hit.Device, out build, out patch))
                {
                    hit.Installed = build.ToString(CultureInfo.InvariantCulture) + "." + patch.ToString(CultureInfo.InvariantCulture);
                    // A device that moved to another release since the scan can't be compared.
                    if (!hit.PatchUnknown && hit.Family == Family(build) && patch >= hit.Patch) found = State.Fixed;
                }
            }
            else if (fix.Kind == "app" && fix.Product.Programs.Count > 0)
            {
                // With nobody in the site's inventory under this name, the name is what's wrong, so nothing is read into it.
                List<Program> programs;
                if (!fix.Product.Programs.TryGetValue(hit.Device.Id, out programs)) found = hit.Own ? State.OwnCopy : State.NotSeen;
                else
                {
                    List<Program> same = fix.Major < 0 ? programs : programs.Where(p => Versions.Major(p.Version) == fix.Major).ToList();
                    if (same.Count == 0) same = programs;
                    Program oldest = same.OrderBy(p => p.Key, StringComparer.Ordinal).First();
                    hit.Installed = oldest.Version;
                    if (hit.Target != null && !string.IsNullOrEmpty(oldest.Version) && Reaches(oldest.Key, hit.TargetKey, hit.Over)) found = hit.Own ? State.OwnCopy : State.Fixed;
                }
            }
            if (found == State.Fixed) return found;
            if (!hit.Device.Active) return State.NotActive;
            if (found == State.OwnCopy) return found;

            bool available = false;
            Status best = null;
            Software from = null;
            foreach (Software software in fix.Ready)
            {
                Status status;
                if (!software.Statuses.TryGetValue(hit.Device.Id, out status)) continue;
                if (Rank(status.Value) == 1 && !status.Required) { available = true; continue; }
                if (best == null || Rank(status.Value) > Rank(best.Value)) { best = status; from = software; }
            }
            if (best != null)
            {
                if (best.Value == 1) { hit.Detail = "'" + from.Name + "' reports it installed"; return State.Installed; }
                if (Rank(best.Value) > 1)
                {
                    hit.Why = best.Value == 3 ? "the application's requirements not met" : best.Error == 0 ? "no error code" : ErrorText(best.Error);
                    hit.Detail = "'" + from.Name + "': " + hit.Why;
                    return State.Failing;
                }
                hit.Detail = "'" + from.Name + "' is deployed through " + best.Collection;
                return State.Waiting;
            }
            if (available) hit.Detail = "Only available in Software Center";
            return found;
        }

        private static int Rank(int status)
        {
            return status == 1 ? 4 : status == 5 ? 3 : status == 3 ? 2 : 1;
        }

        private string ErrorText(uint error)
        {
            string words;
            string code = error < 65536 ? error.ToString(CultureInfo.InvariantCulture) : "0x" + error.ToString("X8", CultureInfo.InvariantCulture);
            return errors.TryGetValue(error, out words) ? code + " (" + words.TrimEnd('.') + ")" : code;
        }

        // ---- 5. The words ----

        public static string Devices(int count)
        {
            return count.ToString("N0", CultureInfo.InvariantCulture) + (count == 1 ? " device" : " devices");
        }

        private static string Quote(Software software)
        {
            return "the " + software.Kind + " '" + software.Name + "'" +
                (software.Version == null || software.Name.Contains(software.Version) ? "" : " (" + software.Version + ")");
        }

        private static void Add(Fix fix, string action, string text, params State[] states)
        {
            int count = states.Sum(state => fix.Count(state));
            if (count > 0) fix.Steps.Add(new Step { Action = action, Text = text, States = states, Count = count });
        }

        private void Write(Fix fix)
        {
            string todo = Devices(fix.Count(State.Todo));
            switch (fix.Kind)
            {
                case "windows": Add(fix, "Windows update", fix.Do + " " + todo + (fix.Count(State.Todo) == 1 ? " is" : " are") + " behind.", State.Todo); break;
                case "office": Add(fix, "Office update", fix.Do, State.Todo); break;
                case "upgrade": Add(fix, "Replace it", fix.Do, State.Todo); break;
                case "setting": Add(fix, "Setting", fix.Do, State.Todo); break;
                default:
                    string wanted = fix.Version == null ? "the newest " + fix.Name : fix.Program + (fix.Over ? " newer than " + fix.Version : " " + fix.Version + " or newer");
                    if (fix.Best != null)
                    {
                        int offered = fix.Hits.Values.Count(h => h.State == State.Todo && h.Detail.Length > 0);
                        Add(fix, "Deploy", "Deploy " + Quote(fix.Best) + " to " + todo + "." +
                            (offered == 0 ? "" : " " + (offered == fix.Count(State.Todo) ? (offered == 1 ? "It has" : "They all have") : offered.ToString("N0", CultureInfo.InvariantCulture) + (offered == 1 ? " of them has" : " of them have")) +
                                " it only as Available in Software Center: make it Required.") +
                            (fix.Best.Kind != "application" && fix.Best.Deployed ? " It's deployed already, but this plan can't see to whom: check that first." : ""), State.Todo);
                    }
                    else
                    {
                        string has = fix.Unsure != null ? " ConfigMgr has " + Quote(fix.Unsure) + ", which doesn't give its full version: check whether that's new enough."
                            : fix.Older != null ? " The newest in ConfigMgr is " + Quote(fix.Older) + "."
                            : fix.Product.Software.Count > 0 && fix.Version == null ? " ConfigMgr has " + Quote(fix.Product.Software.OrderByDescending(s => s.VersionKey, StringComparer.Ordinal).First()) + "."
                            : fix.Product.Software.Count > 0 ? " ConfigMgr has nothing for this version."
                            : " ConfigMgr has nothing by this name.";
                        Add(fix, "Package it", "Package " + wanted + ", then deploy it to " + todo + "." + has, State.Todo);
                    }
                    List<IGrouping<string, Hit>> failed = fix.Hits.Values.Where(h => h.State == State.Failing).GroupBy(h => h.Why).OrderByDescending(g => g.Count()).ToList();
                    string why = string.Join("; ", failed.Take(3).Select(g => g.Count().ToString("N0", CultureInfo.InvariantCulture) + " with " + g.Key));
                    Add(fix, "Retry", "It's deployed, but fails on " + Devices(fix.Count(State.Failing)) + ": " + why + (failed.Count > 3 ? "; and other errors" : "") + ". Fix the cause, then retry.", State.Failing);
                    Add(fix, "Wait", "It's deployed to " + Devices(fix.Count(State.Waiting)) + " that " + (fix.Count(State.Waiting) == 1 ? "hasn't" : "haven't") + " installed it yet. Still here next week? Check their maintenance windows and restarts.", State.Waiting);
                    Add(fix, "Wait", Devices(fix.Count(State.Installed)) + (fix.Count(State.Installed) == 1 ? " reports" : " report") + " the new version installed, but inventory doesn't show it yet. Still here next week? An old copy was left behind.", State.Installed);
                    Add(fix, "Look", Devices(fix.Count(State.OwnCopy)) + (fix.Count(State.OwnCopy) == 1 ? " has" : " have") + " it in somebody's own profile, where a normal deployment doesn't reach. Remove that copy, or let it update itself.", State.OwnCopy);
                    Add(fix, "Look", "Inventory doesn't show the program on " + Devices(fix.Count(State.NotSeen)) + ": removed since the scan, or a copy that isn't in Add/Remove Programs. Look at one before deploying.", State.NotSeen);
                    break;
            }
            // The action is what most of the open devices need; the steps say the rest.
            fix.Action = fix.Steps.Count > 0 ? fix.Steps.GroupBy(s => s.Action).OrderByDescending(g => g.Sum(s => s.Count)).First().Key
                : fix.Count(State.Fixed) > 0 ? "Looks fixed" : "Can't reach";
            Add(fix, "Looks fixed", "Inventory shows the fix on " + Devices(fix.Count(State.Fixed)) + ". Ask for a rescan.", State.Fixed);
            int away = fix.Count(State.NotFound) + fix.Count(State.NoClient) + fix.Count(State.NotActive);
            if (away > 0)
            {
                List<string> reasons = new List<string>();
                if (fix.Count(State.NotFound) > 0) reasons.Add(fix.Count(State.NotFound).ToString("N0", CultureInfo.InvariantCulture) + " not in ConfigMgr");
                if (fix.Count(State.NoClient) > 0) reasons.Add(fix.Count(State.NoClient).ToString("N0", CultureInfo.InvariantCulture) + " with no client");
                if (fix.Count(State.NotActive) > 0) reasons.Add(fix.Count(State.NotActive).ToString("N0", CultureInfo.InvariantCulture) + " with a client that stopped reporting");
                Add(fix, "Can't reach", "No deployment reaches " + Devices(away) + ": " + string.Join(", ", reasons) + ".", State.NotFound, State.NoClient, State.NotActive);
            }
        }

        public static string StateText(State state)
        {
            switch (state)
            {
                case State.Failing: return "Install failed";
                case State.Waiting: return "Deployed, not installed yet";
                case State.Installed: return "Reports it installed";
                case State.OwnCopy: return "In somebody's own profile";
                case State.NotSeen: return "Not in inventory";
                case State.Fixed: return "Looks fixed";
                case State.NotFound: return "Not in ConfigMgr";
                case State.NoClient: return "No client";
                case State.NotActive: return "Client stopped reporting";
                default: return "Needs it";
            }
        }

        // ---- 6. Compared with the last run ----

        /// <summary>Reads the last run's devices.csv: which device had which fix open.</summary>
        public void Compare(string devicesCsv)
        {
            Dictionary<string, HashSet<string>> last = new Dictionary<string, HashSet<string>>(StringComparer.OrdinalIgnoreCase);
            using (CsvFile file = new CsvFile(devicesCsv))
            {
                int fix = file.Header.IndexOf("Fix"), device = file.Header.IndexOf("Device");
                if (fix < 0 || device < 0) return;
                List<string> row;
                while ((row = file.Next()) != null)
                {
                    HashSet<string> had;
                    string name = Cell(row, fix);
                    if (!last.TryGetValue(name, out had)) last[name] = had = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    had.Add(Cell(row, device));
                }
            }
            foreach (Fix fix in Fixes)
            {
                HashSet<string> had;
                if (!last.TryGetValue(CsvText(fix.Name), out had)) had = new HashSet<string>();
                foreach (Hit hit in fix.Hits.Values)
                {
                    hit.New = !had.Contains(hit.Name);
                    if (hit.New) fix.New++; else fix.Still++;
                }
                fix.Gone = had.Count - fix.Still;
                last.Remove(CsvText(fix.Name));
            }
            GoneFixes = last.OrderByDescending(p => p.Value.Count).Select(p => p.Key + " (" + Devices(p.Value.Count) + ")").ToList();
            GoneDevices = last.Values.Sum(had => had.Count);
            Compared = true;
        }

        /// <summary>Text from a scan that starts like a formula would run in Excel; a quote in front keeps it text.</summary>
        public static string CsvText(string text)
        {
            text = text ?? "";
            return text.Length > 0 && "=+-@\t\r".IndexOf(text[0]) >= 0 ? "'" + text : text;
        }

        public static string CsvRow(params object[] cells)
        {
            return string.Join(",", cells.Select(cell => "\"" + CsvText(Convert.ToString(cell, CultureInfo.InvariantCulture)).Replace("\"", "\"\"") + "\""));
        }

        /// <summary>Every device and fix, the way Excel and the next run read it.</summary>
        public IEnumerable<string> DeviceRows()
        {
            yield return CsvRow("Fix", "Version wanted", "Device", "What it needs", "State", "Version it has", "Detail", "Severity", "Known exploited", "New this time", "Last contact");
            foreach (Fix fix in Fixes)
            {
                foreach (Hit hit in fix.Hits.Values.OrderBy(h => h.State).ThenBy(h => h.Name, StringComparer.OrdinalIgnoreCase))
                {
                    Step step = fix.Steps.First(s => s.States.Contains(hit.State));
                    yield return CsvRow(fix.Name, hit.Target == null ? "" : (hit.Over ? "newer than " : "") + hit.Target, hit.Name, step.Action, StateText(hit.State), hit.Installed, hit.Detail,
                        SeverityText(hit.Severity), hit.Exploited ? "Yes" : "", Compared && hit.New ? "Yes" : "", hit.Device == null ? "" : hit.Device.LastContact);
                }
            }
        }

        public static string SeverityText(int severity)
        {
            return severity == 4 ? "Critical" : severity == 3 ? "High" : severity == 2 ? "Medium" : severity == 1 ? "Low" : "";
        }

        /// <summary>The devices of a step, by the name ConfigMgr knows them by.</summary>
        public static string[] Names(Fix fix, Step step)
        {
            return fix.Hits.Values.Where(h => step.States.Contains(h.State)).Select(h => h.Device == null ? h.Name : h.Device.Name).OrderBy(n => n, StringComparer.OrdinalIgnoreCase).ToArray();
        }
    }
}
