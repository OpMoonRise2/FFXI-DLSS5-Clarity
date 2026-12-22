using System;
using System.Diagnostics;
using System.IO;
using System.Security.Principal;
using System.Windows.Forms;

class Clarity {
    static string Quote(string s) {
        if (s.IndexOfAny(new [] {'"', '\r', '\n'}) >= 0) throw new ArgumentException("This profile or folder name has a character Clarity can't use. Rename it and try again.");
        return "\"" + s + "\"";
    }
    [STAThread]
    static int Main(string[] a) {
        try {
            string home = AppDomain.CurrentDomain.BaseDirectory;
            if (a.Length == 0) {
                string ui = Path.Combine(home,"ClaritySetup.ps1");
                if (!File.Exists(ui)) throw new IOException("Some of Setup's files are missing. Extract the whole ZIP to a folder, then run Clarity Setup from there.");
                var ps = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe"),
    #if LOCAL_TEST
                    "-NoProfile -STA -File " + Quote(ui));
#elif UNSIGNED_RELEASE
                    // Unsigned public build: Windows 11 defaults to Restricted, and the extracted scripts carry the download mark.
                    "-NoProfile -STA -ExecutionPolicy Bypass -File " + Quote(ui));
#else
                    "-NoProfile -STA -ExecutionPolicy AllSigned -File " + Quote(ui));
#endif
                ps.UseShellExecute=false;
#if LOCAL_TEST || UNSIGNED_RELEASE
                // Nothing can prompt in the console here, so keep it hidden and show its error text in our own message.
                ps.CreateNoWindow=true;
                ps.RedirectStandardError=true;
#else
                ps.CreateNoWindow=false; // Let Windows show publisher trust prompts.
#endif
                // Started from PowerShell 7, the inherited PSModulePath makes Windows PowerShell load the 7.x
                // Utility module, which fails, and Get-FileHash disappears. Let 5.1 build its own path.
                ps.EnvironmentVariables.Remove("PSModulePath");
                using(var p=Process.Start(ps)) {
                    string error=ps.RedirectStandardError ? p.StandardError.ReadToEnd().Trim() : "";
                    p.WaitForExit();
                    if(error.Length>1500) error=error.Substring(0,1500)+"...";
                    if(p.ExitCode!=0) throw new Exception("Setup could not start (code " + p.ExitCode + "). " +
                        (error.Length>0 ? "Leave your Windows security settings on. This is what went wrong:\n\n" + error : "Leave your Windows security settings on. The PowerShell window says what went wrong."));
                }
                return 0;
            }
            // --off: start a window with Clarity off (multibox alts).
            // --main: start a Windower main with Clarity on and ReShade's keyboard and mouse hooks off, so Windower
            // keeps FFXI's own keyboard hook out and blocks console text and binds (stock ReShade, no modified DLL).
            if (a.Length!=3 || (a[0]!="--off" && a[0]!="--main") || !File.Exists(a[1])) throw new ArgumentException("This shortcut points to a launcher that isn't there anymore. Make a new one in Clarity Setup under Options > Shortcuts.");
            bool main=a[0]=="--main";
            string exe=Path.GetFullPath(a[1]), profile=a[2], off=Path.Combine(home,"off");
            bool wind=Path.GetFileName(exe).Equals("Windower.exe",StringComparison.OrdinalIgnoreCase);
            if(main && !wind) throw new ArgumentException("This shortcut only works with Windower. Start your other launchers the way you always do.");
            if(!main && (!File.Exists(Path.Combine(off,"ReShade.ini")) || !File.Exists(Path.Combine(off,"Off.ini"))))
                throw new IOException("Some Clarity files are missing. Run Clarity Setup and install again.");
            // Windower needs administrator rights. Elevate this launcher first so Windower inherits the settings below.
            if(wind && !new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator)) {
                Process.Start(new ProcessStartInfo(Application.ExecutablePath,a[0]+" "+Quote(exe)+" "+Quote(profile)){UseShellExecute=true,Verb="runas"});
                return 0;
            }
            // Windower opens its profile list when no -p is given, so the default profile is passed as -p="".
            var start=new ProcessStartInfo(exe,wind?"-p="+Quote(profile):profile.Length==0?"":Quote(profile));
            if(!Path.GetExtension(exe).Equals(".exe",StringComparison.OrdinalIgnoreCase)) {
                if(profile.Length!=0 || exe.Contains("%") || !(exe.EndsWith(".bat",StringComparison.OrdinalIgnoreCase)||exe.EndsWith(".cmd",StringComparison.OrdinalIgnoreCase))) throw new ArgumentException("Clarity can't start this kind of launcher.");
                start.FileName=Path.Combine(Environment.SystemDirectory,"cmd.exe");
                start.Arguments="/d /v:off /s /c \""+Quote(exe)+"\"";
            }
            start.WorkingDirectory=Path.GetDirectoryName(exe);
            start.UseShellExecute=false;
            if(!main) {
                start.EnvironmentVariables["RESHADE_BASE_PATH_OVERRIDE"]=off;
                start.EnvironmentVariables["RESHADE_DISABLE_NETWORK_HOOK"]="1";
            }
            start.EnvironmentVariables["RESHADE_DISABLE_INPUT_HOOK"]="1";
            Process.Start(start);
            return 0;
        } catch(Exception e) { MessageBox.Show(e.Message,"Clarity",MessageBoxButtons.OK,MessageBoxIcon.Error); return 1; }
    }
}
