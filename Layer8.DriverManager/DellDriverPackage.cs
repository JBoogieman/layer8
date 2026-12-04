using System;
using System.Linq;
using System.Xml.Linq;

namespace Layer8.DriverManager
{
    internal class DellDriverPackage : Package
    {
        private readonly XElement packageObject;
        private readonly XNamespace ns;

        public string Url { get; private set; }
        public string ReleaseNotesUrl { get; private set; }
        /// <summary>Download size in bytes.</summary>
        public double Size { get; private set; }
        /// <summary>
        /// The pack's SHA-256 in Dell's signed catalog. Empty when it has none, and then the pack isn't used: the
        /// catalog's MD5 isn't accepted (Authenticode.RequireHash).
        /// </summary>
        public string CatalogHash { get; private set; }
        /// <summary>The catalog's format for the pack: "cab", or "exe" for Dell's self-extracting packs.</summary>
        public string Format { get; private set; }
        /// <summary>True for Dell's self-extracting packs (DUPs), which most current models get.</summary>
        public bool IsExe => string.Equals(Format, "exe", StringComparison.OrdinalIgnoreCase);

        /// <summary>
        /// Why Layer8 won't download the pack, or null when it will. Layer8 unpacks Dell's .cab packs, and since 1.4.0
        /// its .exe packs (272 of the 294 Windows 11 x64 packs in Dell's catalog on November 29, 2026).
        /// </summary>
        public string Unsupported => string.Equals(Format, "cab", StringComparison.OrdinalIgnoreCase) || IsExe
            ? null
            : string.Format("Dell ships this pack as {0}, which Layer8 can't unpack; only Dell's .cab and .exe packs. Nothing was downloaded.",
                string.IsNullOrEmpty(Format) ? "a file of no stated format" : "an ." + Format);

        /// <summary>
        /// The command line that has a Dell .exe driver pack (a Dell Update Package) unpack itself into folder, silently
        /// and without installing anything: /s /e=, Dell's own (KB 000197955, "File Format Change for Dell Command
        /// Deploy Driver Pack from .cab to DUP").
        /// </summary>
        public static string ExtractArguments(string folder)
        {
            // No trailing backslash: a backslash right before the closing quote would escape the quote.
            return string.Format("/s /e=\"{0}\"", folder.TrimEnd('\\', '/'));
        }

        public DellDriverPackage(XElement pack)
        {
            packageObject = pack;

            ns = packageObject.GetDefaultNamespace();

            Name = Model = packageObject.Element(ns + "SupportedSystems").Element(ns + "Brand").Element(ns + "Model").Attribute("name").Value;

            Size = double.Parse(packageObject.Attribute("size").Value);

            Version = packageObject.Attribute("dellVersion").Value;
            VersionFile = Version + ".version";

            Url = packageObject.Attribute("path").Value;
            Format = ((string)packageObject.Attribute("format") ?? string.Empty).Trim();

            XElement sha256 = packageObject.Element(ns + "Cryptography")?.Elements(ns + "Hash")
                .FirstOrDefault(hash => string.Equals((string)hash.Attribute("algorithm"), "SHA256", StringComparison.OrdinalIgnoreCase));
            CatalogHash = ((string)sha256 ?? string.Empty).Trim();

            ReleaseNotesUrl = packageObject.Element(ns + "ImportantInfo").Attribute("URL").Value;
        }
    }
}
