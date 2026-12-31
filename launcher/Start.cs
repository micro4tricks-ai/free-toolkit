// Start.exe: launches the Free Toolkit UI (app\FreeToolkit.ps1) with Windows PowerShell 5.1,
// which ships with every Windows 10/11. The app manifest asks for admin rights once, up front.
using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

[assembly: System.Reflection.AssemblyTitle("Free Toolkit")]
[assembly: System.Reflection.AssemblyProduct("Free Toolkit - حقيبة البرامج الحرّة")]
[assembly: System.Reflection.AssemblyDescription("Offline installer for free and open-source software")]
[assembly: System.Reflection.AssemblyVersion("1.0.0.0")]
[assembly: System.Reflection.AssemblyFileVersion("1.0.0.0")]

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        string root = AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(root, "app", "FreeToolkit.ps1");
        if (!File.Exists(script))
        {
            MessageBox.Show(@"app\FreeToolkit.ps1 not found next to Start.exe", "Free Toolkit", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 2;
        }
        string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
        string extra = "";
        foreach (string a in args) extra += " \"" + a.Replace("\"", "") + "\"";
        var psi = new ProcessStartInfo(ps,
            "-NoProfile -NoLogo -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + script + "\"" + extra);
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = root;
        try
        {
            using (Process p = Process.Start(psi)) { p.WaitForExit(); return p.ExitCode; }
        }
        catch (Exception ex)
        {
            MessageBox.Show(ex.Message, "Free Toolkit", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
