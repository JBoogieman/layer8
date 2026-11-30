using System;
using System.IO;

namespace Layer8.DriverManager
{
    /// <summary>
    /// A driver pack's download, once its drivers are in the source folder. Each pack is 0.5 to 2 GB, and the wizards
    /// kept every one in the download folder: 6 GB piled up in Temp during 1.2.0's tests. A pack that failed keeps its
    /// download, so a retry reuses it (each wizard reuses a download the size of the vendor's file).
    /// </summary>
    internal static class DriverPackDownload
    {
        /// <summary>
        /// Deletes a pack's download after its import and logs what that freed, or why the file was kept. A file that
        /// can't be deleted is left: the pack itself succeeded. True when it's gone.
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
