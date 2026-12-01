using System;
using System.Collections.Generic;
using System.IO;

namespace Layer8.DriverManager
{
    /// <summary>
    /// One wizard run's downloads, deleted once both queues are done. Two models can share one download: Lenovo's
    /// catalog gives M70a Gen 6, M90a Gen 6 and M90a Pro Gen 6 the same 2 GB file, and Dell's and HP's packs can cover
    /// several models too. Each wizard queues a file already in the download folder again for the next model, so
    /// deleting it right after the first model's import made the second model's extract fail (1.2.0.38). Waiting
    /// costs no disk: every download finishes before the first extract starts.
    /// </summary>
    internal sealed class DriverPackDownloads
    {
        // Each download once, in the order the run met it; the models that imported from it, and the ones that failed.
        private readonly List<string> files = new List<string>();
        private readonly Dictionary<string, List<string>> imported = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, List<string>> failed = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);

        /// <summary>A pack's drivers are in the source folder now.</summary>
        public void Imported(string downloadFile, string model) => Add(imported, downloadFile, model);

        /// <summary>A pack failed after its download: the file stays for a retry.</summary>
        public void Failed(string downloadFile, string model) => Add(failed, downloadFile, model);

        /// <summary>
        /// The downloads to delete, each once with the models imported from it (comma-separated): every one a pack
        /// imported from, unless a pack that failed used it too.
        /// </summary>
        internal List<KeyValuePair<string, string>> Deletable()
        {
            List<KeyValuePair<string, string>> deletable = new List<KeyValuePair<string, string>>();
            foreach (string file in files)
            {
                if (imported.TryGetValue(file, out List<string> models) && !failed.ContainsKey(file))
                    deletable.Add(new KeyValuePair<string, string>(file, string.Join(", ", models)));
            }
            return deletable;
        }

        /// <summary>
        /// Deletes the downloads Deletable names, and logs each one kept for a pack that failed. Call it once both
        /// queues are done.
        /// </summary>
        public void DeleteImported(string downloadFolder)
        {
            foreach (KeyValuePair<string, string> download in Deletable())
            {
                DriverPackDownload.DeleteAfterImport(downloadFolder, download.Key, download.Value);
            }
            foreach (string file in files)
            {
                if (imported.TryGetValue(file, out List<string> models) && failed.TryGetValue(file, out List<string> failedModels))
                {
                    Layer8Log.GetLogger(typeof(DriverPackDownloads)).InfoFormat("{0}: kept the download {1}: {2} failed with it, and a retry reuses it",
                        string.Join(", ", models), file, string.Join(", ", failedModels));
                }
            }
        }

        private void Add(Dictionary<string, List<string>> models, string downloadFile, string model)
        {
            if (!imported.ContainsKey(downloadFile) && !failed.ContainsKey(downloadFile)) files.Add(downloadFile);
            if (!models.TryGetValue(downloadFile, out List<string> list)) models[downloadFile] = list = new List<string>();
            list.Add(model);
        }
    }

    /// <summary>
    /// A driver pack's download, once its drivers are in the source folder. Each pack is 0.5 to 2 GB, and the wizards
    /// kept every one in the download folder: 6 GB piled up in Temp during 1.2.0's tests. A pack that failed keeps its
    /// download, so a retry reuses it (each wizard reuses a download the size of the vendor's file).
    /// </summary>
    internal static class DriverPackDownload
    {
        /// <summary>
        /// Deletes a pack's download after its import and logs what that freed, or why the file was kept. A file that
        /// can't be deleted is left: the pack itself succeeded. True when it's gone. model can name several models,
        /// when they share the download.
        /// </summary>
        public static bool DeleteAfterImport(string downloadFolder, string downloadFile, string model)
        {
            Logger log = Layer8Log.GetLogger(typeof(DriverPackDownload));
            string kept = Delete(downloadFolder, downloadFile, out long megabytes);
            if (kept != null)
            {
                log.WarnFormat("{0}: kept the download {1}: {2}", model, downloadFile, kept);
                return false;
            }
            if (megabytes >= 0) log.InfoFormat("{0}: deleted the download {1} ({2:N0} MB), now its drivers are in the source folder", model, downloadFile, megabytes);
            return true;
        }

        /// <summary>
        /// Deletes downloadFile if it's inside downloadFolder: its name comes from the vendor's catalog. Null when the
        /// file is gone (megabytes is -1 when it wasn't there), otherwise why it was kept. Logs nothing.
        /// </summary>
        internal static string Delete(string downloadFolder, string downloadFile, out long megabytes)
        {
            megabytes = -1;
            if (!Utility.IsInside(downloadFolder, downloadFile)) return "it isn't inside the download folder " + downloadFolder;
            try
            {
                FileInfo file = new FileInfo(downloadFile);
                if (!file.Exists) return null;
                long size = file.Length / (1024 * 1024);
                file.Delete();
                megabytes = size;
                return null;
            }
            catch (Exception ex) when (ex is IOException || ex is UnauthorizedAccessException)
            {
                return ex.Message;
            }
        }
    }
}
