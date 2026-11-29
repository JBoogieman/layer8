using System.Xml.Linq;

namespace Layer8.DriverManager
{
    internal class HPDriverPackage : Package
    {
        private readonly XElement packageObject;

        public string VersionShort { get; private set; }
        public string Url { get; private set; }
        public string ReleaseNotesUrl { get; private set; }
        /// <summary>Download size in bytes.</summary>
        public double Size { get; private set; }
        public XElement SoftPaq { get; set; }

        public HPDriverPackage(XElement pack)
        {
            packageObject = pack;

            Name = packageObject.Element("SystemName").Value;
            Model = Name.TrimStart("HP").TrimEnd("PC").Trim().Split('(')[0];
        }

        public void ProcessSoftPaq()
        {
            Size = double.Parse(SoftPaq.Element("Size").Value);
            Version = SoftPaq.Element("Version").Value;
            VersionShort = Version.TrimEnd("A 1").Trim();
            VersionFile = Version + ".version";
            Url = SoftPaq.Element("Url").Value;
            ReleaseNotesUrl = SoftPaq.Element("ReleaseNotesUrl").Value;
        }

        /// <summary>
        /// The command line that has an HP SoftPaq unpack itself into folder, silently and without installing:
        /// /s /e /f, from the usage text of HP's Softpaq Wrapper (hpsoftpaqwrapper.exe), which current HP driver
        /// packs are. Given the older -pdf -f "folder" -s -e that Layer8 passed before, the wrapper (sp113140 and
        /// sp152173, November 29, 2026) ran, unpacked nothing and exited.
        /// </summary>
        public static string ExtractArguments(string folder)
        {
            // No trailing backslash: a backslash right before the closing quote would escape the quote.
            return string.Format("/s /e /f \"{0}\"", folder.TrimEnd('\\', '/'));
        }
    }
}

static class StringTrimExtension
{
    public static string TrimStart(this string value, string toTrim)
    {
        if (value.StartsWith(toTrim))
        {
            int startIndex = toTrim.Length;
            return value.Substring(startIndex);
        }
        return value;
    }

    public static string TrimEnd(this string value, string toTrim)
    {
        if (value.EndsWith(toTrim))
        {
            int startIndex = toTrim.Length;
            return value.Substring(0, value.Length - startIndex);
        }
        return value;
    }
}
