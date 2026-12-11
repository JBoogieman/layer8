using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Layer8
{
    /// <summary>
    /// A list's filter box the way the console draws its own: grey "Filter..." text inside the empty box instead of a
    /// "Filter:" label beside it, as the progress dialogs' lists already show it. Its accessible name stays
    /// "Filter:", so screen readers and the console test script still find it by that name (audit U6, December 6, 2026).
    /// </summary>
    public class FilterTextBox : TextBox
    {
        private const int EM_SETCUEBANNER = 0x1501;

        public FilterTextBox()
        {
            AccessibleName = "Filter:";
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            // 1: keep showing the text while the box has the focus and is still empty, as the console's box does.
            SendMessage(Handle, EM_SETCUEBANNER, (IntPtr)1, "Filter...");
        }

        // From System32 only: the default search looks in the console's folder and Layer8's own first.
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
        private static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, string lParam);
    }
}
