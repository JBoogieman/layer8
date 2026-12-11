using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text.RegularExpressions;

namespace Layer8.DriverManager
{
    /// <summary>
    /// Checks a downloaded file's Authenticode signature before Layer8 runs it: Windows has to trust the signature
    /// (WinVerifyTrust, the same check as a file's Digital Signatures tab), and the signer has to be the expected
    /// vendor. A file swapped in on the way (a tampered download, or a file left in the download folder) fails.
    /// </summary>
    internal static class Authenticode
    {
        // The signer's name has to be one of the vendor's own, in full: a name that only starts like one ("Dell Parts
        // LLC", "Lenovo Fans Ltd") is someone else's certificate, however valid. Seen in the lab: Dell's catalog is
        // signed by "Dell Technologies Inc.", HP's by "HP Inc.". A name missing here fails closed, with the name in
        // the message and the full subject in the log, so it's added once it's confirmed as the vendor's.

        /// <summary>HP signs its catalog and SoftPaqs as "HP Inc." (older ones "Hewlett-Packard Company").</summary>
        public static readonly Regex HPSigner = new Regex(@"^(HP Inc\.?|Hewlett-Packard Company)\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        /// <summary>Dell signs its catalog as "Dell Technologies Inc." and its packs as "Dell Inc".</summary>
        public static readonly Regex DellSigner = new Regex(@"^(Dell Inc\.?|Dell Technologies Inc\.?)\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        /// <summary>Lenovo signs its catalog and driver packs as "Lenovo" or one of its companies.</summary>
        public static readonly Regex LenovoSigner = new Regex(@"^(Lenovo|Lenovo \(United States\) Inc\.?|Lenovo \(Beijing\) Limited|Lenovo Group Limited)\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        /// <summary>
        /// Opens the file so that nothing can change, replace, rename or delete it until the handle is closed. Other
        /// programs can still read and run it. Held from the checks until the vendor's program has finished, so the
        /// file that runs is the one that was checked, even in a download folder other accounts can write to.
        /// </summary>
        public static FileStream Lock(string path)
        {
            return new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
        }

        /// <summary>
        /// Throws unless Windows trusts the file's signature and its signer's name matches <paramref name="signer"/>.
        /// </summary>
        public static void RequireSignedBy(string path, Regex signer, string vendor, string refusal = "run it")
        {
            int result = Verify(path);
            if (result != 0)
            {
                throw new InvalidOperationException(string.Format(
                    "{0} isn't validly signed (WinVerifyTrust 0x{1:X8}), so Layer8 won't {2}. Delete it and download it again.",
                    path, result, refusal));
            }

            string name;
            try
            {
                using (X509Certificate2 certificate = new X509Certificate2(X509Certificate.CreateFromSignedFile(path)))
                {
                    name = certificate.GetNameInfo(X509NameType.SimpleName, false);
                    Layer8.Layer8Log.GetLogger(typeof(Authenticode)).InfoFormat("{0} is signed by {1} (thumbprint {2})", Path.GetFileName(path), certificate.Subject, certificate.Thumbprint);
                }
            }
            catch (System.Security.Cryptography.CryptographicException ex)
            {
                throw new InvalidOperationException(path + " has no readable signature, so Layer8 won't " + refusal + ": " + ex.Message, ex);
            }
            if (!signer.IsMatch(name ?? string.Empty))
            {
                throw new InvalidOperationException(string.Format(
                    "{0} is signed by \"{1}\", not {2}, so Layer8 won't {3}.", path, name, vendor, refusal));
            }
        }

        /// <summary>
        /// Runs a vendor's pack (Dell's .exe packs, HP's SoftPaqs) from a copy in a new folder of its own, under this
        /// Windows user's temp folder, and deletes the folder afterwards. A program loads DLLs from its own folder
        /// first, and the download folder can be one other accounts write to (it's set in Options): a DLL left there
        /// would run with the pack, after the pack itself passed its checks. The new folder holds only the copy.
        /// check runs on the copy, which is locked from the check until the pack has finished, so the file that runs
        /// is the one that was checked. Returns the pack's exit code. Nothing is left behind: no folder, no file.
        /// </summary>
        public static int RunCopy(string pack, Action<string> check, string arguments, bool elevate, TimeSpan timeout)
        {
            string folder = Path.Combine(Path.GetTempPath(), "Layer8-run-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(folder);
            try
            {
                string copy = Path.Combine(folder, Path.GetFileName(pack));
                File.Copy(pack, copy);
                using (Lock(copy))
                {
                    check(copy);
                    using (Process run = new Process())
                    {
                        run.StartInfo.FileName = copy;
                        run.StartInfo.Arguments = arguments;
                        run.StartInfo.WorkingDirectory = folder;
                        run.StartInfo.CreateNoWindow = true;
                        // Elevating needs the shell (HP's SoftPaqs); without it, a pack runs with the console's own rights.
                        run.StartInfo.UseShellExecute = elevate;
                        if (elevate) run.StartInfo.Verb = "RunAs";
                        try
                        {
                            run.Start();
                        }
                        catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 740)
                        {
                            // ERROR_ELEVATION_REQUIRED: the pack asks for administrator rights, and the console doesn't have them.
                            throw new InvalidOperationException(Path.GetFileName(pack) + " needs administrator rights to unpack: run the console as administrator and try again.", ex);
                        }
                        if (!run.WaitForExit((int)timeout.TotalMilliseconds))
                        {
                            try { run.Kill(); } catch (InvalidOperationException) { } catch (System.ComponentModel.Win32Exception) { }
                            run.WaitForExit(30000);
                            throw new TimeoutException(string.Format("{0} was still running after {1:0} minutes, so it was stopped.", Path.GetFileName(pack), timeout.TotalMinutes));
                        }
                        return run.ExitCode;
                    }
                }
            }
            finally
            {
                try { Directory.Delete(folder, true); }
                catch (IOException ex) { Layer8.Layer8Log.GetLogger(typeof(Authenticode)).Warn("Couldn't delete " + folder + ": " + ex.Message); }
                catch (UnauthorizedAccessException ex) { Layer8.Layer8Log.GetLogger(typeof(Authenticode)).Warn("Couldn't delete " + folder + ": " + ex.Message); }
            }
        }

        /// <summary>
        /// Unpacks a vendor's catalog .cab once its signature checks out: the list of packs, and for Dell the hash
        /// each pack is checked against, come from it. Locked between the check and the unpacking.
        /// </summary>
        public static string[] ExtractSignedCab(string cabPath, string destinationFolder, Regex signer, string vendor)
        {
            using (Lock(cabPath))
            {
                RequireSignedBy(cabPath, signer, vendor, "use it");
                return Utility.ExtractCab(cabPath, destinationFolder, clearDestination: true);
            }
        }

        /// <summary>
        /// Deletes a catalog copy that failed its check, so the wizard downloads it again next time instead of
        /// finding the same copy.
        /// </summary>
        public static void Discard(string path)
        {
            try { File.Delete(path); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }

        /// <summary>
        /// Compares a download with the SHA-256 (64 hex digits) in the vendor's catalog. A catalog entry without one
        /// passes unless <paramref name="required"/>, for packs nothing else checks. An MD5 isn't accepted: every pack
        /// in Dell's catalog has a SHA-256 (all 1,131 in November 2026), so MD5 would only ever be a weaker way in.
        /// </summary>
        public static void RequireHash(string path, string expected, string vendor, bool required)
        {
            expected = (expected ?? string.Empty).Trim();
            if (expected.Length != 64)
            {
                if (required) throw new InvalidOperationException(string.Format("{0}'s catalog has no SHA-256 for {1}, so Layer8 can't check it and won't use it.", vendor, path));
                return;
            }
            using (SHA256 algorithm = SHA256.Create())
            using (FileStream file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read))
            {
                string actual = BitConverter.ToString(algorithm.ComputeHash(file)).Replace("-", string.Empty);
                if (!string.Equals(actual, expected, StringComparison.OrdinalIgnoreCase))
                {
                    throw new InvalidOperationException(string.Format("{0} doesn't match the hash in {1}'s catalog, so Layer8 won't use it. Delete it and download it again.", path, vendor));
                }
            }
        }

        /// <summary>True for an absolute http or https link: safe to hand to the shell to open in a browser.</summary>
        public static bool IsWebLink(string url)
        {
            return Uri.TryCreate(url, UriKind.Absolute, out Uri link) &&
                   (link.Scheme == Uri.UriSchemeHttps || link.Scheme == Uri.UriSchemeHttp);
        }

        /// <summary>
        /// WinVerifyTrust's answer for the file, with revocation checked over the whole chain: a vendor certificate
        /// that was stolen and revoked fails. When the revocation lists can't be reached (a site server with no way
        /// out to the internet), that's logged and the file is checked again without them, so downloads that got this
        /// far still work offline; a certificate known to be revoked never passes.
        /// </summary>
        private static int Verify(string path)
        {
            int result = Verify(path, WTD_REVOKE_WHOLECHAIN, WTD_REVOCATION_CHECK_CHAIN);
            if (RevocationUnknown(result))
            {
                Layer8.Layer8Log.GetLogger(typeof(Authenticode)).WarnFormat(
                    "Couldn't check whether the certificate that signed {0} was revoked (0x{1:X8}): the revocation lists can't be reached. Checked without them.",
                    path, result);
                result = Verify(path, WTD_REVOKE_NONE, 0);
            }
            return result;
        }

        /// <summary>
        /// True for the answers that mean "couldn't find out whether it's revoked", not "revoked" (CERT_E_REVOKED,
        /// 0x800B010C, is never one of them).
        /// </summary>
        internal static bool RevocationUnknown(int result)
        {
            switch (unchecked((uint)result))
            {
                case 0x800B010E: // CERT_E_REVOCATION_FAILURE
                case 0x80092013: // CRYPT_E_REVOCATION_OFFLINE
                case 0x80092012: // CRYPT_E_NO_REVOCATION_CHECK
                    return true;
                default:
                    return false;
            }
        }

        private static int Verify(string path, uint revocationChecks, uint providerFlags)
        {
            WINTRUST_FILE_INFO file = new WINTRUST_FILE_INFO
            {
                cbStruct = (uint)Marshal.SizeOf(typeof(WINTRUST_FILE_INFO)),
                pcwszFilePath = path
            };
            IntPtr filePointer = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(WINTRUST_FILE_INFO)));
            try
            {
                Marshal.StructureToPtr(file, filePointer, false);
                WINTRUST_DATA data = new WINTRUST_DATA
                {
                    cbStruct = (uint)Marshal.SizeOf(typeof(WINTRUST_DATA)),
                    dwUIChoice = WTD_UI_NONE,
                    fdwRevocationChecks = revocationChecks,
                    dwUnionChoice = WTD_CHOICE_FILE,
                    pFile = filePointer,
                    dwStateAction = WTD_STATEACTION_VERIFY,
                    dwProvFlags = providerFlags
                };
                int result = WinVerifyTrust(IntPtr.Zero, GenericVerifyV2, ref data);

                // Release what the verify step kept open.
                data.dwStateAction = WTD_STATEACTION_CLOSE;
                WinVerifyTrust(IntPtr.Zero, GenericVerifyV2, ref data);
                return result;
            }
            finally
            {
                Marshal.DestroyStructure(filePointer, typeof(WINTRUST_FILE_INFO));
                Marshal.FreeHGlobal(filePointer);
            }
        }

        private static readonly Guid GenericVerifyV2 = new Guid("00AAC56B-CD44-11d0-8CC2-00C04FC295EE");
        private const uint WTD_UI_NONE = 2;
        private const uint WTD_REVOKE_NONE = 0;
        private const uint WTD_REVOKE_WHOLECHAIN = 1;
        private const uint WTD_REVOCATION_CHECK_CHAIN = 0x40;
        private const uint WTD_CHOICE_FILE = 1;
        private const uint WTD_STATEACTION_VERIFY = 1;
        private const uint WTD_STATEACTION_CLOSE = 2;

        // From System32 only. The default search looks in the console's folder and Layer8's own first, so a
        // wintrust.dll put there would be the one that decides whether a download is trusted.
        [DllImport("wintrust.dll", CharSet = CharSet.Unicode)]
        [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
        private static extern int WinVerifyTrust(IntPtr hwnd, [MarshalAs(UnmanagedType.LPStruct)] Guid pgActionID, ref WINTRUST_DATA pWVTData);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct WINTRUST_FILE_INFO
        {
            public uint cbStruct;
            [MarshalAs(UnmanagedType.LPWStr)] public string pcwszFilePath;
            public IntPtr hFile;
            public IntPtr pgKnownSubject;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct WINTRUST_DATA
        {
            public uint cbStruct;
            public IntPtr pPolicyCallbackData;
            public IntPtr pSIPClientData;
            public uint dwUIChoice;
            public uint fdwRevocationChecks;
            public uint dwUnionChoice;
            public IntPtr pFile;
            public uint dwStateAction;
            public IntPtr hWVTStateData;
            [MarshalAs(UnmanagedType.LPWStr)] public string pwszURLReference;
            public uint dwProvFlags;
            public uint dwUIContext;
            public IntPtr pSignatureSettings;
        }
    }
}
