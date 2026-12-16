// Claude Usage Meter - EXE-Huelle: enthaelt ClaudeUsageMeter.ps1 als Ressource und startet es ohne Konsolenfenster.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Text;

[assembly: AssemblyTitle("Claude Usage Meter")]
[assembly: AssemblyProduct("Claude Usage Meter")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Launcher
{
    [STAThread]
    static int Main(string[] args)
    {
        try
        {
            string exe = Assembly.GetExecutingAssembly().Location;
            string exeDir = Path.GetDirectoryName(exe);
            string work = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ClaudeUsageMeter");
            Directory.CreateDirectory(work);
            string ps1 = Path.Combine(work, "ClaudeUsageMeter.ps1");

            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("ClaudeUsageMeter.ps1"))
            using (MemoryStream m = new MemoryStream())
            {
                s.CopyTo(m);
                byte[] data = m.ToArray();
                if (!File.Exists(ps1) || !Same(File.ReadAllBytes(ps1), data)) File.WriteAllBytes(ps1, data);
            }

            StringBuilder a = new StringBuilder();
            a.Append("-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"").Append(ps1).Append("\"");
            a.Append(" -SettingsDir \"").Append(exeDir).Append("\"");
            a.Append(" -LaunchPath \"").Append(exe).Append("\"");
            foreach (string x in args) a.Append(" \"").Append(x.Replace("\"", "")).Append("\"");

            ProcessStartInfo psi = new ProcessStartInfo(
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe"),
                a.ToString());
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = exeDir;
            Process.Start(psi);
            return 0;
        }
        catch (Exception e)
        {
            System.Windows.Forms.MessageBox.Show(e.Message, "Claude Usage Meter");
            return 1;
        }
    }

    static bool Same(byte[] a, byte[] b)
    {
        if (a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
        return true;
    }
}
