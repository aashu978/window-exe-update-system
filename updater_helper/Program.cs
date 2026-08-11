using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Threading;

class Program
{
    static string _logPath = "";



    static void Log(string message)
    {
        try
        {
            var line = $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {message}";
            File.AppendAllText(_logPath, line + Environment.NewLine);
            Console.WriteLine(line);
        }
        catch { /* ignore */ }
    }

    static void Main(string[] args)
    {
        Directory.SetCurrentDirectory(Path.GetTempPath());

        if (args.Length < 5)
        {
            Console.Error.WriteLine("Usage: updater_helper.exe <zipPath> <targetVersionDir> <configPath> <oldVersionDir> <launcherPath>");
            return;
        }

        string zipPath = args[0];
        string targetDir = args[1];
        string configPath = args[2];
        string oldVersionDir = args[3];
        string launcherPath = args[4];

        var logDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MyApp");
        Directory.CreateDirectory(logDir);
        _logPath = Path.Combine(logDir, "updater.log");

        Log($"Background Updater started.");
        Log($"zipPath={zipPath}, target={targetDir}, config={configPath}, old={oldVersionDir}, launcher={launcherPath}");

        // Wait for the Flutter app process to fully exit before touching files
        Log("Waiting for app to close...");
        WaitForProcessToExit("myapp", TimeSpan.FromSeconds(10));
        Thread.Sleep(1000); // Extra buffer for Windows to release file handles

        try
        {
            if (Directory.Exists(targetDir))
            {
                Log("Target directory already exists, cleaning it up...");
                Directory.Delete(targetDir, true);
            }

            Log("Extracting update...");
            Directory.CreateDirectory(targetDir);
            ZipFile.ExtractToDirectory(zipPath, targetDir);

            // Find the exe in the new folder
            string exePath = Path.Combine(targetDir, "myapp.exe");
            if (!File.Exists(exePath))
            {
                throw new Exception("myapp.exe not found in the extracted update.");
            }

            // Launch for health check
            Log("Launching updated app for health check...");
            string successFlag = Path.Combine(targetDir, "update_success.flag");
            if (File.Exists(successFlag)) File.Delete(successFlag);

            var psi = new ProcessStartInfo
            {
                FileName = exePath,
                Arguments = "--post-update-check",
                WorkingDirectory = targetDir,
                UseShellExecute = true
            };
            Process.Start(psi);

            Log("Waiting for success flag...");
            bool succeeded = WaitForSuccessFlag(successFlag, TimeSpan.FromSeconds(15));

            if (succeeded)
            {
                Log("Health check passed! Updating current.json...");
                UpdateConfig(configPath, new DirectoryInfo(targetDir).Name);
                Log("Update fully installed and ready.");
            }
            else
            {
                Log("Health check FAILED. Rolling back to old version...");
                UpdateConfig(configPath, oldVersionDir);

                // Write skip marker so the app doesn't prompt for this broken version again
                WriteSkipMarker(new DirectoryInfo(targetDir).Name);
                Log("Rolled back. Skip marker written.");
            }
        }
        catch (Exception ex)
        {
            Log($"ERROR: {ex}");
            Log("Rolling back due to error...");
            UpdateConfig(configPath, oldVersionDir);

            // Write skip marker for this failed version
            WriteSkipMarker(new DirectoryInfo(targetDir).Name);
        }

        // Always relaunch the app via the launcher at the end
        Log("Launching app via launcher...");
        try
        {
            var launchPsi = new ProcessStartInfo
            {
                FileName = launcherPath,
                UseShellExecute = true
            };
            Process.Start(launchPsi);
            Log("Launcher started successfully.");
        }
        catch (Exception ex)
        {
            Log($"ERROR launching app: {ex}");
        }

        Log("Updater finished.");
    }

    static void WaitForProcessToExit(string processName, TimeSpan timeout)
    {
        var start = DateTime.Now;
        while (DateTime.Now - start < timeout)
        {
            if (Process.GetProcessesByName(processName).Length == 0)
            {
                Log("App process exited.");
                return;
            }
            Thread.Sleep(200);
        }
        Log("Timeout waiting for app to exit, proceeding anyway...");
    }

    static void UpdateConfig(string path, string version)
    {
        // Write JSON manually to be AOT-safe (no reflection needed)
        string json = $"{{\"current_version\":\"{version}\"}}";
        File.WriteAllText(path, json);
    }

    static bool WaitForSuccessFlag(string flagPath, TimeSpan timeout)
    {
        var start = DateTime.Now;
        while (DateTime.Now - start < timeout)
        {
            if (File.Exists(flagPath))
            {
                File.Delete(flagPath);
                return true;
            }
            Thread.Sleep(200);
        }
        return false;
    }

    /// <summary>
    /// Writes a skip marker file into AppData so the Dart side knows
    /// not to prompt for this version again after a failed update.
    /// The version folder name is like "app-2.0.0", we extract "2.0.0".
    /// </summary>
    static void WriteSkipMarker(string versionFolderName)
    {
        try
        {
            string version = versionFolderName.StartsWith("app-")
                ? versionFolderName.Substring(4)
                : versionFolderName;

            var appData = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                "com.example", "myapp");
            Directory.CreateDirectory(appData);

            var markerPath = Path.Combine(appData, $"skipped_{version}.txt");
            File.WriteAllText(markerPath, "skipped");
            Log($"Skip marker written: {markerPath}");
        }
        catch (Exception ex)
        {
            Log($"Warning: Could not write skip marker: {ex.Message}");
        }
    }
}