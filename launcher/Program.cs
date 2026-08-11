using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;

class Program
{
    // Native Win32 MessageBox — no WinForms dependency needed
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int MessageBox(IntPtr hWnd, string text, string caption, uint type);

    const uint MB_OK = 0x0;
    const uint MB_ICONERROR = 0x10;

    static void Main(string[] args)
    {
        string baseDir = AppContext.BaseDirectory;
        string configPath = Path.Combine(baseDir, "current.json");

        string? versionDir = null;

        if (File.Exists(configPath))
        {
            try
            {
                // Parse current_version from JSON manually (AOT-safe, no reflection)
                string json = File.ReadAllText(configPath);
                int keyIdx = json.IndexOf("\"current_version\"");
                if (keyIdx >= 0)
                {
                    int colonIdx = json.IndexOf(':', keyIdx);
                    int firstQuote = json.IndexOf('"', colonIdx + 1);
                    int secondQuote = json.IndexOf('"', firstQuote + 1);
                    if (firstQuote >= 0 && secondQuote > firstQuote)
                    {
                        versionDir = json.Substring(firstQuote + 1, secondQuote - firstQuote - 1);
                    }
                }
            }
            catch
            {
                // Ignore parse errors, fallback to default
            }
        }

        // Default if config is missing or invalid
        if (string.IsNullOrEmpty(versionDir))
        {
            versionDir = "app-1.0.0";
        }

        string exePath = Path.Combine(baseDir, versionDir, "myapp.exe");

        if (File.Exists(exePath))
        {
            var psi = new ProcessStartInfo
            {
                FileName = exePath,
                WorkingDirectory = Path.Combine(baseDir, versionDir),
                UseShellExecute = true
            };

            // Pass along any command line arguments to the main app
            if (args.Length > 0)
            {
                psi.Arguments = string.Join(" ", args);
            }

            Process.Start(psi);
        }
        else
        {
            MessageBox(IntPtr.Zero,
                $"Could not find the application at:\n{exePath}\n\nPlease reinstall the application.",
                "Application Error",
                MB_OK | MB_ICONERROR);
        }
    }
}
