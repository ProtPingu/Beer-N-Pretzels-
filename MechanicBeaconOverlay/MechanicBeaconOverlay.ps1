param([switch]$SkipUpdate, [switch]$CheckUpdate, [int]$ParentProcessId = 0)
$ErrorActionPreference = 'Stop'
$ErrorLog = Join-Path (Join-Path $env:APPDATA 'BeerAndPretzelsMechanicOverlay') 'startup-errors.log'
trap {
    $detail = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $($_.Exception.ToString())`r`n"
    try { New-Item -ItemType Directory -Path (Split-Path $ErrorLog) -Force | Out-Null; Add-Content -LiteralPath $ErrorLog -Value $detail -Encoding UTF8 } catch { }
    try { Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue; [System.Windows.Forms.MessageBox]::Show("The companion could not start. Details were saved to:`r`n$ErrorLog`r`n`r`n$($_.Exception.Message)", 'Mechanic Beacon startup error', 'OK', 'Error') | Out-Null } catch { Write-Error $detail }
    exit 1
}

# ---------------------------------------------------------------------------
# Auto-update
# Checks a small update.json manifest over HTTPS at startup. If a newer version
# is published, it asks, downloads the zip, verifies its SHA-256, checks that the
# new script parses, backs up the current files, installs, and relaunches.
# Any failure (offline, bad hash, bad zip) is ignored and the current version runs.
# ---------------------------------------------------------------------------
$AppVersion        = '1.1.4'
$UpdateManifestUrl = 'https://raw.githubusercontent.com/ProtPingu/Beer-N-Pretzels-/main/MechanicBeaconOverlay/update.json'
$settingsDir       = Join-Path $env:APPDATA 'BeerAndPretzelsMechanicOverlay'
$settingsFile      = Join-Path $settingsDir 'settings.json'
$settings          = $null
if (Test-Path $settingsFile) { try { $settings = Get-Content $settingsFile -Raw | ConvertFrom-Json } catch { $settings = $null } }

function Test-UpdateAvailable {
    param([string]$Current, [string]$Latest)
    try { return ([version]$Latest) -gt ([version]$Current) } catch { return $false }
}

function Invoke-SelfUpdate {
    param([string]$ManifestUrl, [string]$CurrentVersion, [bool]$AskFirst, [switch]$ManualCheck, [int]$ParentProcessId = 0)
    if ($ManifestUrl -like '*YOUR-USER*') { return }   # not configured yet
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $manifest = Invoke-RestMethod -Uri $ManifestUrl -UseBasicParsing -TimeoutSec 3
        if (-not (Test-UpdateAvailable $CurrentVersion $manifest.version)) {
            if ($ManualCheck) { [System.Windows.Forms.MessageBox]::Show("Mechanic Beacon is up to date (version $CurrentVersion).", 'Check for updates', 'OK', 'Information') | Out-Null }
            return
        }
        if ($manifest.url -notlike 'https://*' -or [string]::IsNullOrWhiteSpace($manifest.sha256)) { return }

        if ($AskFirst) {
            $notes = if ($manifest.notes) { "`r`n`r`n" + $manifest.notes } else { '' }
            $answer = [System.Windows.Forms.MessageBox]::Show(
                "Raid Assist $($manifest.version) is available (you have $CurrentVersion).$notes`r`n`r`n" + $(if ($ManualCheck) { 'The companion will close and reopen to finish the update. ' } else { '' }) + 'Update now?',
                'Raid Assist update', 'YesNo', 'Information')
            if ($answer -ne 'Yes') {
                if ($ManualCheck) { [System.Windows.Forms.MessageBox]::Show('Update cancelled. The current companion is still running.', 'Check for updates', 'OK', 'Information') | Out-Null }
                return
            }
        }

        $work = Join-Path ([IO.Path]::GetTempPath()) ('RaidAssistUpdate_' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $work | Out-Null
        try {
            $zip = Join-Path $work 'update.zip'
            Invoke-WebRequest -Uri $manifest.url -OutFile $zip -UseBasicParsing -TimeoutSec 60
            $hash = (Get-FileHash -Path $zip -Algorithm SHA256).Hash
            if ($hash -ne $manifest.sha256.ToUpperInvariant()) { throw 'Checksum mismatch.' }

            $extract = Join-Path $work 'extracted'
            Expand-Archive -Path $zip -DestinationPath $extract -Force
            $newScript = Get-ChildItem -Path $extract -Filter 'MechanicBeaconOverlay.ps1' -Recurse | Select-Object -First 1
            if (-not $newScript) { throw 'Update package is missing MechanicBeaconOverlay.ps1.' }
            $root = $newScript.DirectoryName

            $parseErrors = $null; $tokens = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile($newScript.FullName, [ref]$tokens, [ref]$parseErrors)
            if ($parseErrors -and $parseErrors.Count -gt 0) { throw 'Downloaded script failed validation.' }

            # Manual checks use a helper process. Close the live UI only after
            # the package and script have passed validation.
            if ($ManualCheck -and $ParentProcessId -gt 0) {
                $parent = Get-Process -Id $ParentProcessId -ErrorAction SilentlyContinue
                if ($parent) {
                    if (-not $parent.CloseMainWindow()) { throw 'The companion window could not close for the update. No files were changed.' }
                    if (-not $parent.WaitForExit(5000)) { throw 'The companion is still closing. No files were changed; try the update again.' }
                }
            }

            # Back up what is being replaced (keeps the 3 most recent backups).
            $backupRoot = Join-Path $PSScriptRoot '_backup'
            $backup = Join-Path $backupRoot ("v$CurrentVersion-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
            New-Item -ItemType Directory -Path $backup -Force | Out-Null
            Get-ChildItem -Path $root -File | ForEach-Object {
                $existing = Join-Path $PSScriptRoot $_.Name
                if (Test-Path $existing) { Copy-Item $existing -Destination $backup -Force }
            }
            Get-ChildItem $backupRoot -Directory | Sort-Object LastWriteTime -Descending | Select-Object -Skip 3 | Remove-Item -Recurse -Force

            # Install. The .bat launcher is skipped because cmd.exe is still reading it.
            Get-ChildItem -Path $root -File | Where-Object { $_.Extension -ne '.bat' } | ForEach-Object {
                Copy-Item $_.FullName -Destination (Join-Path $PSScriptRoot $_.Name) -Force
            }
        } finally {
            Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
        }

        # Relaunch the new version (already elevated) and close this one.
        $args2 = '-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "{0}" -SkipUpdate' -f (Join-Path $PSScriptRoot 'MechanicBeaconOverlay.ps1')
        Start-Process -FilePath 'powershell.exe' -ArgumentList $args2
        exit 0
    } catch {
        # Never block startup because of an update problem.
        if ($ManualCheck) {
            [System.Windows.Forms.MessageBox]::Show("Could not check or install the update:`r`n$($_.Exception.Message)", 'Update check failed', 'OK', 'Warning') | Out-Null
        }
    }
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$autoUpdateEnabled = -not ($settings -and $settings.autoUpdate -eq $false)
if ($CheckUpdate) {
    Invoke-SelfUpdate -ManifestUrl $UpdateManifestUrl -CurrentVersion $AppVersion -AskFirst:$true -ManualCheck -ParentProcessId $ParentProcessId
    exit 0
}
if (-not $SkipUpdate -and $autoUpdateEnabled) {
    Invoke-SelfUpdate -ManifestUrl $UpdateManifestUrl -CurrentVersion $AppVersion -AskFirst:(-not ($settings -and $settings.silentUpdate -eq $true))
}

$gameRoot = 'G:\World of Warcraft\_forever_'
if ($settings -and $settings.gameRoot) { $gameRoot = [string]$settings.gameRoot }
$logFolder = Join-Path $gameRoot 'Logs'
$addonLua = Join-Path $gameRoot 'Interface\AddOns\BeerAndPretzels\MechanicBeaconCombatData.tsv'

$source = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using System.Speech.Synthesis;
using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace MechanicBeaconOverlay {
    public sealed class AlertOverlay : Form {
        private readonly Label message;
        private readonly Timer hideTimer;
        private readonly Label countdown;
        public AlertOverlay() {
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            TopMost = true;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.FromArgb(18, 22, 30);
            Opacity = 0.94;
            Width = Math.Min(1080, Screen.PrimaryScreen.WorkingArea.Width - 40);
            Height = 150;
            Left = (Screen.PrimaryScreen.WorkingArea.Width - Width) / 2;
            Top = 48;
            message = new Label();
            message.Dock = DockStyle.Fill;
            message.TextAlign = ContentAlignment.MiddleCenter;
            message.ForeColor = Color.FromArgb(255, 221, 91);
            message.Font = new Font("Segoe UI", 18, FontStyle.Bold);
            message.Padding = new Padding(22, 10, 22, 10);
            message.AutoEllipsis = true;
            Controls.Add(message);
            countdown = new Label(); countdown.Dock = DockStyle.Bottom; countdown.Height = 34;
            countdown.TextAlign = ContentAlignment.MiddleCenter; countdown.ForeColor = Color.White;
            countdown.BackColor = Color.FromArgb(190, 150, 25, 20); countdown.Font = new Font("Segoe UI", 15, FontStyle.Bold);
            Controls.Add(countdown); countdown.BringToFront();
            hideTimer = new Timer();
            hideTimer.Interval = 9000;
            hideTimer.Tick += delegate { hideTimer.Stop(); Hide(); };
        }
        protected override CreateParams CreateParams {
            get {
                CreateParams cp = base.CreateParams;
                cp.ExStyle |= 0x20 | 0x80 | 0x80000; // click-through, tool window, layered
                return cp;
            }
        }
        public void ShowCallout(string spell, string note) {
            message.Text = spell + "\r\n" + note;
            BackColor = Color.FromArgb(18, 22, 30);
            if (!Visible) Show();
            BringToFront();
            hideTimer.Stop();
            hideTimer.Start();
        }
        public void ShowCountdown(string text) { countdown.Text = text; countdown.Visible = text.Length > 0; }
    }

    public sealed class ControlWindow : Form {
        private sealed class LearnedPattern {
            public string Boss = "", SpellId = "", SpellName = "";
            public int Count, IntervalSamples;
            public double MeanInterval, MinInterval, MaxInterval;
            public long LastSeenTicks;
        }
        private sealed class LearnedTransition {
            public string Boss = "", FromSpellId = "", ToSpellId = "", ToSpellName = "";
            public int Count;
            public double MeanGap, MinGap, MaxGap;
            public long LastSeenTicks;
        }
        private readonly TextBox folderBox;
        private readonly TextBox addonBox;
        private readonly Label status;
        private readonly Label eventStatus;
        private readonly Label characterStatus;
        private readonly Button startButton;
        private readonly string savedNameFile;
        private readonly string learnedPatternFile;
        private readonly Dictionary<string, LearnedPattern> learnedPatterns = new Dictionary<string, LearnedPattern>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, LearnedTransition> learnedTransitions = new Dictionary<string, LearnedTransition>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, DateTime> lastLearnedSpellAt = new Dictionary<string, DateTime>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, string> lastLearnedSpellByBoss = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private DateTime lastLearnedPatternSave = DateTime.MinValue;
        private readonly object learnedPatternLock = new object();
        private string detectedPlayer = "";
        private readonly Timer pollTimer;
        private readonly Timer screenTimer;
        private readonly Timer mycosisDispelTimer;
        private string pendingMycosisSpell = "";
        private string pendingMycosisType = "";
        private readonly CheckBox screenWatch;
        private readonly CheckBox personalDebuffWatch;
        private readonly CheckBox autoTypeDispelWatch;
        private readonly ComboBox dispelChannelBox;
        private readonly Dictionary<string, string> dispelTypes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private DateTime lastDispelChatMessage = DateTime.MinValue;
        private readonly AlertOverlay overlay;
        private readonly Dictionary<string, Dictionary<string, string>> notes;
        private readonly HashSet<string> bosses;
        private readonly Dictionary<string, double> timers = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
        private readonly SpeechSynthesizer voice = new SpeechSynthesizer();
        private readonly ComboBox voiceBox;
        private readonly NumericUpDown rateUpDown;
        private readonly NumericUpDown volumeUpDown;
        private readonly string voiceSettingsFile;
        private readonly string espeakPathFile;
        private readonly string scriptRoot;
        private readonly string piperRoot;
        private readonly string piperModelDirectory;
        private readonly string piperPythonPathFile;
        private bool restoringVoiceSettings;
        private string espeakExecutable = "";
        private Process externalVoiceProcess;
        private readonly Dictionary<string, string> piperVoicePaths = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private readonly object ttsLock = new object();
        private int speechRequestId;
        private System.Media.SoundPlayer piperPlayer;
        private readonly Timer timerTick = new Timer();
        private DateTime timerEnds = DateTime.MinValue;
        private string timerLabel = "";
        private readonly Dictionary<string, DateTime> lastAlerts = new Dictionary<string, DateTime>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, DateTime> lastPersonalDebuffAlerts = new Dictionary<string, DateTime>(StringComparer.OrdinalIgnoreCase);
        private readonly Queue<string> recentEvents = new Queue<string>();
        private long fightDamageEvents, fightHealingEvents, fightInterrupts, fightDeaths, fightPersonalDebuffs;
        private DateTime fightStarted;
        private TimeSpan lastFightDuration = TimeSpan.Zero;
        private bool encounterActive;
        private bool importingRaidHelpers;
        private string currentEncounter = "No encounter detected";
        private readonly Dictionary<string, string> screenNotes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private readonly HashSet<string> seenHealthPhaseTriggers = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        private readonly object healthPhaseLock = new object();
        private readonly Dictionary<string, Dictionary<string, string>> namedNotes = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, string> importedNotes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private DateTime lastScreenAlert = DateTime.MinValue;
        private string lastOcrTargetName = "";
        private volatile bool screenBusy;
        private string activeFile = "";
        private long combatEventsRead;
        private DateTime lastLogActivity = DateTime.MinValue;
        private bool logIdleNoticeShown;
        private long offset;
        private string pending = "";

        [DllImport("user32.dll", CharSet = CharSet.Auto)] private static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
        [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr hWnd);
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr hWnd);
        [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        private const int SW_RESTORE = 9;

        private static string EscapeForSendKeys(string text) {
            StringBuilder sb = new StringBuilder();
            foreach (char c in text) {
                if ("+^%~(){}[]".IndexOf(c) >= 0) { sb.Append('{').Append(c).Append('}'); } else { sb.Append(c); }
            }
            return sb.ToString();
        }

        private IntPtr FindWorldOfWarcraftWindow() {
            IntPtr wow = FindWindow(null, "World of Warcraft");
            if (wow != IntPtr.Zero) return wow;
            foreach (Process process in Process.GetProcesses()) {
                try {
                    if (process.MainWindowHandle != IntPtr.Zero && !String.IsNullOrWhiteSpace(process.MainWindowTitle) &&
                        process.MainWindowTitle.IndexOf("World of Warcraft", StringComparison.OrdinalIgnoreCase) >= 0)
                        return process.MainWindowHandle;
                } catch { }
            }
            return IntPtr.Zero;
        }

        private static string NormalizeSpellName(string value) {
            if (String.IsNullOrWhiteSpace(value)) return "";
            StringBuilder normalized = new StringBuilder();
            foreach (char c in value) if (Char.IsLetterOrDigit(c)) normalized.Append(Char.ToLowerInvariant(c));
            return normalized.ToString();
        }

        private bool TryGetDispelType(string spellName, out string dispelType) {
            if (dispelTypes.TryGetValue(spellName.Trim(), out dispelType)) return true;
            string wanted = NormalizeSpellName(spellName);
            foreach (KeyValuePair<string, string> entry in dispelTypes)
                if (NormalizeSpellName(entry.Key) == wanted) { dispelType = entry.Value; return true; }
            dispelType = null;
            return false;
        }

        private void TypeDispelRequest(string spellName, string dispelType, bool bypassCooldown = false) {
            try {
                DateTime now = DateTime.UtcNow;
                if (!bypassCooldown && (now - lastDispelChatMessage).TotalSeconds < 4) return;
                IntPtr wow = FindWorldOfWarcraftWindow();
                if (wow == IntPtr.Zero) { eventStatus.Text = "Dispel auto-type skipped: World of Warcraft window not found."; return; }
                if (IsIconic(wow)) ShowWindow(wow, SW_RESTORE);
                SetForegroundWindow(wow);
                if (GetForegroundWindow() != wow) { System.Threading.Thread.Sleep(10); SetForegroundWindow(wow); }
                if (GetForegroundWindow() != wow) { eventStatus.Text = "Dispel auto-type skipped: could not focus the game window."; return; }
                string channel = dispelChannelBox.SelectedItem != null ? dispelChannelBox.SelectedItem.ToString() : "Party";
                string command = channel == "Raid" ? "raid " : channel == "Guild" ? "guild " : channel == "Say" ? "say " : channel == "Yell" ? "yell " : "party ";
                string fullMessage = command + "Need " + dispelType + " dispel: " + spellName;
                // Open the slash-command chat line, then paste the full body in one operation.
                // Never send Escape: it opens the game menu.
                IDataObject previousClipboard = Clipboard.GetDataObject();
                SendKeys.SendWait("/");
                try {
                    Clipboard.SetText(fullMessage, TextDataFormat.UnicodeText);
                    SendKeys.SendWait("^v");
                } finally {
                    try { if (previousClipboard != null) Clipboard.SetDataObject(previousClipboard, true); } catch { }
                }
                SendKeys.SendWait("{ENTER}");
                lastDispelChatMessage = now;
                eventStatus.Text = "Queued dispel request to " + channel.ToLowerInvariant() + " chat: " + spellName;
            } catch (Exception ex) { eventStatus.Text = "Dispel auto-send failed: " + ex.Message; }
        }


        private void LoadDispelTypes(string scriptRoot) {
            // Built-in seed list of commonly dispellable debuff names. This is not exhaustive and
            // spell names vary across content patches and private-server builds, so extend or
            // override it with an optional DispellableDebuffs.tsv (one "Spell Name<TAB>Type" per line;
            // Type is Magic, Curse, Poison or Disease) placed next to this script.
            string[,] seed = new string[,] {
                {"Frost Nova", "Magic"}, {"Polymorph", "Magic"}, {"Curse of Weakness", "Curse"},
                {"Curse of Tongues", "Curse"}, {"Curse of Agony", "Curse"}, {"Curse of Exhaustion", "Curse"},
                {"Curse of the Elements", "Curse"}, {"Deadly Poison", "Poison"}, {"Wound Poison", "Poison"},
                {"Mind-numbing Poison", "Poison"}, {"Crippling Poison", "Poison"}, {"Envenom", "Poison"},
                {"Gangrenous Bite", "Disease"}, {"Mangled Bones", "Disease"}, {"Thrash", "Disease"},
                {"Crypt Fever", "Disease"}, {"Hemorrhage", "Disease"}, {"Faerie Fire", "Magic"},
                {"Hex", "Magic"}, {"Entangling Roots", "Magic"}, {"Fear", "Magic"}, {"Banish", "Magic"}
            };
            for (int i = 0; i < seed.GetLength(0); i++) dispelTypes[seed[i, 0]] = seed[i, 1];
            try {
                string overrideFile = Path.Combine(scriptRoot, "DispellableDebuffs.tsv");
                if (File.Exists(overrideFile)) {
                    foreach (string line in File.ReadAllLines(overrideFile, Encoding.UTF8)) {
                        if (string.IsNullOrWhiteSpace(line) || line.TrimStart().StartsWith("#")) continue;
                        string[] parts = line.Split('\t');
                        if (parts.Length >= 2 && !string.IsNullOrWhiteSpace(parts[0]) && !string.IsNullOrWhiteSpace(parts[1])) dispelTypes[parts[0].Trim()] = parts[1].Trim();
                    }
                }
            } catch { }
        }

        private List<string> EnumerateAllVoiceNames() {
            SortedSet<string> names = new SortedSet<string>(StringComparer.OrdinalIgnoreCase);
            try { foreach (InstalledVoice v in new SpeechSynthesizer().GetInstalledVoices()) if (v.Enabled) names.Add(v.VoiceInfo.Name); } catch { }
            RegistryHive[] hives = new RegistryHive[] { RegistryHive.LocalMachine, RegistryHive.CurrentUser };
            RegistryView[] views = new RegistryView[] { RegistryView.Registry64, RegistryView.Registry32 };
            foreach (RegistryHive hive in hives) {
                foreach (RegistryView view in views) {
                    try {
                        using (RegistryKey baseKey = RegistryKey.OpenBaseKey(hive, view))
                        using (RegistryKey tokens = baseKey.OpenSubKey(@"SOFTWARE\Microsoft\Speech\Voices\Tokens")) {
                            if (tokens == null) continue;
                            foreach (string sub in tokens.GetSubKeyNames()) {
                                try {
                                    using (RegistryKey tokenKey = tokens.OpenSubKey(sub)) {
                                        if (tokenKey == null) continue;
                                        string friendly = tokenKey.GetValue(null) as string;
                                        if (string.IsNullOrWhiteSpace(friendly)) {
                                            using (RegistryKey attrs = tokenKey.OpenSubKey("Attributes")) { if (attrs != null) friendly = attrs.GetValue("Name") as string; }
                                        }
                                        if (!string.IsNullOrWhiteSpace(friendly)) names.Add(friendly);
                                    }
                                } catch { }
                            }
                        }
                    } catch { }
                }
            }
            return new List<string>(names);
        }

        private string FindEspeakExecutable() {
            try { if (File.Exists(espeakExecutable)) return espeakExecutable; } catch { }
            try {
                if (File.Exists(espeakPathFile)) {
                    string saved = File.ReadAllText(espeakPathFile, Encoding.UTF8).Trim();
                    if (File.Exists(saved)) { espeakExecutable = saved; return saved; }
                }
            } catch { }
            string[] candidates = new string[] {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "eSpeak NG\\espeak-ng.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), "eSpeak NG\\espeak-ng.exe")
            };
            foreach (string candidate in candidates) if (File.Exists(candidate)) { espeakExecutable = candidate; return candidate; }
            try {
                string path = Environment.GetEnvironmentVariable("PATH") ?? "";
                foreach (string folder in path.Split(Path.PathSeparator)) {
                    string candidate = Path.Combine(folder.Trim(), "espeak-ng.exe");
                    if (File.Exists(candidate)) { espeakExecutable = candidate; return candidate; }
                }
            } catch { }
            return "";
        }

        private List<string> EnumerateEspeakVoices() {
            List<string> voices = new List<string>();
            if (String.IsNullOrWhiteSpace(FindEspeakExecutable())) return voices;
            voices.AddRange(new string[] { "en-us", "en-gb", "en", "en-us+f2", "en-us+f3", "en-us+f4", "en-us+m2", "en-us+m3" });
            return voices;
        }

        private string FindPiperPython() {
            try {
                if (File.Exists(piperPythonPathFile)) {
                    string saved = File.ReadAllText(piperPythonPathFile, Encoding.UTF8).Trim();
                    if (File.Exists(saved)) return saved;
                }
            } catch { }
            string[] candidates = new string[] {
                Path.Combine(piperRoot, "venv\\Scripts\\python.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs\\Python\\Python312\\python.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs\\Python\\Python313\\python.exe")
            };
            foreach (string candidate in candidates) if (File.Exists(candidate)) return candidate;
            return "";
        }

        private List<KeyValuePair<string, string>> EnumeratePiperVoices() {
            List<KeyValuePair<string, string>> voices = new List<KeyValuePair<string, string>>();
            // Voice files remain visible even if Python is missing; synthesis reports the missing engine separately.
            if (!Directory.Exists(piperModelDirectory)) return voices;
            try {
                foreach (string model in Directory.GetFiles(piperModelDirectory, "*.onnx", SearchOption.AllDirectories)) {
                    if (!File.Exists(model + ".json")) continue;
                    string name = Path.GetFileNameWithoutExtension(model);
                    voices.Add(new KeyValuePair<string, string>(name, model));
                }
            } catch { }
            voices.Sort(delegate(KeyValuePair<string, string> a, KeyValuePair<string, string> b) { return StringComparer.OrdinalIgnoreCase.Compare(a.Key, b.Key); });
            return voices;
        }

        private int CancelPreviousSpeech() {
            int request = System.Threading.Interlocked.Increment(ref speechRequestId);
            lock (ttsLock) {
                try { if (externalVoiceProcess != null && !externalVoiceProcess.HasExited) externalVoiceProcess.Kill(); } catch { }
                try { if (piperPlayer != null) piperPlayer.Stop(); } catch { }
            }
            return request;
        }

        private void SpeakWithPiper(string text, string modelPath, int request, int selectedVolume, int selectedRate) {
            string python = FindPiperPython();
            if (String.IsNullOrWhiteSpace(python) || !File.Exists(modelPath)) { eventStatus.Text = "Piper is not ready. Use Voice setup to install the engine and a voice."; return; }
            System.Threading.ThreadPool.QueueUserWorkItem(delegate {
                string audioPath = Path.Combine(Path.GetTempPath(), "MechanicBeaconPiper-" + Guid.NewGuid().ToString("N") + ".wav");
                string textPath = Path.Combine(Path.GetTempPath(), "MechanicBeaconPiper-" + Guid.NewGuid().ToString("N") + ".txt");
                try {
                    File.WriteAllText(textPath, text.Replace("\r", " ").Replace("\n", " "), new UTF8Encoding(false));
                    double volume = Math.Max(0, Math.Min(2, selectedVolume / 100.0));
                    double lengthScale = Math.Max(0.5, Math.Min(1.5, 1.0 - selectedRate * 0.05));
                    ProcessStartInfo psi = new ProcessStartInfo(python, "-m piper_tts -m \"" + modelPath + "\" -f \"" + audioPath + "\" --volume " + volume.ToString(System.Globalization.CultureInfo.InvariantCulture) + " --length-scale " + lengthScale.ToString(System.Globalization.CultureInfo.InvariantCulture) + " --input-file \"" + textPath + "\"");
                    psi.UseShellExecute = false; psi.CreateNoWindow = true;
                    Process p = Process.Start(psi);
                    if (p == null) return;
                    lock (ttsLock) { if (request != speechRequestId) { try { p.Kill(); } catch { } return; } externalVoiceProcess = p; }
                    p.WaitForExit();
                    if (request == speechRequestId && p.ExitCode == 0 && File.Exists(audioPath)) {
                        System.Media.SoundPlayer player = new System.Media.SoundPlayer(audioPath);
                        lock (ttsLock) { if (request != speechRequestId) return; piperPlayer = player; }
                        player.PlaySync();
                        lock (ttsLock) { if (piperPlayer == player) piperPlayer = null; }
                        player.Dispose();
                    }
                } catch {
                    try { if (!IsDisposed && IsHandleCreated) BeginInvoke((MethodInvoker)delegate { eventStatus.Text = "Piper could not synthesize this alert. Check the selected voice model."; }); } catch { }
                } finally {
                    try { File.Delete(audioPath); } catch { }
                    try { File.Delete(textPath); } catch { }
                }
            });
        }

        private bool IsEspeakChoice() { return voiceBox.SelectedItem != null && voiceBox.SelectedItem.ToString().StartsWith("eSpeak NG: ", StringComparison.OrdinalIgnoreCase); }
        private bool IsPiperChoice() { return voiceBox.SelectedItem != null && voiceBox.SelectedItem.ToString().StartsWith("Piper: ", StringComparison.OrdinalIgnoreCase); }

        private void SpeakText(string text) {
            if (String.IsNullOrWhiteSpace(text)) return;
            int request = CancelPreviousSpeech();
            if (IsPiperChoice()) {
                string modelName = voiceBox.SelectedItem.ToString().Substring("Piper: ".Length).Trim();
                string modelPath;
                if (!piperVoicePaths.TryGetValue(modelName, out modelPath)) { eventStatus.Text = "That Piper voice is not installed. Use Voice setup to refresh the voice list."; return; }
                SpeakWithPiper(text, modelPath, request, (int)volumeUpDown.Value, (int)rateUpDown.Value);
                return;
            }
            if (IsEspeakChoice()) {
                string exe = FindEspeakExecutable();
                if (String.IsNullOrWhiteSpace(exe)) { eventStatus.Text = "eSpeak NG is not installed. Use Add eSpeak NG to locate espeak-ng.exe."; return; }
                string voiceName = voiceBox.SelectedItem.ToString().Substring("eSpeak NG: ".Length).Trim();
                try {
                    if (externalVoiceProcess != null && !externalVoiceProcess.HasExited) externalVoiceProcess.Kill();
                } catch { }
                try {
                    int speed = Math.Max(80, Math.Min(400, 175 + (int)rateUpDown.Value * 12));
                    int volume = Math.Max(0, Math.Min(200, (int)volumeUpDown.Value * 2));
                    string inputFile = Path.Combine(Path.GetTempPath(), "MechanicBeaconVoice-" + Guid.NewGuid().ToString("N") + ".txt");
                    File.WriteAllText(inputFile, text.Replace("\r", " ").Replace("\n", " "), new UTF8Encoding(false));
                    ProcessStartInfo psi = new ProcessStartInfo(exe, "-v " + voiceName + " -s " + speed.ToString() + " -a " + volume.ToString() + " -f \"" + inputFile + "\"");
                    psi.UseShellExecute = false; psi.CreateNoWindow = true;
                    externalVoiceProcess = Process.Start(psi);
                    if (externalVoiceProcess != null) {
                        externalVoiceProcess.EnableRaisingEvents = true;
                        externalVoiceProcess.Exited += delegate { try { File.Delete(inputFile); } catch { } };
                    } else { try { File.Delete(inputFile); } catch { } }
                } catch { eventStatus.Text = "Could not start eSpeak NG. Check the selected executable and voice."; }
                return;
            }
            try { voice.SpeakAsyncCancelAll(); voice.SpeakAsync(text); } catch { }
        }

        private void RefreshVoiceList() {
            string previous = voiceBox.SelectedItem != null ? voiceBox.SelectedItem.ToString() : null;
            bool wasRestoring = restoringVoiceSettings;
            restoringVoiceSettings = true;
            int restore = -1;
            try {
                voiceBox.Items.Clear();
                piperVoicePaths.Clear();
                voiceBox.Items.Add("SAPI5: System default");
                foreach (string name in EnumerateAllVoiceNames()) voiceBox.Items.Add("SAPI5: " + name);
                foreach (string name in EnumerateEspeakVoices()) voiceBox.Items.Add("eSpeak NG: " + name);
                foreach (KeyValuePair<string, string> voiceEntry in EnumeratePiperVoices()) { piperVoicePaths[voiceEntry.Key] = voiceEntry.Value; voiceBox.Items.Add("Piper: " + voiceEntry.Key); }
                restore = previous != null ? voiceBox.Items.IndexOf(previous) : -1;
                if (restore < 0 && previous != null && !previous.StartsWith("SAPI5:", StringComparison.OrdinalIgnoreCase) && !previous.StartsWith("eSpeak NG:", StringComparison.OrdinalIgnoreCase) && !previous.StartsWith("Piper:", StringComparison.OrdinalIgnoreCase)) restore = voiceBox.Items.IndexOf("SAPI5: " + previous);
                voiceBox.SelectedIndex = restore >= 0 ? restore : 0;
            } finally { restoringVoiceSettings = wasRestoring; }
            eventStatus.Text = "Voice list ready: " + (voiceBox.Items.Count - 1) + " voices available, including " + piperVoicePaths.Count + " Piper model(s).";
            if (!wasRestoring && (previous == null || restore >= 0)) { ApplyVoiceSettings(); SaveVoiceSettings(); }
        }

        private void ApplyVoiceSettings() {
            try {
            if (!IsEspeakChoice() && !IsPiperChoice() && voiceBox.SelectedIndex > 0) {
                    string choice = voiceBox.SelectedItem.ToString();
                    string sapiName = choice.StartsWith("SAPI5: ", StringComparison.OrdinalIgnoreCase) ? choice.Substring("SAPI5: ".Length) : choice;
                    if (!String.Equals(sapiName, "System default", StringComparison.OrdinalIgnoreCase)) voice.SelectVoice(sapiName);
                }
            } catch { eventStatus.Text = "Could not select voice: " + voiceBox.SelectedItem + " (using previous voice)."; }
            if (!IsEspeakChoice() && !IsPiperChoice()) { try { voice.Rate = (int)rateUpDown.Value; } catch { } try { voice.Volume = (int)volumeUpDown.Value; } catch { } }
        }

        private void LoadVoiceSettings() {
            restoringVoiceSettings = true;
            try {
                string savedVoice = "";
                if (File.Exists(voiceSettingsFile)) {
                    string[] lines = File.ReadAllLines(voiceSettingsFile, Encoding.UTF8);
                    if (lines.Length > 0) savedVoice = lines[0].Trim().TrimStart('\uFEFF');
                    int rateVal, volVal;
                    if (lines.Length > 1 && int.TryParse(lines[1], out rateVal)) rateUpDown.Value = Math.Max(rateUpDown.Minimum, Math.Min(rateUpDown.Maximum, rateVal));
                    if (lines.Length > 2 && int.TryParse(lines[2], out volVal)) volumeUpDown.Value = Math.Max(volumeUpDown.Minimum, Math.Min(volumeUpDown.Maximum, volVal));
                }
                RefreshVoiceList();
                if (!String.IsNullOrWhiteSpace(savedVoice)) {
                    int idx = voiceBox.Items.IndexOf(savedVoice);
                    if (idx < 0 && !savedVoice.StartsWith("SAPI5:", StringComparison.OrdinalIgnoreCase) && !savedVoice.StartsWith("eSpeak NG:", StringComparison.OrdinalIgnoreCase) && !savedVoice.StartsWith("Piper:", StringComparison.OrdinalIgnoreCase)) idx = voiceBox.Items.IndexOf("SAPI5: " + savedVoice);
                    if (idx >= 0) voiceBox.SelectedIndex = idx;
                    else eventStatus.Text = "Saved voice is unavailable: " + savedVoice + ". Install it to restore that voice.";
                }
            } catch (Exception ex) { eventStatus.Text = "Could not restore saved voice settings: " + ex.Message; }
            finally { restoringVoiceSettings = false; }
            ApplyVoiceSettings();
        }

        private void SaveVoiceSettings() {
            try {
                Directory.CreateDirectory(Path.GetDirectoryName(voiceSettingsFile));
                string chosen = voiceBox.SelectedItem != null ? voiceBox.SelectedItem.ToString() : "SAPI5: System default";
                string tempFile = voiceSettingsFile + ".tmp";
                File.WriteAllLines(tempFile, new string[] { chosen, rateUpDown.Value.ToString(), volumeUpDown.Value.ToString() }, new UTF8Encoding(true));
                if (File.Exists(voiceSettingsFile)) File.Replace(tempFile, voiceSettingsFile, null); else File.Move(tempFile, voiceSettingsFile);
            } catch { }
        }

        private void BrowseEspeakExecutable() {
            using (OpenFileDialog dlg = new OpenFileDialog()) {
                dlg.Title = "Choose eSpeak NG command-line executable";
                dlg.Filter = "eSpeak NG executable (espeak-ng.exe)|espeak-ng.exe|Programs (*.exe)|*.exe|All files (*.*)|*.*";
                string found = FindEspeakExecutable();
                if (!String.IsNullOrWhiteSpace(found)) dlg.FileName = found;
                if (dlg.ShowDialog(this) != DialogResult.OK) return;
                if (!String.Equals(Path.GetFileName(dlg.FileName), "espeak-ng.exe", StringComparison.OrdinalIgnoreCase)) { MessageBox.Show(this, "Choose espeak-ng.exe from the eSpeak NG installation folder.", "eSpeak NG", MessageBoxButtons.OK, MessageBoxIcon.Information); return; }
                espeakExecutable = dlg.FileName;
                try { Directory.CreateDirectory(Path.GetDirectoryName(espeakPathFile)); File.WriteAllText(espeakPathFile, espeakExecutable, Encoding.UTF8); } catch { }
                RefreshVoiceList();
                eventStatus.Text = "eSpeak NG ready. Choose an eSpeak NG voice from the Voice list.";
            }
        }

        private void ShowVoiceSetup() {
            Form f = new Form(); f.Text = "Voice setup"; f.StartPosition = FormStartPosition.CenterParent; f.FormBorderStyle = FormBorderStyle.FixedDialog; f.MaximizeBox = false; f.MinimizeBox = false; f.ClientSize = new Size(470, 250); f.BackColor = Color.FromArgb(15, 21, 31); f.ForeColor = Color.FromArgb(231, 237, 245);
            Label title = new Label(); title.Text = "Choose a speech engine"; title.Left = 22; title.Top = 18; title.Width = 420; title.Height = 28; title.Font = new Font("Segoe UI Semibold", 15, FontStyle.Bold); title.ForeColor = Color.FromArgb(246, 190, 94); f.Controls.Add(title);
            Label detail = new Label(); detail.Text = "Piper voices are local neural TTS models. Once installed, they speak complete alert text offline. SAPI and eSpeak NG voices remain available too."; detail.Left = 24; detail.Top = 54; detail.Width = 420; detail.Height = 50; detail.Font = new Font("Segoe UI", 9); detail.ForeColor = Color.FromArgb(163, 179, 198); f.Controls.Add(detail);
            Button installPiper = AddDialogButton(f, "Install / update Piper voices", 24, 116, 205, 34);
            installPiper.Click += delegate {
                string installer = Path.Combine(scriptRoot, "Install Piper Voices.bat");
                if (!File.Exists(installer)) { MessageBox.Show(f, "Install Piper Voices.bat was not found beside the companion script.", "Piper setup", MessageBoxButtons.OK, MessageBoxIcon.Information); return; }
                try { Process.Start(new ProcessStartInfo(installer) { UseShellExecute = true }); } catch (Exception ex) { MessageBox.Show(f, "Could not start Piper setup:\r\n" + ex.Message, "Piper setup", MessageBoxButtons.OK, MessageBoxIcon.Error); }
            };
            Button addEspeak = AddDialogButton(f, "Add eSpeak NG", 239, 116, 105, 34); addEspeak.Click += delegate { f.Close(); BrowseEspeakExecutable(); };
            Button importSapi = AddDialogButton(f, "Import SAPI .reg", 354, 116, 94, 34); importSapi.Click += delegate { f.Close(); ImportVoiceRegistration(); };
            Label note = new Label(); note.Text = "Piper English female and male starter models are installed by the batch file; model downloads are about 126 MB."; note.Left = 24; note.Top = 164; note.Width = 420; note.Height = 36; note.Font = new Font("Segoe UI", 8); note.ForeColor = Color.FromArgb(140, 158, 180); f.Controls.Add(note);
            Button refresh = AddDialogButton(f, "Refresh voice list", 24, 205, 130, 30); refresh.Click += delegate { RefreshVoiceList(); f.Close(); };
            Button close = AddDialogButton(f, "Close", 354, 205, 94, 30); close.Click += delegate { f.Close(); };
            f.AcceptButton = close; f.ShowDialog(this);
        }

        private Button AddDialogButton(Form parent, string text, int x, int y, int width, int height) {
            Button b = new Button(); b.Text = text; b.Left = x; b.Top = y; b.Width = width; b.Height = height; b.FlatStyle = FlatStyle.Flat; b.FlatAppearance.BorderColor = Color.FromArgb(65, 82, 103); b.BackColor = Color.FromArgb(34, 45, 62); b.ForeColor = Color.FromArgb(238, 243, 249); b.Font = new Font("Segoe UI Semibold", 8, FontStyle.Bold);
            b.MouseEnter += delegate { b.BackColor = Color.FromArgb(39, 91, 88); b.FlatAppearance.BorderColor = Color.FromArgb(81, 194, 177); };
            b.MouseLeave += delegate { b.BackColor = Color.FromArgb(34, 45, 62); b.FlatAppearance.BorderColor = Color.FromArgb(65, 82, 103); };
            b.MouseDown += delegate { b.BackColor = Color.FromArgb(126, 91, 40); b.FlatAppearance.BorderColor = Color.FromArgb(246, 190, 94); };
            b.MouseUp += delegate { if (b.ClientRectangle.Contains(b.PointToClient(Cursor.Position))) { b.BackColor = Color.FromArgb(39, 91, 88); b.FlatAppearance.BorderColor = Color.FromArgb(81, 194, 177); } };
            b.Click += delegate {
                b.BackColor = Color.FromArgb(126, 91, 40); b.FlatAppearance.BorderColor = Color.FromArgb(246, 190, 94); b.FlatAppearance.BorderSize = 2;
                System.Windows.Forms.Timer pulse = new System.Windows.Forms.Timer(); pulse.Interval = 150;
                pulse.Tick += delegate { pulse.Stop(); pulse.Dispose(); if (!b.IsDisposed) { bool active = b.ClientRectangle.Contains(b.PointToClient(Cursor.Position)) || b.Focused; b.BackColor = active ? Color.FromArgb(39, 91, 88) : Color.FromArgb(34, 45, 62); b.FlatAppearance.BorderColor = active ? Color.FromArgb(81, 194, 177) : Color.FromArgb(65, 82, 103); b.FlatAppearance.BorderSize = active ? 2 : 1; } };
                pulse.Start();
            };
            parent.Controls.Add(b); return b;
        }

        private void ImportVoiceRegistration() {
            using (OpenFileDialog dlg = new OpenFileDialog()) {
                dlg.Filter = "Registry files (*.reg)|*.reg";
                dlg.Title = "Import SAPI5 voice registration";
                if (dlg.ShowDialog() != DialogResult.OK) return;
                DialogResult confirm = MessageBox.Show(
                    "This imports a Windows registry file to register a SAPI5 voice.\r\n\r\n" +
                    "Only import .reg files from a voice package you trust - registry files can change any part of Windows, not only voices.\r\n\r\n" +
                    "File: " + dlg.FileName + "\r\n\r\nContinue?",
                    "Confirm voice import", MessageBoxButtons.YesNo, MessageBoxIcon.Warning);
                if (confirm != DialogResult.Yes) return;
                try {
                    ProcessStartInfo psi = new ProcessStartInfo("reg.exe", "import \"" + dlg.FileName + "\"");
                    psi.UseShellExecute = false; psi.CreateNoWindow = true; psi.RedirectStandardError = true; psi.RedirectStandardOutput = true;
                    Process p = Process.Start(psi);
                    string err = p.StandardError.ReadToEnd();
                    p.WaitForExit();
                    if (p.ExitCode == 0) {
                        RefreshVoiceList();
                        MessageBox.Show("Import finished. New voices should now be in the Voice list.", "Voice import", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    } else {
                        MessageBox.Show("reg.exe reported an error importing the file:\r\n" + err, "Voice import failed", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    }
                } catch (Exception ex) {
                    MessageBox.Show("Could not import the registry file: " + ex.Message, "Voice import failed", MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
            }
        }

        public ControlWindow(string logsFolder, string addonFile, string logoFile) {
            Text = "Raid Assist";
            FormBorderStyle = FormBorderStyle.FixedDialog;
            AutoScaleMode = AutoScaleMode.None;
            MaximizeBox = false;
            MinimizeBox = true;
            StartPosition = FormStartPosition.CenterScreen;
            Width = Math.Min(730, Screen.PrimaryScreen.WorkingArea.Width - 12);
            Height = Math.Min(820, Screen.PrimaryScreen.WorkingArea.Height - 12);
            AutoScroll = true;
            AutoScrollMinSize = new Size(680, 934);
            TopMost = false;
            BackColor = Color.FromArgb(15, 21, 31); ForeColor = Color.FromArgb(231, 237, 245);
            overlay = new AlertOverlay();
            savedNameFile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "BeerAndPretzelsMechanicOverlay\\character.txt");
            learnedPatternFile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "BeerAndPretzelsMechanicOverlay\\learned-patterns.tsv");
            voiceSettingsFile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "BeerAndPretzelsMechanicOverlay\\voice.txt");
            espeakPathFile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "BeerAndPretzelsMechanicOverlay\\espeak-path.txt");
            scriptRoot = Path.GetDirectoryName(logoFile) ?? "";
            piperRoot = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "BeerAndPretzelsMechanicOverlay\\Piper");
            piperModelDirectory = Path.Combine(piperRoot, "voices");
            piperPythonPathFile = Path.Combine(piperRoot, "piper-python-path.txt");
            Label stripe = new Label(); stripe.Left = 0; stripe.Top = 0; stripe.Width = 680; stripe.Height = 4; stripe.BackColor = Color.FromArgb(61, 235, 223); Controls.Add(stripe);
            PictureBox logo = new PictureBox(); logo.Left = 20; logo.Top = 15; logo.Width = 54; logo.Height = 54; logo.SizeMode = PictureBoxSizeMode.Zoom; logo.BackColor = Color.Transparent; try { if (File.Exists(logoFile)) logo.Image = Image.FromFile(logoFile); } catch { } Controls.Add(logo);
            Label header = new Label(); header.Text = "Raid Assist"; header.Left = 88; header.Top = 19; header.Width = 350; header.Height = 42; header.Font = new Font("Segoe UI Semibold", 23, FontStyle.Bold); header.ForeColor = Color.FromArgb(246, 190, 94); Controls.Add(header);
            Label badge = new Label(); badge.Text = "RAID TOOLS"; badge.Left = 500; badge.Top = 25; badge.Width = 112; badge.Height = 25; badge.TextAlign = ContentAlignment.MiddleCenter; badge.BackColor = Color.FromArgb(29, 53, 58); badge.ForeColor = Color.FromArgb(122, 218, 196); badge.Font = new Font("Segoe UI", 8, FontStyle.Bold); Controls.Add(badge);
            Label sub = new Label(); sub.Text = "Voice callouts   /   mechanic alerts   /   fight tracking"; sub.Left = 22; sub.Top = 74; sub.Width = 640; sub.Height = 22; sub.ForeColor = Color.FromArgb(158, 176, 199); sub.Font = new Font("Segoe UI", 10, FontStyle.Regular); Controls.Add(sub);
            folderBox = AddTextRow("COMBAT LOG FOLDER", logsFolder, 20, 101, 535);
            Button chooseLogs = AddButton("Browse", 570, 117, 110, 36);
            chooseLogs.Click += delegate { BrowseFolder(folderBox); };
            addonBox = AddTextRow("MECHANIC DATA", addonFile, 20, 161, 535);
            Button chooseAddon = AddButton("Browse", 570, 177, 110, 36);
            chooseAddon.Click += delegate { BrowseFile(addonBox); };
            status = new Label();
            status.Left = 22; status.Top = 220; status.Width = 650; status.Height = 32; status.ForeColor = Color.FromArgb(246, 190, 94); status.Font = new Font("Segoe UI Semibold", 10, FontStyle.Bold);
            status.Text = "Starting watcher... /combatlog must be enabled in WoW.";
            Controls.Add(status);
            eventStatus = new Label(); eventStatus.Left = 22; eventStatus.Top = 254; eventStatus.Width = 650; eventStatus.Height = 24; eventStatus.ForeColor = Color.FromArgb(126, 198, 193); eventStatus.Font = new Font("Segoe UI", 9, FontStyle.Regular); eventStatus.Text = "Combat events: waiting for a WoW log"; Controls.Add(eventStatus);
            characterStatus = new Label(); characterStatus.Left = 22; characterStatus.Top = 286; characterStatus.Width = 650; characterStatus.Height = 34; characterStatus.ForeColor = Color.FromArgb(126, 222, 203); characterStatus.Font = new Font("Segoe UI Semibold", 11, FontStyle.Bold); characterStatus.Text = "Character: waiting for your first attack on a hostile mob"; Controls.Add(characterStatus);
            Label detectionHint = new Label(); detectionHint.Text = "Automatic identity: detected from your own player attack in the live combat log. No name entry needed."; detectionHint.Left = 22; detectionHint.Top = 326; detectionHint.Width = 650; detectionHint.Height = 24; detectionHint.ForeColor = Color.FromArgb(163, 179, 198); detectionHint.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(detectionHint);
            startButton = AddButton("Stop watching", 20, 366, 145, 42);
            startButton.Click += delegate { ToggleWatching(); };
            Button help = AddButton("Logging help", 177, 366, 145, 42);
            help.Click += delegate { MessageBox.Show(
                "START COMBAT LOGGING - STEP BY STEP\r\n\r\n" +
                "1. Open World of Warcraft and log in to your character.\r\n" +
                "2. Press Esc, choose Options (or System), then Network.\r\n" +
                "3. Turn on Advanced Combat Logging. Apply the setting if prompted.\r\n" +
                "4. Return to the game. Before the pull, type /combatlog in chat and press Enter.\r\n" +
                "5. Check this helper: it should say it is following a WoWCombatLog file.\r\n" +
                "6. Start the encounter. Leave combat logging on for the whole fight.\r\n\r\n" +
                "YOUR LOG FOLDER\r\n" + folderBox.Text + "\r\n\r\n" +
                "The file name starts with WoWCombatLog and ends in .txt. Do not choose AccountData.log or another .log file.\r\n\r\n" +
                "AUTOMATIC CHARACTER DETECTION\r\n" +
                "No name entry is needed. Start this companion, enable logging with /combatlog, then attack a hostile mob once. The companion identifies the source marked as your own player in the live combat log and shows the detected character name on screen. It checks again each time it starts, so it will not reuse another character's saved name as your current identity.\r\n\r\n" +
                "To stop, type /combatlog again after the fight. If no file appears, confirm Advanced Combat Logging is enabled, run /combatlog, and check that the folder above exists. You can use Browse to select the Logs folder.",
                "Combat Logging Guide", MessageBoxButtons.OK, MessageBoxIcon.Information); };
            Button hide = AddButton("Hide alert", 334, 366, 140, 42);
            hide.Click += delegate { overlay.Hide(); };
            Button test = AddButton("Test voice + alert", 486, 366, 194, 42);
            test.Click += delegate { Alert("Overlay test", "Spread out and watch for the next mechanic."); status.Text = "Voice and overlay test shown."; };
            Label ocrInfo = new Label(); ocrInfo.Text = "OCR can call known boss HP phases when the boss name and health percent are visible."; ocrInfo.Left = 22; ocrInfo.Top = 432; ocrInfo.Width = 480; ocrInfo.Height = 34; ocrInfo.ForeColor = Color.FromArgb(155, 174, 205); ocrInfo.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(ocrInfo);
            Button ocrInstall = AddButton("Get OCR engine", 520, 426, 160, 38);
            ocrInstall.Click += delegate { MessageBox.Show("Tesseract OCR enables screen text recognition for optional raid tips. Download and install the Windows 64-bit build from the UB Mannheim installer page, then restart this companion.\r\n\r\nThis PC currently has Tesseract OCR 5.5.3 installed.", "Optional screen OCR", MessageBoxButtons.OK, MessageBoxIcon.Information); Process.Start(new ProcessStartInfo("https://github.com/UB-Mannheim/tesseract/wiki") { UseShellExecute = true }); };
            Button viewMechanics = AddButton("View mechanics", 20, 480, 190, 38);
            viewMechanics.Click += delegate { ShowMechanics(); };
            Label listHint = new Label(); listHint.Text = "Browse installed callouts and patterns learned from boss casts."; listHint.Left = 225; listHint.Top = 488; listHint.Width = 450; listHint.Height = 24; listHint.ForeColor = Color.FromArgb(155, 174, 205); listHint.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(listHint);
            Button importRaidMods = AddButton("Import DBM / BigWigs", 20, 530, 230, 36);
            importRaidMods.Click += delegate { ImportRaidHelpers(); };
            Label importHint = new Label(); importHint.Text = "Scans installed DBM / LittleWigs dungeon callouts."; importHint.Left = 265; importHint.Top = 538; importHint.Width = 410; importHint.Height = 22; importHint.ForeColor = Color.FromArgb(155, 174, 205); importHint.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(importHint);
            screenWatch = new CheckBox(); screenWatch.Text = "Screen watch (OCR)   /   read mechanic names and boss health phases"; screenWatch.Left = 22; screenWatch.Top = 578; screenWatch.Width = 650; screenWatch.Height = 26; screenWatch.ForeColor = Color.FromArgb(163, 179, 198); screenWatch.Font = new Font("Segoe UI", 9, FontStyle.Regular); screenWatch.CheckedChanged += delegate { screenWatch.ForeColor = screenWatch.Checked ? Color.FromArgb(122, 218, 196) : Color.FromArgb(163, 179, 198); }; Controls.Add(screenWatch);
            screenTimer = new Timer(); screenTimer.Interval = 2200; screenTimer.Tick += delegate { if (screenWatch.Checked) ScanScreen(); }; screenTimer.Start();
            personalDebuffWatch = new CheckBox(); personalDebuffWatch.Text = "Speak each debuff applied to my character"; personalDebuffWatch.Left = 22; personalDebuffWatch.Top = 616; personalDebuffWatch.Width = 650; personalDebuffWatch.Height = 26; personalDebuffWatch.Checked = true; personalDebuffWatch.ForeColor = Color.FromArgb(122, 218, 196); personalDebuffWatch.Font = new Font("Segoe UI", 9, FontStyle.Regular); personalDebuffWatch.CheckedChanged += delegate { personalDebuffWatch.ForeColor = personalDebuffWatch.Checked ? Color.FromArgb(122, 218, 196) : Color.FromArgb(163, 179, 198); }; Controls.Add(personalDebuffWatch);
            autoTypeDispelWatch = new CheckBox(); autoTypeDispelWatch.Text = "Auto-send known dispel requests to chat"; autoTypeDispelWatch.Left = 22; autoTypeDispelWatch.Top = 654; autoTypeDispelWatch.Width = 400; autoTypeDispelWatch.Height = 26; autoTypeDispelWatch.ForeColor = Color.FromArgb(163, 179, 198); autoTypeDispelWatch.CheckedChanged += delegate { autoTypeDispelWatch.ForeColor = autoTypeDispelWatch.Checked ? Color.FromArgb(255, 130, 218) : Color.FromArgb(163, 179, 198); }; Controls.Add(autoTypeDispelWatch);
            Label dispelChannelLabel = new Label(); dispelChannelLabel.Text = "Chat:"; dispelChannelLabel.Left = 438; dispelChannelLabel.Top = 657; dispelChannelLabel.Width = 36; dispelChannelLabel.Height = 20; dispelChannelLabel.ForeColor = Color.FromArgb(163, 179, 198); Controls.Add(dispelChannelLabel);
            dispelChannelBox = new ComboBox(); dispelChannelBox.Left = 478; dispelChannelBox.Top = 653; dispelChannelBox.Width = 108; dispelChannelBox.DropDownStyle = ComboBoxStyle.DropDownList; dispelChannelBox.Items.AddRange(new object[] { "Party", "Raid", "Guild", "Say", "Yell" }); dispelChannelBox.SelectedIndex = 0; Controls.Add(dispelChannelBox);
            Button testDispel = AddButton("Test dispel chat", 22, 694, 155, 34);
            testDispel.Click += delegate { TypeDispelRequest("TEST DISPEL (please ignore)", "Magic"); };
            Label dispelHint = new Label(); dispelHint.Text = "Sends one real test chat message."; dispelHint.Left = 187; dispelHint.Top = 701; dispelHint.Width = 470; dispelHint.Height = 18; dispelHint.ForeColor = Color.FromArgb(140, 158, 180); dispelHint.Font = new Font("Segoe UI", 8); Controls.Add(dispelHint);
            GroupBox voiceCard = new GroupBox(); voiceCard.Text = "VOICE & SPEECH  /  PICK YOUR ANNOUNCER"; voiceCard.Left = 14; voiceCard.Top = 744; voiceCard.Width = 666; voiceCard.Height = 136; voiceCard.ForeColor = Color.FromArgb(67, 236, 226); voiceCard.Font = new Font("Segoe UI Semibold", 8, FontStyle.Bold); voiceCard.BackColor = Color.FromArgb(20, 27, 46); Controls.Add(voiceCard);
            Label voiceLabel = new Label(); voiceLabel.Text = "VOICE"; voiceLabel.Left = 12; voiceLabel.Top = 29; voiceLabel.Width = 42; voiceLabel.Height = 20; voiceLabel.ForeColor = Color.FromArgb(163, 183, 213); voiceLabel.Font = new Font("Segoe UI Semibold", 8, FontStyle.Bold); voiceCard.Controls.Add(voiceLabel);
            voiceBox = new ComboBox(); voiceBox.Left = 58; voiceBox.Top = 24; voiceBox.Width = 390; voiceBox.Height = 30; voiceBox.DropDownStyle = ComboBoxStyle.DropDownList; voiceBox.MaxDropDownItems = 18; voiceBox.IntegralHeight = false; voiceBox.SelectedIndexChanged += delegate { if (!restoringVoiceSettings) { ApplyVoiceSettings(); SaveVoiceSettings(); } }; voiceBox.GotFocus += delegate { voiceBox.BackColor = Color.FromArgb(34, 53, 75); }; voiceBox.LostFocus += delegate { voiceBox.BackColor = Color.FromArgb(26, 35, 55); }; voiceBox.BackColor = Color.FromArgb(26, 35, 55); voiceBox.ForeColor = Color.FromArgb(239, 245, 255); voiceBox.Font = new Font("Segoe UI", 9, FontStyle.Regular); voiceCard.Controls.Add(voiceBox);
            Button voiceTools = AddButton("Voice setup...", 462, 23, 180, 34); voiceTools.Click += delegate { ShowVoiceSetup(); }; voiceCard.Controls.Add(voiceTools); voiceTools.Location = new Point(462, 23);
            Label rateLabel = new Label(); rateLabel.Text = "Rate"; rateLabel.Left = 12; rateLabel.Top = 83; rateLabel.Width = 35; rateLabel.Height = 20; rateLabel.ForeColor = Color.FromArgb(163, 183, 213); voiceCard.Controls.Add(rateLabel);
            rateUpDown = new NumericUpDown(); rateUpDown.Left = 50; rateUpDown.Top = 78; rateUpDown.Width = 58; rateUpDown.Minimum = -10; rateUpDown.Maximum = 10; rateUpDown.Value = 0; rateUpDown.BackColor = Color.FromArgb(26, 35, 55); rateUpDown.ForeColor = Color.FromArgb(239, 245, 255); rateUpDown.ValueChanged += delegate { if (!restoringVoiceSettings) { ApplyVoiceSettings(); SaveVoiceSettings(); } }; voiceCard.Controls.Add(rateUpDown);
            Label volumeLabel = new Label(); volumeLabel.Text = "Volume"; volumeLabel.Left = 132; volumeLabel.Top = 83; volumeLabel.Width = 52; volumeLabel.Height = 20; volumeLabel.ForeColor = Color.FromArgb(163, 183, 213); voiceCard.Controls.Add(volumeLabel);
            volumeUpDown = new NumericUpDown(); volumeUpDown.Left = 190; volumeUpDown.Top = 78; volumeUpDown.Width = 62; volumeUpDown.Minimum = 0; volumeUpDown.Maximum = 100; volumeUpDown.Value = 100; volumeUpDown.BackColor = Color.FromArgb(26, 35, 55); volumeUpDown.ForeColor = Color.FromArgb(239, 245, 255); volumeUpDown.ValueChanged += delegate { if (!restoringVoiceSettings) { ApplyVoiceSettings(); SaveVoiceSettings(); } }; voiceCard.Controls.Add(volumeUpDown);
            Label voiceHint = new Label(); voiceHint.Text = "SAPI5  /  eSpeak NG  /  Piper neural"; voiceHint.Left = 276; voiceHint.Top = 82; voiceHint.Width = 380; voiceHint.Height = 20; voiceHint.ForeColor = Color.FromArgb(83, 220, 213); voiceHint.Font = new Font("Segoe UI", 8, FontStyle.Regular); voiceCard.Controls.Add(voiceHint);
            Button fightSummary = AddButton("Fight summary", 20, 894, 156, 40); fightSummary.Click += delegate { ShowFightSummary(); };
            Button eventFeed = AddButton("Recent events", 180, 894, 156, 40); eventFeed.Click += delegate { ShowEventFeed(); };
            Button reload = AddButton("Reload changes", 340, 894, 156, 40);
            reload.Click += delegate {
                string scriptPath = Path.Combine(scriptRoot, "MechanicBeaconOverlay.ps1");
                Process replacement = null;
                try {
                    SaveVoiceSettings();
                    ProcessStartInfo psi = new ProcessStartInfo("powershell.exe", "-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + scriptPath + "\" -SkipUpdate");
                    psi.UseShellExecute = false; psi.CreateNoWindow = true; psi.WorkingDirectory = scriptRoot;
                    replacement = Process.Start(psi);
                    if (replacement == null) throw new InvalidOperationException("Windows did not start the replacement process.");
                    DateTime deadline = DateTime.UtcNow.AddSeconds(8);
                    bool ready = false;
                    while (DateTime.UtcNow < deadline && !replacement.HasExited) {
                        Application.DoEvents(); replacement.Refresh();
                        if (replacement.MainWindowHandle != IntPtr.Zero && String.Equals(replacement.MainWindowTitle, "Raid Assist", StringComparison.Ordinal) && replacement.Responding) { ready = true; break; }
                        System.Threading.Thread.Sleep(100);
                    }
                    if (!ready) throw new InvalidOperationException("The new window did not finish opening. This window is staying open so you can keep working.");
                    Close();
                } catch (Exception ex) {
                    try { if (replacement != null && !replacement.HasExited && replacement.MainWindowHandle == IntPtr.Zero) replacement.Kill(); } catch { }
                    MessageBox.Show(this, "Could not reload the overlay:\r\n" + ex.Message, "Reload failed", MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
            };
            Button checkUpdates = AddButton("Check for updates", 500, 894, 156, 40);
            checkUpdates.Click += delegate {
                try {
                    string scriptPath = Path.Combine(scriptRoot, "MechanicBeaconOverlay.ps1");
                    if (!File.Exists(scriptPath)) throw new FileNotFoundException("The companion script was not found.", scriptPath);
                    ProcessStartInfo psi = new ProcessStartInfo("powershell.exe", "-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + scriptPath + "\" -CheckUpdate -ParentProcessId " + Process.GetCurrentProcess().Id);
                    psi.UseShellExecute = false; psi.CreateNoWindow = true; psi.WorkingDirectory = scriptRoot;
                    Process updater = Process.Start(psi);
                    if (updater == null) throw new InvalidOperationException("Windows did not start the update check.");
                    eventStatus.Text = "Checking GitHub for companion updates...";
                    System.Windows.Forms.Timer updateStatusTimer = new System.Windows.Forms.Timer(); updateStatusTimer.Interval = 500;
                    updateStatusTimer.Tick += delegate {
                        try { updater.Refresh(); if (updater.HasExited) { updateStatusTimer.Stop(); updateStatusTimer.Dispose(); if (!IsDisposed) eventStatus.Text = "Update check finished. See the update prompt for the result."; } } catch { updateStatusTimer.Stop(); updateStatusTimer.Dispose(); }
                    };
                    updateStatusTimer.Start();
                } catch (Exception ex) {
                    MessageBox.Show(this, "Could not start the update check:\r\n" + ex.Message, "Update check failed", MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
            };
            timerTick.Interval = 200; timerTick.Tick += delegate { UpdateTimer(); }; timerTick.Start();
            pollTimer = new Timer();
            pollTimer.Interval = 350;
            pollTimer.Tick += delegate { Poll(); };
            mycosisDispelTimer = new Timer();
            mycosisDispelTimer.Interval = 4000;
            mycosisDispelTimer.Tick += delegate {
                mycosisDispelTimer.Stop();
                if (pendingMycosisSpell.Length > 0 && !IsDisposed && autoTypeDispelWatch.Checked) {
                    string queuedSpell = pendingMycosisSpell, queuedType = pendingMycosisType;
                    pendingMycosisSpell = ""; pendingMycosisType = "";
                    TypeDispelRequest(queuedSpell, queuedType, true);
                }
            };
            notes = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
            LoadDispelTypes(Path.GetDirectoryName(logoFile));
            LoadVoiceSettings();
            LoadLearnedPatterns();
            bosses = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            Shown += delegate { AutoScrollPosition = Point.Empty; ToggleWatching(); ImportRaidHelpers(); };
            FormClosed += delegate { SaveLearnedPatterns(); pollTimer.Stop(); screenTimer.Stop(); mycosisDispelTimer.Stop(); overlay.Close(); if (logo.Image != null) logo.Image.Dispose(); };
        }

        private TextBox AddTextRow(string label, string value, int x, int y, int width) {
            Label l = new Label(); l.Text = label; l.Left = x; l.Top = y; l.Width = 360; l.Height = 18; l.ForeColor = Color.FromArgb(163, 179, 198); l.Font = new Font("Segoe UI", 8, FontStyle.Bold); Controls.Add(l);
            TextBox box = new TextBox(); box.Text = value; box.Left = x; box.Top = y + 20; box.Width = width; box.Height = 26; box.BackColor = Color.FromArgb(29, 38, 53); box.ForeColor = Color.FromArgb(231, 237, 245); box.BorderStyle = BorderStyle.FixedSingle; box.Font = new Font("Segoe UI", 10, FontStyle.Regular); Controls.Add(box);
            return box;
        }
        private Button AddButton(string text, int x, int y, int width, int height) {
            Button b = new Button(); b.Text = text; b.Left = x; b.Top = y; b.Width = width; b.Height = height; b.FlatStyle = FlatStyle.Flat; b.FlatAppearance.BorderColor = Color.FromArgb(65, 82, 103); b.FlatAppearance.MouseOverBackColor = Color.FromArgb(47, 67, 83); b.BackColor = Color.FromArgb(34, 45, 62); b.ForeColor = Color.FromArgb(238, 243, 249); b.Font = new Font("Segoe UI Semibold", 9, FontStyle.Bold);
            if (text == "Test voice + alert" || text == "Fight summary" || text == "Check for updates") { b.BackColor = Color.FromArgb(35, 65, 79); b.FlatAppearance.BorderColor = Color.FromArgb(45, 205, 196); b.FlatAppearance.MouseOverBackColor = Color.FromArgb(43, 91, 105); }
            Color resting = b.BackColor, edge = b.FlatAppearance.BorderColor;
            b.FlatAppearance.BorderSize = 1;
            b.MouseEnter += delegate { b.BackColor = Color.FromArgb(34, 82, 99); b.FlatAppearance.BorderColor = Color.FromArgb(61, 235, 223); b.FlatAppearance.BorderSize = 2; };
            b.MouseLeave += delegate { b.BackColor = resting; b.FlatAppearance.BorderColor = edge; b.FlatAppearance.BorderSize = 1; };
            b.MouseDown += delegate { b.BackColor = Color.FromArgb(113, 48, 112); b.FlatAppearance.BorderColor = Color.FromArgb(255, 95, 205); };
            b.MouseUp += delegate { if (b.ClientRectangle.Contains(b.PointToClient(Cursor.Position))) { b.BackColor = Color.FromArgb(34, 82, 99); b.FlatAppearance.BorderColor = Color.FromArgb(61, 235, 223); } };
            b.Click += delegate { b.BackColor = Color.FromArgb(113, 48, 112); b.FlatAppearance.BorderColor = Color.FromArgb(255, 95, 205); b.FlatAppearance.BorderSize = 2; System.Windows.Forms.Timer pulse = new System.Windows.Forms.Timer(); pulse.Interval = 180; pulse.Tick += delegate { pulse.Stop(); pulse.Dispose(); if (!b.IsDisposed) { bool active = b.ClientRectangle.Contains(b.PointToClient(Cursor.Position)) || b.Focused; b.BackColor = active ? Color.FromArgb(34, 82, 99) : resting; b.FlatAppearance.BorderColor = active ? Color.FromArgb(61, 235, 223) : edge; b.FlatAppearance.BorderSize = active ? 2 : 1; } }; pulse.Start(); };
            b.GotFocus += delegate { b.FlatAppearance.BorderColor = Color.FromArgb(61, 235, 223); b.FlatAppearance.BorderSize = 2; };
            b.LostFocus += delegate { b.FlatAppearance.BorderColor = edge; b.FlatAppearance.BorderSize = 1; };
            Controls.Add(b); return b;
        }
        private void BrowseFolder(TextBox box) {
            using (FolderBrowserDialog d = new FolderBrowserDialog()) {
                d.SelectedPath = Directory.Exists(box.Text) ? box.Text : "";
                if (d.ShowDialog(this) == DialogResult.OK) box.Text = d.SelectedPath;
            }
        }
        private void BrowseFile(TextBox box) {
            using (OpenFileDialog d = new OpenFileDialog()) {
                d.Filter = "Beer And Pretzels combat data|MechanicBeaconCombatData.tsv|TSV files|*.tsv|All files|*.*";
                d.FileName = File.Exists(box.Text) ? box.Text : "";
                if (d.ShowDialog(this) == DialogResult.OK) { box.Text = d.FileName; LoadNotes(d.FileName); }
            }
        }
        private void LoadNotes(string file) {
            notes.Clear(); bosses.Clear();
            if (!File.Exists(file)) return;
            foreach (string line in File.ReadAllLines(file, Encoding.UTF8)) {
                List<string> c = ParseCsv(line.Replace('\t', ','));
                if (c.Count < 5 || c[0] == "Boss") continue;
                string boss = c[0], spellId = c[1], events = c[2], action = c[3];
                if (String.IsNullOrWhiteSpace(boss) || String.IsNullOrWhiteSpace(spellId) || String.IsNullOrWhiteSpace(action)) continue;
                bosses.Add(boss);
                if (!notes.ContainsKey(boss)) notes[boss] = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                notes[boss][spellId] = action;
                double seconds; if (Double.TryParse(c[4], System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out seconds) && seconds > 0) timers[boss + "|" + spellId] = seconds;
            }
            string luaFile = Path.Combine(Path.GetDirectoryName(file), "MechanicBeacon.lua");
            if (File.Exists(luaFile)) {
                Regex luaNote = new Regex("^\\s*\\[\\\"(?<spell>[^\\\"]+)\\\"\\]\\s*=\\s*\\\"(?<note>.*)\\\",?\\s*$");
                Regex luaBoss = new Regex("^\\s{4}\\[\\\"(?<boss>[^\\\"]+)\\\"\\]\\s*=\\s*\\{\\s*$");
                string currentBoss = null;
                foreach (string luaLine in File.ReadAllLines(luaFile, Encoding.UTF8)) {
                    Match bm = luaBoss.Match(luaLine);
                    if (bm.Success) { currentBoss = bm.Groups["boss"].Value; if (!namedNotes.ContainsKey(currentBoss)) namedNotes[currentBoss] = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); continue; }
                    Match lm = luaNote.Match(luaLine);
                    if (lm.Success && lm.Groups["spell"].Value != "Encounter plan") {
                        string spellName = lm.Groups["spell"].Value;
                        string note = lm.Groups["note"].Value.Replace("\\n", " ").Replace("\\\"", "\"");
                        if (currentBoss != null && spellName.Length >= 3) {
                            namedNotes[currentBoss][spellName] = note;
                            if (spellName.Length >= 5) screenNotes[currentBoss + "|" + spellName] = note;
                        }
                    }
                    if (currentBoss != null && luaLine.Trim() == "},") currentBoss = null;
                }
            }
        }
        private static string EncodeLearnedField(string value) { return Convert.ToBase64String(Encoding.UTF8.GetBytes(value ?? "")); }
        private static string DecodeLearnedField(string value) { try { return Encoding.UTF8.GetString(Convert.FromBase64String(value)); } catch { return ""; } }
        private static string LearnedSpellKey(string boss, string spellId) { return (boss ?? "") + "|" + (spellId ?? ""); }
        private void RecordLearnedCast(string boss, string sourceGuid, string spellId, string spellName, string eventName) {
            if (String.IsNullOrWhiteSpace(boss) || String.IsNullOrWhiteSpace(spellId) || !sourceGuid.StartsWith("Creature-", StringComparison.OrdinalIgnoreCase)) return;
            if (!bosses.Contains(boss) && !namedNotes.ContainsKey(boss)) return;
            string key = LearnedSpellKey(boss, spellId);
            DateTime now = DateTime.UtcNow;
            lock (learnedPatternLock) {
                DateTime previousTime;
                if (lastLearnedSpellAt.TryGetValue(key, out previousTime) && (now - previousTime).TotalSeconds < 1.5) return;
                LearnedPattern pattern;
                if (!learnedPatterns.TryGetValue(key, out pattern)) {
                    pattern = new LearnedPattern(); pattern.Boss = boss; pattern.SpellId = spellId; pattern.SpellName = spellName ?? ""; pattern.MinInterval = Double.MaxValue; learnedPatterns[key] = pattern;
                }
                pattern.Count++; if (!String.IsNullOrWhiteSpace(spellName)) pattern.SpellName = spellName;
                if (lastLearnedSpellAt.TryGetValue(key, out previousTime)) {
                    double interval = (now - previousTime).TotalSeconds;
                    if (interval >= 2 && interval <= 1800) {
                        pattern.IntervalSamples++;
                        pattern.MeanInterval += (interval - pattern.MeanInterval) / pattern.IntervalSamples;
                        pattern.MinInterval = Math.Min(pattern.MinInterval, interval); pattern.MaxInterval = Math.Max(pattern.MaxInterval, interval);
                    }
                }
                string previousSpell;
                if (lastLearnedSpellByBoss.TryGetValue(boss, out previousSpell) && previousSpell != spellId) {
                    DateTime bossPreviousTime;
                    if (lastLearnedSpellAt.TryGetValue(LearnedSpellKey(boss, previousSpell), out bossPreviousTime)) {
                        double gap = (now - bossPreviousTime).TotalSeconds;
                        if (gap >= 0.5 && gap <= 180) {
                            string transitionKey = boss + "|" + previousSpell + ">" + spellId;
                            LearnedTransition transition;
                            if (!learnedTransitions.TryGetValue(transitionKey, out transition)) {
                                transition = new LearnedTransition(); transition.Boss = boss; transition.FromSpellId = previousSpell; transition.ToSpellId = spellId; transition.ToSpellName = spellName ?? ""; transition.MinGap = Double.MaxValue; learnedTransitions[transitionKey] = transition;
                            }
                            transition.Count++; if (!String.IsNullOrWhiteSpace(spellName)) transition.ToSpellName = spellName;
                            transition.MeanGap += (gap - transition.MeanGap) / transition.Count;
                            transition.MinGap = Math.Min(transition.MinGap, gap); transition.MaxGap = Math.Max(transition.MaxGap, gap);
                            transition.LastSeenTicks = now.Ticks;
                        }
                    }
                }
                lastLearnedSpellAt[key] = now; lastLearnedSpellByBoss[boss] = spellId; pattern.LastSeenTicks = now.Ticks;
                if (lastLearnedPatternSave == DateTime.MinValue || (now - lastLearnedPatternSave).TotalSeconds >= 15) SaveLearnedPatterns();
            }
        }
        private void LoadLearnedPatterns() {
            try {
                if (!File.Exists(learnedPatternFile)) return;
                foreach (string line in File.ReadAllLines(learnedPatternFile, Encoding.UTF8)) {
                    string[] c = line.Split('\t');
                    if (c.Length < 9) continue;
                    if (c[0] == "M") {
                        LearnedPattern p = new LearnedPattern(); p.Boss = DecodeLearnedField(c[1]); p.SpellId = c[2]; p.SpellName = DecodeLearnedField(c[3]);
                        p.Count = Int32.Parse(c[4], System.Globalization.CultureInfo.InvariantCulture); p.IntervalSamples = Int32.Parse(c[5], System.Globalization.CultureInfo.InvariantCulture);
                        p.MeanInterval = Double.Parse(c[6], System.Globalization.CultureInfo.InvariantCulture); p.MinInterval = Double.Parse(c[7], System.Globalization.CultureInfo.InvariantCulture); p.MaxInterval = Double.Parse(c[8], System.Globalization.CultureInfo.InvariantCulture); if (p.IntervalSamples == 0) p.MinInterval = Double.MaxValue;
                        if (c.Length > 9) Int64.TryParse(c[9], out p.LastSeenTicks); learnedPatterns[LearnedSpellKey(p.Boss, p.SpellId)] = p;
                    } else if (c[0] == "T" && c.Length >= 10) {
                        LearnedTransition t = new LearnedTransition(); t.Boss = DecodeLearnedField(c[1]); t.FromSpellId = c[2]; t.ToSpellId = c[3]; t.ToSpellName = DecodeLearnedField(c[4]);
                        t.Count = Int32.Parse(c[5], System.Globalization.CultureInfo.InvariantCulture); t.MeanGap = Double.Parse(c[6], System.Globalization.CultureInfo.InvariantCulture); t.MinGap = Double.Parse(c[7], System.Globalization.CultureInfo.InvariantCulture); t.MaxGap = Double.Parse(c[8], System.Globalization.CultureInfo.InvariantCulture); Int64.TryParse(c[9], out t.LastSeenTicks);
                        learnedTransitions[t.Boss + "|" + t.FromSpellId + ">" + t.ToSpellId] = t;
                    }
                }
            } catch { }
        }
        private void SaveLearnedPatterns() {
            lock (learnedPatternLock) {
                try {
                    List<string> lines = new List<string>();
                    foreach (LearnedPattern p in learnedPatterns.Values) lines.Add("M\t" + EncodeLearnedField(p.Boss) + "\t" + p.SpellId + "\t" + EncodeLearnedField(p.SpellName) + "\t" + p.Count.ToString(System.Globalization.CultureInfo.InvariantCulture) + "\t" + p.IntervalSamples.ToString(System.Globalization.CultureInfo.InvariantCulture) + "\t" + p.MeanInterval.ToString("R", System.Globalization.CultureInfo.InvariantCulture) + "\t" + (p.MinInterval == Double.MaxValue ? 0 : p.MinInterval).ToString("R", System.Globalization.CultureInfo.InvariantCulture) + "\t" + p.MaxInterval.ToString("R", System.Globalization.CultureInfo.InvariantCulture) + "\t" + p.LastSeenTicks.ToString(System.Globalization.CultureInfo.InvariantCulture));
                    foreach (LearnedTransition t in learnedTransitions.Values) lines.Add("T\t" + EncodeLearnedField(t.Boss) + "\t" + t.FromSpellId + "\t" + t.ToSpellId + "\t" + EncodeLearnedField(t.ToSpellName) + "\t" + t.Count.ToString(System.Globalization.CultureInfo.InvariantCulture) + "\t" + t.MeanGap.ToString("R", System.Globalization.CultureInfo.InvariantCulture) + "\t" + (t.MinGap == Double.MaxValue ? 0 : t.MinGap).ToString("R", System.Globalization.CultureInfo.InvariantCulture) + "\t" + t.MaxGap.ToString("R", System.Globalization.CultureInfo.InvariantCulture) + "\t" + t.LastSeenTicks.ToString(System.Globalization.CultureInfo.InvariantCulture));
                    string dir = Path.GetDirectoryName(learnedPatternFile); if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
                    string temp = learnedPatternFile + ".tmp"; File.WriteAllLines(temp, lines.ToArray(), new UTF8Encoding(false));
                    if (File.Exists(learnedPatternFile)) File.Copy(temp, learnedPatternFile, true); else File.Move(temp, learnedPatternFile);
                    lastLearnedPatternSave = DateTime.UtcNow;
                } catch { }
            }
        }
        private void ToggleWatching() {
            if (pollTimer.Enabled) { pollTimer.Stop(); startButton.Text = "Start watching"; status.Text = "Stopped."; return; }
            LoadNotes(addonBox.Text);
            if (notes.Count == 0) { status.Text = "No mechanic notes found. Select the installed BeerAndPretzels\\MechanicBeaconCombatData.tsv file."; return; }
            pollTimer.Start(); startButton.Text = "Stop watching"; status.Text = "Watching for WoWCombatLog*.txt. Start /combatlog in game.";
            // The timer performs the initial read after the window has painted.
        }
        private string FindNewestLog() {
            string dir = folderBox.Text.Trim();
            if (!Directory.Exists(dir)) return null;
            string[] files = Directory.GetFiles(dir, "WoWCombatLog*.txt");
            if (files.Length == 0) return null;
            string newest = files[0];
            for (int i = 1; i < files.Length; i++) if (File.GetLastWriteTimeUtc(files[i]) > File.GetLastWriteTimeUtc(newest)) newest = files[i];
            return newest;
        }
        private void Poll() {
            try {
                string file = FindNewestLog();
                if (file == null) { status.Text = "No combat log file yet. In WoW, type /combatlog to start one."; eventStatus.Text = "Combat events : no WoWCombatLog*.txt file found in the selected folder"; return; }
                if (!String.Equals(file, activeFile, StringComparison.OrdinalIgnoreCase)) {
                    activeFile = file;
                    FileInfo info = new FileInfo(file);
                    long fileLength = info.Length;
                    bool recentlyUpdated = (DateTime.UtcNow - info.LastWriteTimeUtc).TotalMinutes <= 30;
                    offset = recentlyUpdated ? Math.Max(0, fileLength - 262144) : fileLength;
                    pending = "";
                    lastLogActivity = DateTime.UtcNow;
                    logIdleNoticeShown = false;
                    detectedPlayer = "";
                    recentEvents.Clear();
                    lock (healthPhaseLock) seenHealthPhaseTriggers.Clear();
                    combatEventsRead = 0;
                    fightDamageEvents = fightHealingEvents = fightInterrupts = fightDeaths = fightPersonalDebuffs = 0;
                    encounterActive = false; fightStarted = DateTime.MinValue; lastFightDuration = TimeSpan.Zero; currentEncounter = "No encounter detected";
                    characterStatus.Text = "Character: waiting for your attack on a hostile mob";
                    status.Text = "Following current log " + Path.GetFileName(file) + " - watching live combat events.";
                    eventStatus.Text = recentlyUpdated ? "Current log: loading its latest combat events" : "Current log connected - waiting for new lines";
                    RecordRecent(recentlyUpdated ? "Current log: " + Path.GetFileName(file) + " - reading its latest events" : "Current log: " + Path.GetFileName(file) + " - waiting for live combat events");
                }
                using (FileStream fs = new FileStream(activeFile, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
                    if (fs.Length < offset) { offset = 0; pending = ""; }
                    long oldOffset = offset;
                    fs.Position = offset;
                    using (StreamReader sr = new StreamReader(fs, new UTF8Encoding(false), true, 4096, true)) {
                        pending += sr.ReadToEnd();
                        offset = fs.Position;
                    }
                    if (offset > oldOffset) { lastLogActivity = DateTime.UtcNow; if (logIdleNoticeShown) { status.Text = "Combat log active - receiving new events."; RecordRecent("Combat log resumed - receiving new events"); } logIdleNoticeShown = false; }
                }
                int end;
                while ((end = pending.IndexOf('\n')) >= 0) {
                    string line = pending.Substring(0, end).TrimEnd('\r');
                    pending = pending.Substring(end + 1);
                    ProcessLine(line);
                }
                if (lastLogActivity != DateTime.MinValue && (DateTime.UtcNow - lastLogActivity).TotalSeconds > 12 && !logIdleNoticeShown) {
                    eventStatus.Text = "Combat events: no new log lines - type /combatlog in WoW, then attack once";
                    status.Text = "WoW is not writing new combat events. Type /combatlog in game, then attack a hostile mob.";
                    RecordRecent("No new log lines: type /combatlog in WoW, then attack a hostile mob");
                    logIdleNoticeShown = true;
                }
            } catch (Exception ex) { status.Text = "Log read issue: " + ex.Message; }
        }
        private static List<string> ParseCsv(string text) {
            List<string> fields = new List<string>(); StringBuilder field = new StringBuilder(); bool quoted = false;
            for (int i = 0; i < text.Length; i++) {
                char c = text[i];
                if (c == '"') { if (quoted && i + 1 < text.Length && text[i + 1] == '"') { field.Append('"'); i++; } else quoted = !quoted; }
                else if (c == ',' && !quoted) { fields.Add(field.ToString()); field.Length = 0; }
                else field.Append(c);
            }
            fields.Add(field.ToString()); return fields;
        }
        private void ProcessLine(string line) {
            // WoW Forever writes five fractional timestamp digits (some clients write three or six).
            Match m = Regex.Match(line, "^\\d{1,2}/\\d{1,2}(?:/\\d{2,4})?\\s+\\d{2}:\\d{2}:\\d{2}\\.\\d{3,7}\\s+(?<csv>.*)$");
            if (!m.Success) return;
            List<string> f = ParseCsv(m.Groups["csv"].Value);
            if (f.Count == 0) return;
            string ev = f[0];
            if (ev == "ENCOUNTER_START") {
                lock (healthPhaseLock) seenHealthPhaseTriggers.Clear();
                lastLearnedSpellByBoss.Clear();
                currentEncounter = f.Count > 2 ? f[2] : "Encounter"; fightStarted = DateTime.UtcNow; lastFightDuration = TimeSpan.Zero; encounterActive = true;
                fightDamageEvents = fightHealingEvents = fightInterrupts = fightDeaths = fightPersonalDebuffs = 0;
                RecordRecent("FIGHT START: " + currentEncounter); status.Text = "Encounter started: " + currentEncounter; return;
            }
            if (ev == "ENCOUNTER_END") {
                lock (healthPhaseLock) seenHealthPhaseTriggers.Clear();
                lastLearnedSpellByBoss.Clear();
                string result = f.Count > 5 && f[5] == "1" ? "KILL" : "WIPE / ENDED";
                if (fightStarted != DateTime.MinValue) lastFightDuration = DateTime.UtcNow - fightStarted; encounterActive = false;
                RecordRecent("FIGHT END: " + currentEncounter + " - " + result); status.Text = "Encounter ended: " + currentEncounter + " - " + result; return;
            }
            if (f.Count < 3) return;
            if (ev == "UNIT_DIED" || ev == "UNIT_DESTROYED") fightDeaths++;
            if (ev == "SPELL_INTERRUPT") fightInterrupts++;
            if (ev.Contains("DAMAGE")) fightDamageEvents++;
            if (ev.Contains("HEAL")) fightHealingEvents++;
            bool combatEvent = ev.StartsWith("SPELL_", StringComparison.Ordinal) || ev.StartsWith("SWING_", StringComparison.Ordinal) || ev == "RANGE_DAMAGE" || ev == "PARTY_KILL" || ev == "UNIT_DIED" || ev == "UNIT_DESTROYED" || ev == "ENVIRONMENTAL_DAMAGE";
            if (combatEvent) {
                combatEventsRead++;
                string actor = f.Count > 2 ? f[2] : "?"; string target = f.Count > 6 ? f[6] : "?";
                string detail = ev.StartsWith("SPELL_", StringComparison.Ordinal) && f.Count > 10 ? " | " + f[10] : "";
                if (ev == "UNIT_DIED" || ev == "UNIT_DESTROYED") RecordRecent("DEATH: " + target);
                else if (ev == "PARTY_KILL") RecordRecent("KILL: " + actor + " defeated " + target);
                else if (ev == "SPELL_INTERRUPT") RecordRecent("INTERRUPT: " + actor + " stopped " + target + detail);
                else RecordRecent(ev + ": " + actor + " -> " + target + detail);
                if (combatEventsRead % 5 == 1) eventStatus.Text = "Combat events: reading " + combatEventsRead + " - latest " + ev + " - " + actor + " -> " + target;
            }
            if (f.Count < 11) return;
            if (ev == "SPELL_CAST_START" || ev == "SPELL_CAST_SUCCESS") RecordLearnedCast(f[2], f[1], f[9], f[10], ev);
            // Detect only from a player-owned attack directed at a creature. The MINE
            // affiliation bit prevents party members from being mistaken for this player.
            bool attackEvent = ev.IndexOf("DAMAGE", StringComparison.Ordinal) >= 0 || ev.IndexOf("MISSED", StringComparison.Ordinal) >= 0 || ev == "SPELL_CAST_SUCCESS";
            bool targetsCreature = f.Count > 5 && f[5].StartsWith("Creature-", StringComparison.OrdinalIgnoreCase);
            if (attackEvent && targetsCreature) {
                string srcFlagText = f[3].StartsWith("0x", StringComparison.OrdinalIgnoreCase) ? f[3].Substring(2) : f[3];
                uint srcFlags;
                if (f[1].StartsWith("Player-", StringComparison.OrdinalIgnoreCase) && (UInt32.TryParse(srcFlagText, System.Globalization.NumberStyles.HexNumber, null, out srcFlags) && (srcFlags & 0x1) != 0) && !String.IsNullOrWhiteSpace(f[2])) {
                    if (!String.Equals(detectedPlayer, f[2], StringComparison.OrdinalIgnoreCase)) {
                        detectedPlayer = f[2]; characterStatus.Text = "Character detected: " + detectedPlayer + " - aura alerts filtered to this character"; characterStatus.ForeColor = Color.FromArgb(122, 218, 196); characterStatus.Refresh();
                        try { Directory.CreateDirectory(Path.GetDirectoryName(savedNameFile)); File.WriteAllText(savedNameFile, detectedPlayer, Encoding.UTF8); } catch { }
                    }
                }
            }
            bool calloutEvent = ev.StartsWith("SPELL_", StringComparison.Ordinal);
            if (!calloutEvent) return;
            string boss = f[2], spell = f[9], spellName = f[10];
            if (String.IsNullOrWhiteSpace(boss) || (String.IsNullOrWhiteSpace(spell) && String.IsNullOrWhiteSpace(spellName))) return;
            bool auraApplied = ev == "SPELL_AURA_APPLIED" || ev == "SPELL_AURA_APPLIED_DOSE" || ev == "SPELL_AURA_REFRESH";
            bool appliedToPlayer = detectedPlayer.Length > 0 && String.Equals(f[6], detectedPlayer, StringComparison.OrdinalIgnoreCase);
            if (auraApplied && appliedToPlayer && personalDebuffWatch.Checked && f.Count > 12 && f[12] == "DEBUFF") {
                fightPersonalDebuffs++;
                DateTime alertNow = DateTime.UtcNow, previousDebuff;
                if (!lastPersonalDebuffAlerts.TryGetValue(spell, out previousDebuff) || (alertNow - previousDebuff).TotalSeconds > 18) {
                    lastPersonalDebuffAlerts[spell] = alertNow;
                    Alert("DEBUFF ON YOU: " + spellName, "You have " + spellName + ". Follow the raid assignment and move only as directed.");
                    eventStatus.Text = "Personal debuff : " + spellName + " applied to " + detectedPlayer;
                    string knownDispelType;
                    if (autoTypeDispelWatch.Checked) {
                        if (TryGetDispelType(spellName, out knownDispelType)) {
                            if (spellName.IndexOf("Mycosis", StringComparison.OrdinalIgnoreCase) >= 0) {
                                pendingMycosisSpell = spellName; pendingMycosisType = knownDispelType;
                                mycosisDispelTimer.Stop(); mycosisDispelTimer.Start();
                                eventStatus.Text = "Mycosis detected; dispel request queued for 4 seconds.";
                            } else TypeDispelRequest(spellName, knownDispelType);
                        }
                        else eventStatus.Text = "Debuff detected but not classified for dispel: " + spellName + " (add it to DispellableDebuffs.tsv)";
                    }
                }
            }
            Dictionary<string, string> bossNotes;
            string note;
            if (!notes.TryGetValue(boss, out bossNotes) || !bossNotes.TryGetValue(spell, out note)) {
                if (!TryNamedNote(boss, spellName, out note) && !TryImportedNote(boss, spell, out note)) return;
            }
            if (!encounterActive && fightStarted == DateTime.MinValue) { currentEncounter = boss; fightStarted = DateTime.UtcNow; encounterActive = true; }
            string key = boss + "|" + (String.IsNullOrWhiteSpace(spell) ? spellName : spell);
            DateTime now = DateTime.UtcNow, last;
            if (lastAlerts.TryGetValue(key, out last) && (now - last).TotalSeconds < 7) return;
            lastAlerts[key] = now;
            Alert(spell, note);
            double seconds;
            if (timers.TryGetValue(boss + "|" + spell, out seconds)) { timerEnds = DateTime.UtcNow.AddSeconds(seconds); timerLabel = boss + " mechanic"; }
            status.Text = "Callout: " + boss + " - " + (String.IsNullOrWhiteSpace(spellName) ? spell : spellName);
        }
        private bool TryNamedNote(string boss, string spellName, out string note) {
            note = null; Dictionary<string, string> byName;
            if (namedNotes.TryGetValue(boss, out byName) && byName.TryGetValue(spellName, out note)) return true;
            string key = (boss ?? "").Trim().ToLowerInvariant();
            string profile = null;
            if (key == "bandalar") profile = "Bandalar, Summit Guardian";
            else if (key == "broodweaver arrax" || key == "khalith") profile = "Khalith the Dreadspinner";
            else if (key == "vaelorian" || key == "vaelorian the sightless" || key == "basaltus" || key == "basaltus the colossus" || key.StartsWith("astraea")) profile = "Time-Lost Battalion";
            else if (key == "stormwraith") profile = "Sylvestris Dusksong";
            else if (key == "mave whisperwind" || key == "elder sendariel" || key == "lady starsong" || key == "baelin ashleaf") profile = "Council of Thorns";
            else if (key == "kathris") profile = "Kathris the Haunted";
            else if (key == "valdrus blackthorne") profile = "The Wild King";
            else if (key == "ravus" || key == "darlissa") profile = "Ravus and Darlissa";
            return profile != null && namedNotes.TryGetValue(profile, out byName) && byName.TryGetValue(spellName, out note);
        }
        private bool TryImportedNote(string boss, string spell, out string note) {
            note = null;
            if (String.IsNullOrWhiteSpace(spell)) return false;
            if (importedNotes.TryGetValue((boss ?? "") + "|" + spell, out note)) return true;
            string liveBoss = Regex.Replace((boss ?? "").ToLowerInvariant(), "[^a-z0-9]", "");
            if (liveBoss.Length < 5) return false;
            foreach (KeyValuePair<string, string> entry in importedNotes) {
                int split = entry.Key.LastIndexOf('|');
                if (split <= 0 || !String.Equals(entry.Key.Substring(split + 1), spell, StringComparison.OrdinalIgnoreCase)) continue;
                string moduleBoss = entry.Key.Substring(0, split);
                if (liveBoss == moduleBoss || (moduleBoss.Length >= 6 && liveBoss.Contains(moduleBoss)) || (liveBoss.Length >= 6 && moduleBoss.Contains(liveBoss))) { note = entry.Value; return true; }
            }
            return false;
        }
        private void Alert(string title, string note) {
            overlay.ShowCallout(title, note);
            SpeakText(note);
        }
        private void UpdateTimer() {
            if (timerEnds == DateTime.MinValue) return;
            double remaining = (timerEnds - DateTime.UtcNow).TotalSeconds;
            if (remaining <= 0) { timerEnds = DateTime.MinValue; overlay.ShowCountdown(""); Alert("MECHANIC NOW", timerLabel); return; }
            overlay.ShowCountdown(timerLabel + " in " + Math.Ceiling(remaining).ToString() + "s");
            if (remaining <= 5 && Math.Abs(remaining - Math.Round(remaining)) < 0.12) {
                SpeakText(Math.Ceiling(remaining).ToString());
            }
        }
        private void ScanScreen() {
            if (screenBusy) return;
            screenBusy = true;
            System.Threading.Thread worker = new System.Threading.Thread(delegate() {
                string shot = Path.Combine(Path.GetTempPath(), "MechanicBeaconScreen.png");
                try {
                    string exe = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Tesseract-OCR", "tesseract.exe");
                    if (!File.Exists(exe)) exe = "tesseract.exe";
                    Rectangle bounds = Screen.PrimaryScreen.Bounds;
                    using (Bitmap bmp = new Bitmap(bounds.Width, bounds.Height))
                    using (Graphics g = Graphics.FromImage(bmp)) { g.CopyFromScreen(bounds.Left, bounds.Top, 0, 0, bounds.Size); bmp.Save(shot, System.Drawing.Imaging.ImageFormat.Png); }
                    ProcessStartInfo psi = new ProcessStartInfo(exe, "\"" + shot + "\" stdout --psm 6 -l eng"); psi.UseShellExecute = false; psi.CreateNoWindow = true; psi.RedirectStandardOutput = true; psi.RedirectStandardError = false;
                    string recognized = "";
                    using (Process p = Process.Start(psi)) { if (p.WaitForExit(1800)) recognized = p.StandardOutput.ReadToEnd(); else try { p.Kill(); } catch { } }
                    string visibleTarget = FindVisibleTargetName(recognized);
                    if (!String.IsNullOrWhiteSpace(visibleTarget) && !String.Equals(visibleTarget, lastOcrTargetName, StringComparison.OrdinalIgnoreCase)) {
                        bool targetChanged = lastOcrTargetName.Length > 0;
                        lastOcrTargetName = visibleTarget;
                        if (targetChanged && !IsDisposed && IsHandleCreated) BeginInvoke((MethodInvoker)delegate {
                            eventStatus.Text = "OCR target changed to " + visibleTarget + ". Press R in WoW to mark it Skull.";
                            status.Text = "Target changed: " + visibleTarget + " — press R to mark Skull.";
                            RecordRecent("OCR target changed: " + visibleTarget + " - press R to mark Skull");
                        });
                    }
                    KeyValuePair<string, string> found = new KeyValuePair<string, string>();
                    if ((DateTime.UtcNow - lastScreenAlert).TotalSeconds > 12)
                        foreach (KeyValuePair<string, string> item in screenNotes) {
                            int separator = item.Key.IndexOf('|');
                            if (separator < 1) continue;
                            string bossName = item.Key.Substring(0, separator), mechanicName = item.Key.Substring(separator + 1);
                            if (recognized.IndexOf(bossName, StringComparison.OrdinalIgnoreCase) >= 0 && recognized.IndexOf(mechanicName, StringComparison.OrdinalIgnoreCase) >= 0) { found = new KeyValuePair<string, string>(mechanicName, item.Value); break; }
                        }
                    if (found.Key != null && !IsDisposed && IsHandleCreated) BeginInvoke((MethodInvoker)delegate { lastScreenAlert = DateTime.UtcNow; Alert(found.Key, found.Value); status.Text = "Screen tip: " + found.Key; });
                    List<string> healthPhaseAlerts = FindBossHealthPhaseAlerts(recognized);
                    if (healthPhaseAlerts.Count > 0 && !IsDisposed && IsHandleCreated) BeginInvoke((MethodInvoker)delegate {
                        foreach (string phase in healthPhaseAlerts) {
                            RecordRecent("BOSS HEALTH PHASE: " + phase);
                            Alert("BOSS PHASE", phase);
                            status.Text = "Boss HP phase: " + phase;
                            eventStatus.Text = "Boss health phase detected from the visible boss frame.";
                        }
                    });
                } catch (Exception ex) { if (screenWatch.Checked && !IsDisposed && IsHandleCreated) BeginInvoke((MethodInvoker)delegate { status.Text = "Screen OCR issue: " + ex.Message; }); }
                finally { try { if (File.Exists(shot)) File.Delete(shot); } catch { } screenBusy = false; }
            });
            worker.IsBackground = true; worker.Start();
        }
        private string FindVisibleTargetName(string recognizedText) {
            if (String.IsNullOrWhiteSpace(recognizedText)) return "";
            string[] lines = recognizedText.Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
            Regex percent = new Regex("(?<!\\d)\\d{1,3}\\s*%");
            for (int i = 0; i < lines.Length; i++) {
                if (!percent.IsMatch(lines[i])) continue;
                string[] candidates = new string[] { percent.Replace(lines[i], " "), i > 0 ? lines[i - 1] : "", i + 1 < lines.Length ? lines[i + 1] : "" };
                foreach (string raw in candidates) {
                    string candidate = Regex.Replace(raw, "[^\\p{L}\\p{M}\\p{N}'’ -]", " ").Trim();
                    candidate = Regex.Replace(candidate, "\\s+", " ");
                    if (candidate.Length < 3 || candidate.Length > 38) continue;
                    string lower = candidate.ToLowerInvariant();
                    if (lower.Contains("health") || lower.Contains("target") || lower.Contains("level") || lower.Contains("world of warcraft") || lower.Contains("raid assist")) continue;
                    int words = candidate.Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries).Length;
                    if (words > 5 || words == 0) continue;
                    return candidate;
                }
            }
            return "";
        }
        private List<string> FindBossHealthPhaseAlerts(string recognizedText) {
            List<string> alerts = new List<string>();
            if (String.IsNullOrWhiteSpace(recognizedText)) return alerts;
            string[][] rules = new string[][] {
                new string[] { "Onyxia", "Onyxia", "65", "Onyxia phase 2 begins. Move out of the center and watch for Deep Breath.", "onyxia-65" },
                new string[] { "Onyxia", "Onyxia", "40", "Onyxia phase 3 begins. Spread for the fear and stay clear of floor cracks.", "onyxia-40" },
                new string[] { "Elder Tangleclaw", "Elder Tangleclaw", "30", "Elder Tangleclaw is nearing Totemic Resurgence. Prepare for the totems to return together; switch to them quickly.", "tangleclaw-30" },
                new string[] { "The Wild King", "The Wild King", "60", "The Wild King enters phase 2. Wild Spirits begin spawning; handle and kite them away from the group.", "wildking-60" },
                new string[] { "The Wild King", "The Wild King", "45", "The Wild King enters Wild Form. Expect overlapping effects from his forms through the rest of the fight.", "wildking-45" },
                new string[] { "Time-Lost Battalion|Vaelorian|Basaltus|Astraea", "Time-Lost Battalion", "45", "The next Time-Lost Battalion commander is joining. Free tank, pick them up now; keep attacking the current commander until they withdraw.", "timelost-45" }
            };
            string[] lines = recognizedText.Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
            lock (healthPhaseLock) {
                foreach (string[] rule in rules) {
                    if (seenHealthPhaseTriggers.Contains(rule[4])) continue;
                    int threshold = Int32.Parse(rule[2], System.Globalization.CultureInfo.InvariantCulture);
                    bool reached = false;
                    string[] aliases = rule[0].Split('|');
                    for (int lineIndex = 0; lineIndex < lines.Length && !reached; lineIndex++) {
                        bool bossVisibleOnLine = false;
                        foreach (string alias in aliases) if (lines[lineIndex].IndexOf(alias, StringComparison.OrdinalIgnoreCase) >= 0) { bossVisibleOnLine = true; break; }
                        if (!bossVisibleOnLine) continue;
                        int first = Math.Max(0, lineIndex - 1), last = Math.Min(lines.Length - 1, lineIndex + 1);
                        for (int nearby = first; nearby <= last && !reached; nearby++) {
                            foreach (Match percentage in Regex.Matches(lines[nearby], "(?<!\\d)(?<percent>\\d{1,3})\\s*%")) {
                                int currentPercent;
                                if (Int32.TryParse(percentage.Groups["percent"].Value, out currentPercent) && currentPercent <= threshold && currentPercent >= 0 && currentPercent <= 100) { reached = true; break; }
                            }
                        }
                    }
                    if (reached) { seenHealthPhaseTriggers.Add(rule[4]); alerts.Add(rule[3]); }
                }
            }
            return alerts;
        }
        private void ShowMechanics() {
            Form f = new Form(); f.Text = "Loaded Mechanic Callouts"; f.StartPosition = FormStartPosition.CenterParent; f.Size = new Size(760, 620); f.BackColor = Color.FromArgb(17, 20, 32); f.ForeColor = Color.White;
            Label intro = new Label(); intro.Text = "Installed callouts plus patterns learned locally from repeated boss casts. Search names, spells, or actions."; intro.Left = 18; intro.Top = 16; intro.Width = 700; intro.Height = 28; intro.ForeColor = Color.FromArgb(255, 197, 74); intro.Font = new Font("Segoe UI", 10, FontStyle.Bold); f.Controls.Add(intro);
            TextBox search = new TextBox(); search.Left = 18; search.Top = 52; search.Width = 700; search.BackColor = Color.FromArgb(34, 42, 61); search.ForeColor = Color.White; search.Font = new Font("Segoe UI", 10); f.Controls.Add(search);
            ListBox list = new ListBox(); list.Left = 18; list.Top = 88; list.Width = 700; list.Height = 430; list.BackColor = Color.FromArgb(27, 33, 48); list.ForeColor = Color.White; list.Font = new Font("Segoe UI", 10); f.Controls.Add(list);
            Label detail = new Label(); detail.Left = 20; detail.Top = 530; detail.Width = 700; detail.Height = 44; detail.ForeColor = Color.FromArgb(90, 235, 177); detail.Font = new Font("Segoe UI", 10, FontStyle.Bold); f.Controls.Add(detail);
            List<string> entries = new List<string>();
            foreach (KeyValuePair<string, Dictionary<string, string>> bossEntry in notes)
                foreach (KeyValuePair<string, string> spellEntry in bossEntry.Value)
                    entries.Add(bossEntry.Key + " | Spell " + spellEntry.Key + " | " + spellEntry.Value);
            foreach (KeyValuePair<string, Dictionary<string, string>> bossEntry in namedNotes)
                foreach (KeyValuePair<string, string> spellEntry in bossEntry.Value)
                    entries.Add(bossEntry.Key + " | " + spellEntry.Key + " | " + spellEntry.Value);
            foreach (KeyValuePair<string, string> item in importedNotes) entries.Add(item.Key.Replace("|", " | Spell ") + " | " + item.Value);
            foreach (LearnedPattern learned in learnedPatterns.Values) {
                string summary = "LEARNED x" + learned.Count.ToString() + " | " + learned.Boss + " | " + (String.IsNullOrWhiteSpace(learned.SpellName) ? "Spell " + learned.SpellId : learned.SpellName);
                if (learned.IntervalSamples > 0) summary += " | repeat about " + learned.MeanInterval.ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) + "s (" + learned.IntervalSamples + " intervals)";
                entries.Add(summary);
            }
            foreach (LearnedTransition transition in learnedTransitions.Values) if (transition.Count >= 2)
                entries.Add("LEARNED ORDER x" + transition.Count.ToString() + " | " + transition.Boss + " | " + transition.FromSpellId + " → " + (String.IsNullOrWhiteSpace(transition.ToSpellName) ? transition.ToSpellId : transition.ToSpellName) + " | about " + transition.MeanGap.ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) + "s later");
            entries.Sort(StringComparer.OrdinalIgnoreCase);
            Action refill = delegate { string q = search.Text.Trim(); list.BeginUpdate(); list.Items.Clear(); foreach (string entry in entries) if (q.Length == 0 || entry.IndexOf(q, StringComparison.OrdinalIgnoreCase) >= 0) list.Items.Add(entry); list.EndUpdate(); };
            search.TextChanged += delegate { refill(); };
            list.SelectedIndexChanged += delegate { detail.Text = list.SelectedItem == null ? "" : list.SelectedItem.ToString(); };
            refill(); f.ShowDialog(this);
        }
        private void RecordRecent(string line) {
            recentEvents.Enqueue(DateTime.Now.ToString("HH:mm:ss") + "  " + line);
            while (recentEvents.Count > 200) recentEvents.Dequeue();
        }
        private string BuildFightSummaryText() {
            TimeSpan elapsed = encounterActive ? DateTime.UtcNow - fightStarted : lastFightDuration;
            string duration = ((int)elapsed.TotalHours).ToString("00") + elapsed.ToString(@"\:mm\:ss");
            string character = detectedPlayer.Length > 0 ? detectedPlayer : "not set";
            return "Mechanic Beacon Overlay - Encounter Summary" + Environment.NewLine +
                "Date: " + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss zzz") + Environment.NewLine +
                "Encounter: " + currentEncounter + Environment.NewLine +
                "Duration: " + duration + (encounterActive ? " (in progress)" : "") + Environment.NewLine +
                "Character filter: " + character + Environment.NewLine + Environment.NewLine +
                "Damage events: " + fightDamageEvents.ToString("N0") + Environment.NewLine +
                "Healing events: " + fightHealingEvents.ToString("N0") + Environment.NewLine +
                "Interrupts: " + fightInterrupts.ToString("N0") + Environment.NewLine +
                "Deaths: " + fightDeaths.ToString("N0") + Environment.NewLine +
                "Personal debuffs: " + fightPersonalDebuffs.ToString("N0") + Environment.NewLine +
                "Combat events this session: " + combatEventsRead.ToString("N0") + Environment.NewLine;
        }
        private void ShowFightSummary() {
            TimeSpan elapsed = encounterActive ? DateTime.UtcNow - fightStarted : lastFightDuration;
            Form f = new Form(); f.Text = "Encounter summary"; f.StartPosition = FormStartPosition.CenterParent; f.FormBorderStyle = FormBorderStyle.FixedDialog; f.MaximizeBox = false; f.MinimizeBox = false; f.ClientSize = new Size(470, 370); f.BackColor = Color.FromArgb(15, 21, 31); f.ForeColor = Color.FromArgb(231, 237, 245);
            Label title = new Label(); title.Text = "Encounter summary"; title.Left = 22; title.Top = 18; title.Width = 420; title.Height = 34; title.Font = new Font("Segoe UI Semibold", 18, FontStyle.Bold); title.ForeColor = Color.FromArgb(246, 190, 94); f.Controls.Add(title);
            Label enc = new Label(); enc.Text = currentEncounter + "    :    " + elapsed.ToString(@"mm\:ss"); enc.Left = 24; enc.Top = 57; enc.Width = 420; enc.Height = 25; enc.Font = new Font("Segoe UI", 10, FontStyle.Regular); enc.ForeColor = Color.FromArgb(163, 179, 198); f.Controls.Add(enc);
            string[] labels = { "Damage events", "Healing events", "Interrupts", "Deaths", "Personal debuffs", "Combat events this session" };
            long[] values = { fightDamageEvents, fightHealingEvents, fightInterrupts, fightDeaths, fightPersonalDebuffs, combatEventsRead };
            for (int i = 0; i < labels.Length; i++) { int col = i % 3, row = i / 3; Panel card = new Panel(); card.Left = 22 + col * 142; card.Top = 96 + row * 75; card.Width = 132; card.Height = 62; card.BackColor = Color.FromArgb(27, 37, 51); f.Controls.Add(card); Label value = new Label(); value.Text = values[i].ToString("N0"); value.Left = 10; value.Top = 7; value.Width = 112; value.Height = 27; value.Font = new Font("Segoe UI Semibold", 15, FontStyle.Bold); value.ForeColor = Color.FromArgb(122, 218, 196); card.Controls.Add(value); Label label = new Label(); label.Text = labels[i]; label.Left = 10; label.Top = 36; label.Width = 115; label.Height = 18; label.Font = new Font("Segoe UI", 8, FontStyle.Regular); label.ForeColor = Color.FromArgb(163, 179, 198); card.Controls.Add(label); }
            Label who = new Label(); who.Text = "Character filter: " + (detectedPlayer.Length > 0 ? detectedPlayer : "not set"); who.Left = 24; who.Top = 253; who.Width = 420; who.Height = 24; who.Font = new Font("Segoe UI", 9, FontStyle.Regular); who.ForeColor = Color.FromArgb(163, 179, 198); f.Controls.Add(who);
            Button copy = new Button(); copy.Text = "Copy summary"; copy.Left = 24; copy.Top = 320; copy.Width = 145; copy.Height = 30; copy.FlatStyle = FlatStyle.Flat; copy.FlatAppearance.BorderColor = Color.FromArgb(65, 82, 103); copy.BackColor = Color.FromArgb(34, 45, 62); copy.ForeColor = Color.White;
            copy.Click += delegate { try { Clipboard.SetText(BuildFightSummaryText()); status.Text = "Fight summary copied to clipboard."; } catch (Exception ex) { MessageBox.Show(f, "Could not copy the summary:\r\n" + ex.Message, "Summary export", MessageBoxButtons.OK, MessageBoxIcon.Error); } }; f.Controls.Add(copy);
            Button export = new Button(); export.Text = "Save summary .txt"; export.Left = 181; export.Top = 320; export.Width = 145; export.Height = 30; export.FlatStyle = FlatStyle.Flat; export.FlatAppearance.BorderColor = Color.FromArgb(65, 82, 103); export.BackColor = Color.FromArgb(34, 45, 62); export.ForeColor = Color.White;
            export.Click += delegate { using (SaveFileDialog dialog = new SaveFileDialog()) { string safeEncounter = Regex.Replace(currentEncounter ?? "Encounter", @"[^A-Za-z0-9._-]+", "-").Trim('-'); if (safeEncounter.Length == 0) safeEncounter = "Encounter"; dialog.Title = "Save encounter summary"; dialog.Filter = "Text files (*.txt)|*.txt|All files (*.*)|*.*"; dialog.FileName = "MechanicBeacon-" + safeEncounter + "-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".txt"; if (dialog.ShowDialog(f) == DialogResult.OK) { try { File.WriteAllText(dialog.FileName, BuildFightSummaryText(), new UTF8Encoding(true)); status.Text = "Fight summary saved: " + dialog.FileName; } catch (Exception ex) { MessageBox.Show(f, "Could not save the summary:\r\n" + ex.Message, "Summary export", MessageBoxButtons.OK, MessageBoxIcon.Error); } } } }; f.Controls.Add(export);
            Button close = new Button(); close.Text = "Close"; close.Left = 338; close.Top = 320; close.Width = 94; close.Height = 30; close.FlatStyle = FlatStyle.Flat; close.FlatAppearance.BorderColor = Color.FromArgb(65, 82, 103); close.BackColor = Color.FromArgb(34, 45, 62); close.ForeColor = Color.White; close.Click += delegate { f.Close(); }; f.Controls.Add(close); f.AcceptButton = close; f.ShowDialog(this);
        }
        private void ShowEventFeed() {
            Form f = new Form(); f.Text = "Recent Combat Events"; f.StartPosition = FormStartPosition.CenterParent; f.Size = new Size(700, 520); f.BackColor = Color.FromArgb(17, 20, 32);
            ListBox list = new ListBox(); list.Dock = DockStyle.Fill; list.BackColor = Color.FromArgb(27, 33, 48); list.ForeColor = Color.White; list.Font = new Font("Consolas", 10); f.Controls.Add(list);
            Action refresh = delegate { string[] items = recentEvents.ToArray(); Array.Reverse(items); bool changed = list.Items.Count != items.Length || (items.Length > 0 && list.Items.Count > 0 && !String.Equals(Convert.ToString(list.Items[0]), items[0], StringComparison.Ordinal)); if (changed) { list.BeginUpdate(); list.Items.Clear(); foreach (string item in items) list.Items.Add(item); list.EndUpdate(); } };
            Timer refreshTimer = new Timer(); refreshTimer.Interval = 500; refreshTimer.Tick += delegate { refresh(); }; f.Shown += delegate { refresh(); refreshTimer.Start(); }; f.FormClosed += delegate { refreshTimer.Stop(); refreshTimer.Dispose(); };
            if (recentEvents.Count == 0) list.Items.Add("Waiting for combat events. In WoW, type /combatlog and attack a target.");
            f.ShowDialog(this);
        }
        private void ImportRaidHelpers() {
            if (importingRaidHelpers) return;
            string addons = Path.GetDirectoryName(Path.GetDirectoryName(addonBox.Text.Trim()));
            if (String.IsNullOrWhiteSpace(addons) || !Directory.Exists(addons)) { status.Text = "Could not find the installed WoW AddOns folder."; return; }
            importingRaidHelpers = true;
            status.Text = "Scanning installed DBM and LittleWigs dungeon libraries in the background...";
            System.Threading.ThreadPool.QueueUserWorkItem(delegate {
                Dictionary<string, string> found = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                int imported = 0;
                try {
                    List<string> roots = new List<string>();
                    foreach (string dir in Directory.GetDirectories(addons)) {
                        string name = Path.GetFileName(dir);
                        if (name.StartsWith("DBM-Party-", StringComparison.OrdinalIgnoreCase) || name.StartsWith("DBM-Raids-", StringComparison.OrdinalIgnoreCase) || name.StartsWith("LittleWigs", StringComparison.OrdinalIgnoreCase) || name.StartsWith("BigWigs_", StringComparison.OrdinalIgnoreCase)) roots.Add(dir);
                    }
                    foreach (string root in roots) {
                        string folder = Path.GetFileName(root);
                        foreach (string file in Directory.GetFiles(root, "*.lua", SearchOption.AllDirectories)) {
                            if (file.IndexOf("localization.", StringComparison.OrdinalIgnoreCase) >= 0 || file.IndexOf("\\Locales\\", StringComparison.OrdinalIgnoreCase) >= 0 || file.IndexOf("\\Options", StringComparison.OrdinalIgnoreCase) >= 0) continue;
                            string source; try { source = File.ReadAllText(file, Encoding.UTF8); } catch { continue; }
                            string boss = FindModuleBoss(file, source); if (boss == null) continue;
                            HashSet<string> ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                            foreach (Match m in Regex.Matches(source, @"""SPELL_[A-Z_]+\s+(?<id>\d{3,})""")) ids.Add(m.Groups["id"].Value);
                            foreach (Match m in Regex.Matches(source, @":Log\s*\(\s*""SPELL_[^""]+""\s*,\s*""[^""]+""\s*,\s*(?<id>\d{3,})")) ids.Add(m.Groups["id"].Value);
                            foreach (Match m in Regex.Matches(source, @"New(?:SpecialWarning|Spell|Target|Cast)[A-Za-z]*\s*\(\s*(?<id>\d{3,})")) ids.Add(m.Groups["id"].Value);
                            foreach (Match m in Regex.Matches(source, @"(?:Message|TargetMessage)\s*\(\s*(?<id>\d{3,})")) ids.Add(m.Groups["id"].Value);
                            foreach (Match m in Regex.Matches(source, @"args\s*:\s*IsSpell\s*\((?<args>[^)]*)\)")) foreach (Match id in Regex.Matches(m.Groups["args"].Value, @"\b\d{3,}\b")) ids.Add(id.Value);
                            foreach (Match m in Regex.Matches(source, @"(?:args\.)?spellId\s*==\s*(?<id>\d{3,})")) ids.Add(m.Groups["id"].Value);
                            foreach (Match m in Regex.Matches(source, @"\bspellId\s*=\s*(?<id>\d{3,})")) ids.Add(m.Groups["id"].Value);
                            foreach (string id in ids) {
                                string moduleBoss = Regex.Replace(boss.ToLowerInvariant(), "[^a-z0-9]", "");
                                if (moduleBoss.Length < 5) continue;
                                string key = moduleBoss + "|" + id;
                                if (!found.ContainsKey(key)) { found[key] = "Dungeon mechanic found in installed " + folder + " module " + boss + ". Follow the spell warning; interrupt the cast or move from the effect as your role requires."; imported++; }
                            }
                        }
                    }
                } catch { }
                if (IsDisposed || !IsHandleCreated) return;
                try { BeginInvoke((MethodInvoker)delegate {
                    importedNotes.Clear(); foreach (KeyValuePair<string, string> entry in found) importedNotes[entry.Key] = entry.Value;
                    importingRaidHelpers = false;
                    status.Text = imported > 0 ? "Imported " + imported + " spell alerts from installed DBM / LittleWigs dungeon modules and local libraries." : "No readable DBM / LittleWigs dungeon alerts found.";
                }); } catch { }
            });
        }
        private string FindModuleBoss(string file, string source) {
            string haystack = (file + " " + source).ToLowerInvariant();
            foreach (string boss in namedNotes.Keys) {
                string normalized = Regex.Replace(boss.ToLowerInvariant(), "[^a-z0-9]", "");
                string compactText = Regex.Replace(haystack, "[^a-z0-9]", "");
            string moduleName = Regex.Replace(Path.GetFileNameWithoutExtension(file).ToLowerInvariant(), "[^a-z0-9]", "");
            if ((normalized.Length >= 6 && compactText.Contains(normalized)) || (moduleName.Length >= 5 && normalized.StartsWith(moduleName, StringComparison.OrdinalIgnoreCase))) return boss;
            }
            Match dbm = Regex.Match(source, @"DBM:NewMod\s*\(\s*""(?<name>[^""]+)""");
            if (dbm.Success) return dbm.Groups["name"].Value;
            Match bigwigs = Regex.Match(source, @"BigWigs:NewBoss\s*\(\s*""(?<name>[^""]+)""");
            if (bigwigs.Success) return bigwigs.Groups["name"].Value;
            return Path.GetFileNameWithoutExtension(file);
        }
    }
}
'@

$winFormsAssembly = [System.Windows.Forms.Form].Assembly.Location
$drawingAssembly = [System.Drawing.Font].Assembly.Location
$speechAssembly = [System.Reflection.Assembly]::LoadWithPartialName('System.Speech').Location
Add-Type -TypeDefinition $source -Language CSharp -ReferencedAssemblies @($winFormsAssembly, $drawingAssembly, $speechAssembly) -ErrorAction Stop
[System.Windows.Forms.Application]::EnableVisualStyles()
$logoPath = Join-Path $PSScriptRoot 'PretzelWatermark-preview.png'
$window = [MechanicBeaconOverlay.ControlWindow]::new($logFolder, $addonLua, $logoPath)
[System.Windows.Forms.Application]::Run($window)





