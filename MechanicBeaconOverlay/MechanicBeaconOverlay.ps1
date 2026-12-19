param([switch]$SkipUpdate)
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Auto-update
# Checks a small update.json manifest over HTTPS at startup. If a newer version
# is published, it asks, downloads the zip, verifies its SHA-256, checks that the
# new script parses, backs up the current files, installs, and relaunches.
# Any failure (offline, bad hash, bad zip) is ignored and the current version runs.
# ---------------------------------------------------------------------------
$AppVersion        = '1.0.3'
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
    param([string]$ManifestUrl, [string]$CurrentVersion, [bool]$AskFirst)
    if ($ManifestUrl -like '*YOUR-USER*') { return }   # not configured yet
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $manifest = Invoke-RestMethod -Uri $ManifestUrl -UseBasicParsing -TimeoutSec 8
        if (-not (Test-UpdateAvailable $CurrentVersion $manifest.version)) { return }
        if ($manifest.url -notlike 'https://*' -or [string]::IsNullOrWhiteSpace($manifest.sha256)) { return }

        if ($AskFirst) {
            $notes = if ($manifest.notes) { "`r`n`r`n" + $manifest.notes } else { '' }
            $answer = [System.Windows.Forms.MessageBox]::Show(
                "Raid Assist $($manifest.version) is available (you have $CurrentVersion).$notes`r`n`r`nUpdate now?",
                'Raid Assist update', 'YesNo', 'Information')
            if ($answer -ne 'Yes') { return }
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
    }
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$autoUpdateEnabled = -not ($settings -and $settings.autoUpdate -eq $false)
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
        private readonly TextBox folderBox;
        private readonly TextBox addonBox;
        private readonly Label status;
        private readonly Label eventStatus;
        private readonly Label characterStatus;
        private readonly Button startButton;
        private readonly string savedNameFile;
        private string detectedPlayer = "";
        private readonly Timer pollTimer;
        private readonly Timer screenTimer;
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
        private string currentEncounter = "No encounter detected";
        private readonly Dictionary<string, string> screenNotes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, Dictionary<string, string>> namedNotes = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, string> importedNotes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private DateTime lastScreenAlert = DateTime.MinValue;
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

        private void TypeDispelRequest(string spellName, string dispelType) {
            try {
                DateTime now = DateTime.UtcNow;
                if ((now - lastDispelChatMessage).TotalSeconds < 4) return;
                IntPtr wow = FindWindow(null, "World of Warcraft");
                if (wow == IntPtr.Zero) { eventStatus.Text = "Dispel auto-type skipped: World of Warcraft window not found."; return; }
                if (IsIconic(wow)) ShowWindow(wow, SW_RESTORE);
                SetForegroundWindow(wow);
                for (int attempt = 0; attempt < 10 && GetForegroundWindow() != wow; attempt++) {
                    System.Threading.Thread.Sleep(100);
                    SetForegroundWindow(wow);
                }
                if (GetForegroundWindow() != wow) { eventStatus.Text = "Dispel auto-type skipped: could not focus the game window."; return; }
                System.Threading.Thread.Sleep(150);
                string channel = dispelChannelBox.SelectedItem != null ? dispelChannelBox.SelectedItem.ToString() : "Party";
                string slash = channel == "Raid" ? "/raid " : channel == "Say" ? "/say " : channel == "Yell" ? "/yell " : "/party ";
                string fullMessage = slash + "Need " + dispelType + " dispel: " + spellName;
                // Clear an open chat line without sending it, then leave the suggested request
                // in a fresh chat input so the player can review and send it manually.
                SendKeys.SendWait("{ESC}");
                System.Threading.Thread.Sleep(60);
                SendKeys.SendWait("{ENTER}");
                System.Threading.Thread.Sleep(100);
                SendKeys.SendWait(EscapeForSendKeys(fullMessage));
                lastDispelChatMessage = now;
                eventStatus.Text = "Dispel request typed in " + channel.ToLowerInvariant() + " chat. Review and press Enter to send: " + spellName;
            } catch (Exception ex) { eventStatus.Text = "Dispel auto-type failed: " + ex.Message; }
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

        private void RefreshVoiceList() {
            string previous = voiceBox.SelectedItem != null ? voiceBox.SelectedItem.ToString() : null;
            voiceBox.Items.Clear();
            voiceBox.Items.Add("System default");
            foreach (string name in EnumerateAllVoiceNames()) voiceBox.Items.Add(name);
            int restore = previous != null ? voiceBox.Items.IndexOf(previous) : -1;
            voiceBox.SelectedIndex = restore >= 0 ? restore : 0;
        }

        private void ApplyVoiceSettings() {
            try {
                if (voiceBox.SelectedIndex > 0) voice.SelectVoice(voiceBox.SelectedItem.ToString());
            } catch { eventStatus.Text = "Could not select voice: " + voiceBox.SelectedItem + " (using previous voice)."; }
            try { voice.Rate = (int)rateUpDown.Value; } catch { }
            try { voice.Volume = (int)volumeUpDown.Value; } catch { }
        }

        private void LoadVoiceSettings() {
            RefreshVoiceList();
            try {
                if (File.Exists(voiceSettingsFile)) {
                    string[] lines = File.ReadAllLines(voiceSettingsFile, Encoding.UTF8);
                    if (lines.Length > 0 && !string.IsNullOrWhiteSpace(lines[0])) {
                        int idx = voiceBox.Items.IndexOf(lines[0]);
                        if (idx >= 0) voiceBox.SelectedIndex = idx;
                    }
                    int rateVal, volVal;
                    if (lines.Length > 1 && int.TryParse(lines[1], out rateVal)) rateUpDown.Value = Math.Max(rateUpDown.Minimum, Math.Min(rateUpDown.Maximum, rateVal));
                    if (lines.Length > 2 && int.TryParse(lines[2], out volVal)) volumeUpDown.Value = Math.Max(volumeUpDown.Minimum, Math.Min(volumeUpDown.Maximum, volVal));
                }
            } catch { }
            ApplyVoiceSettings();
        }

        private void SaveVoiceSettings() {
            try {
                Directory.CreateDirectory(Path.GetDirectoryName(voiceSettingsFile));
                string chosen = voiceBox.SelectedIndex > 0 ? voiceBox.SelectedItem.ToString() : "";
                File.WriteAllLines(voiceSettingsFile, new string[] { chosen, rateUpDown.Value.ToString(), volumeUpDown.Value.ToString() }, Encoding.UTF8);
            } catch { }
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
            MaximizeBox = false;
            MinimizeBox = true;
            StartPosition = FormStartPosition.CenterScreen;
            Width = Math.Min(740, Screen.PrimaryScreen.WorkingArea.Width - 12);
            Height = Math.Min(710, Screen.PrimaryScreen.WorkingArea.Height - 12);
            AutoScroll = true;
            AutoScrollMinSize = new Size(710, 782);
            TopMost = true;
            BackColor = Color.FromArgb(15, 21, 31); ForeColor = Color.FromArgb(231, 237, 245);
            overlay = new AlertOverlay();
            savedNameFile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "BeerAndPretzelsMechanicOverlay\\character.txt");
            voiceSettingsFile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "BeerAndPretzelsMechanicOverlay\\voice.txt");
            Label stripe = new Label(); stripe.Left = 0; stripe.Top = 0; stripe.Width = 710; stripe.Height = 4; stripe.BackColor = Color.FromArgb(81, 194, 177); Controls.Add(stripe);
            PictureBox logo = new PictureBox(); logo.Left = 20; logo.Top = 15; logo.Width = 54; logo.Height = 54; logo.SizeMode = PictureBoxSizeMode.Zoom; logo.BackColor = Color.Transparent; try { if (File.Exists(logoFile)) logo.Image = Image.FromFile(logoFile); } catch { } Controls.Add(logo);
            Label header = new Label(); header.Text = "Raid Assist"; header.Left = 88; header.Top = 19; header.Width = 350; header.Height = 42; header.Font = new Font("Segoe UI Semibold", 23, FontStyle.Bold); header.ForeColor = Color.FromArgb(246, 190, 94); Controls.Add(header);
            Label badge = new Label(); badge.Text = "RAID TOOLS"; badge.Left = 500; badge.Top = 25; badge.Width = 112; badge.Height = 25; badge.TextAlign = ContentAlignment.MiddleCenter; badge.BackColor = Color.FromArgb(29, 53, 58); badge.ForeColor = Color.FromArgb(122, 218, 196); badge.Font = new Font("Segoe UI", 8, FontStyle.Bold); Controls.Add(badge);
            Label sub = new Label(); sub.Text = "Voice callouts   /   mechanic alerts   /   fight tracking"; sub.Left = 22; sub.Top = 74; sub.Width = 680; sub.Height = 22; sub.ForeColor = Color.FromArgb(158, 176, 199); sub.Font = new Font("Segoe UI", 10, FontStyle.Regular); Controls.Add(sub);
            folderBox = AddTextRow("COMBAT LOG FOLDER", logsFolder, 20, 101, 560);
            Button chooseLogs = AddButton("Browse", 595, 117, 110, 36);
            chooseLogs.Click += delegate { BrowseFolder(folderBox); };
            addonBox = AddTextRow("MECHANIC DATA", addonFile, 20, 161, 560);
            Button chooseAddon = AddButton("Browse", 595, 177, 110, 36);
            chooseAddon.Click += delegate { BrowseFile(addonBox); };
            status = new Label();
            status.Left = 22; status.Top = 220; status.Width = 680; status.Height = 32; status.ForeColor = Color.FromArgb(246, 190, 94); status.Font = new Font("Segoe UI Semibold", 10, FontStyle.Bold);
            status.Text = "Starting watcher... /combatlog must be enabled in WoW.";
            Controls.Add(status);
            eventStatus = new Label(); eventStatus.Left = 22; eventStatus.Top = 254; eventStatus.Width = 680; eventStatus.Height = 24; eventStatus.ForeColor = Color.FromArgb(126, 198, 193); eventStatus.Font = new Font("Segoe UI", 9, FontStyle.Regular); eventStatus.Text = "Combat events: waiting for a WoW log"; Controls.Add(eventStatus);
            characterStatus = new Label(); characterStatus.Left = 22; characterStatus.Top = 286; characterStatus.Width = 680; characterStatus.Height = 34; characterStatus.ForeColor = Color.FromArgb(126, 222, 203); characterStatus.Font = new Font("Segoe UI Semibold", 11, FontStyle.Bold); characterStatus.Text = "Character: waiting for your first attack on a hostile mob"; Controls.Add(characterStatus);
            Label detectionHint = new Label(); detectionHint.Text = "Automatic identity: detected from your own player attack in the live combat log. No name entry needed."; detectionHint.Left = 22; detectionHint.Top = 326; detectionHint.Width = 680; detectionHint.Height = 24; detectionHint.ForeColor = Color.FromArgb(163, 179, 198); detectionHint.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(detectionHint);
            startButton = AddButton("Stop watching", 20, 366, 155, 42);
            startButton.Click += delegate { ToggleWatching(); };
            Button help = AddButton("Logging help", 190, 366, 155, 42);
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
            Button hide = AddButton("Hide alert", 360, 366, 150, 42);
            hide.Click += delegate { overlay.Hide(); };
            Button test = AddButton("Test voice + alert", 525, 366, 180, 42);
            test.Click += delegate { Alert("Overlay test", "Spread out and watch for the next mechanic."); status.Text = "Voice and overlay test shown."; };
            Label ocrInfo = new Label(); ocrInfo.Text = "Want screen-based raid tips? Install the optional Tesseract OCR engine."; ocrInfo.Left = 22; ocrInfo.Top = 426; ocrInfo.Width = 500; ocrInfo.Height = 28; ocrInfo.ForeColor = Color.FromArgb(155, 174, 205); ocrInfo.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(ocrInfo);
            Button ocrInstall = AddButton("Get OCR engine", 535, 419, 170, 38);
            ocrInstall.Click += delegate { MessageBox.Show("Tesseract OCR enables screen text recognition for optional raid tips. Download and install the Windows 64-bit build from the UB Mannheim installer page, then restart this companion.\r\n\r\nThis PC currently has Tesseract OCR 5.5.3 installed.", "Optional screen OCR", MessageBoxButtons.OK, MessageBoxIcon.Information); Process.Start(new ProcessStartInfo("https://github.com/UB-Mannheim/tesseract/wiki") { UseShellExecute = true }); };
            Button viewMechanics = AddButton("View mechanics", 22, 466, 210, 38);
            viewMechanics.Click += delegate { ShowMechanics(); };
            Label listHint = new Label(); listHint.Text = "Browse the boss callouts loaded from the installed add-on data."; listHint.Left = 245; listHint.Top = 474; listHint.Width = 460; listHint.Height = 24; listHint.ForeColor = Color.FromArgb(155, 174, 205); listHint.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(listHint);
            Button importRaidMods = AddButton("Import DBM / BigWigs", 22, 514, 250, 34);
            importRaidMods.Click += delegate { ImportRaidHelpers(); };
            Label importHint = new Label(); importHint.Text = "Reads installed local encounter modules; no web scraping."; importHint.Left = 286; importHint.Top = 519; importHint.Width = 415; importHint.Height = 22; importHint.ForeColor = Color.FromArgb(155, 174, 205); importHint.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(importHint);
            screenWatch = new CheckBox(); screenWatch.Text = "Screen watch (OCR)   /   read visible mechanic spell names"; screenWatch.Left = 22; screenWatch.Top = 560; screenWatch.Width = 680; screenWatch.Height = 26; screenWatch.ForeColor = Color.FromArgb(179, 202, 218); screenWatch.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(screenWatch);
            screenTimer = new Timer(); screenTimer.Interval = 2200; screenTimer.Tick += delegate { if (screenWatch.Checked) ScanScreen(); }; screenTimer.Start();
            personalDebuffWatch = new CheckBox(); personalDebuffWatch.Text = "Speak each debuff applied to my character"; personalDebuffWatch.Left = 22; personalDebuffWatch.Top = 592; personalDebuffWatch.Width = 680; personalDebuffWatch.Height = 26; personalDebuffWatch.Checked = true; personalDebuffWatch.ForeColor = Color.FromArgb(221, 177, 151); personalDebuffWatch.Font = new Font("Segoe UI", 9, FontStyle.Regular); Controls.Add(personalDebuffWatch);
            autoTypeDispelWatch = new CheckBox(); autoTypeDispelWatch.Text = "Auto-type dispel/cure request in chat for known debuffs"; autoTypeDispelWatch.Left = 22; autoTypeDispelWatch.Top = 622; autoTypeDispelWatch.Width = 430; autoTypeDispelWatch.Height = 26; autoTypeDispelWatch.ForeColor = Color.FromArgb(231, 237, 245); Controls.Add(autoTypeDispelWatch);
            Label dispelChannelLabel = new Label(); dispelChannelLabel.Text = "Chat:"; dispelChannelLabel.Left = 462; dispelChannelLabel.Top = 625; dispelChannelLabel.Width = 36; dispelChannelLabel.Height = 20; dispelChannelLabel.ForeColor = Color.FromArgb(163, 179, 198); Controls.Add(dispelChannelLabel);
            dispelChannelBox = new ComboBox(); dispelChannelBox.Left = 500; dispelChannelBox.Top = 621; dispelChannelBox.Width = 110; dispelChannelBox.DropDownStyle = ComboBoxStyle.DropDownList; dispelChannelBox.Items.AddRange(new object[] { "Party", "Raid", "Say", "Yell" }); dispelChannelBox.SelectedIndex = 0; Controls.Add(dispelChannelBox);
            Label dispelHint = new Label(); dispelHint.Text = "Requires the WoW window to exist; it is briefly focused and your normal keybind opens chat."; dispelHint.Left = 22; dispelHint.Top = 646; dispelHint.Width = 680; dispelHint.Height = 18; dispelHint.ForeColor = Color.FromArgb(140, 158, 180); dispelHint.Font = new Font("Segoe UI", 7.5f); Controls.Add(dispelHint);
            Label voiceLabel = new Label(); voiceLabel.Text = "Voice:"; voiceLabel.Left = 22; voiceLabel.Top = 672; voiceLabel.Width = 46; voiceLabel.Height = 20; voiceLabel.ForeColor = Color.FromArgb(163, 179, 198); Controls.Add(voiceLabel);
            voiceBox = new ComboBox(); voiceBox.Left = 70; voiceBox.Top = 668; voiceBox.Width = 300; voiceBox.DropDownStyle = ComboBoxStyle.DropDownList; voiceBox.SelectedIndexChanged += delegate { ApplyVoiceSettings(); SaveVoiceSettings(); }; Controls.Add(voiceBox);
            Button refreshVoices = AddButton("Refresh voices", 380, 666, 125, 30); refreshVoices.Click += delegate { RefreshVoiceList(); };
            Button importVoice = AddButton("Import voice (.reg)...", 515, 666, 185, 30); importVoice.Click += delegate { ImportVoiceRegistration(); };
            Label rateLabel = new Label(); rateLabel.Text = "Rate:"; rateLabel.Left = 22; rateLabel.Top = 706; rateLabel.Width = 40; rateLabel.Height = 20; rateLabel.ForeColor = Color.FromArgb(163, 179, 198); Controls.Add(rateLabel);
            rateUpDown = new NumericUpDown(); rateUpDown.Left = 65; rateUpDown.Top = 702; rateUpDown.Width = 55; rateUpDown.Minimum = -10; rateUpDown.Maximum = 10; rateUpDown.Value = 0; rateUpDown.ValueChanged += delegate { ApplyVoiceSettings(); SaveVoiceSettings(); }; Controls.Add(rateUpDown);
            Label volumeLabel = new Label(); volumeLabel.Text = "Volume:"; volumeLabel.Left = 135; volumeLabel.Top = 706; volumeLabel.Width = 55; volumeLabel.Height = 20; volumeLabel.ForeColor = Color.FromArgb(163, 179, 198); Controls.Add(volumeLabel);
            volumeUpDown = new NumericUpDown(); volumeUpDown.Left = 195; volumeUpDown.Top = 702; volumeUpDown.Width = 60; volumeUpDown.Minimum = 0; volumeUpDown.Maximum = 100; volumeUpDown.Value = 100; volumeUpDown.ValueChanged += delegate { ApplyVoiceSettings(); SaveVoiceSettings(); }; Controls.Add(volumeUpDown);
            Label voiceHint = new Label(); voiceHint.Text = "Choices come from installed SAPI5 voices. Import brings in a voice package's .reg file."; voiceHint.Left = 265; voiceHint.Top = 706; voiceHint.Width = 435; voiceHint.Height = 18; voiceHint.ForeColor = Color.FromArgb(140, 158, 180); voiceHint.Font = new Font("Segoe UI", 7.5f); Controls.Add(voiceHint);
            Button fightSummary = AddButton("Fight summary", 22, 736, 210, 38); fightSummary.Click += delegate { ShowFightSummary(); };
            Button eventFeed = AddButton("Recent events", 245, 736, 210, 38); eventFeed.Click += delegate { ShowEventFeed(); };
            timerTick.Interval = 200; timerTick.Tick += delegate { UpdateTimer(); }; timerTick.Start();
            pollTimer = new Timer();
            pollTimer.Interval = 350;
            pollTimer.Tick += delegate { Poll(); };
            notes = new Dictionary<string, Dictionary<string, string>>(StringComparer.OrdinalIgnoreCase);
            LoadDispelTypes(Path.GetDirectoryName(logoFile));
            LoadVoiceSettings();
            bosses = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            Shown += delegate { AutoScrollPosition = Point.Empty; ToggleWatching(); };
            FormClosed += delegate { pollTimer.Stop(); screenTimer.Stop(); overlay.Close(); if (logo.Image != null) logo.Image.Dispose(); };
        }

        private TextBox AddTextRow(string label, string value, int x, int y, int width) {
            Label l = new Label(); l.Text = label; l.Left = x; l.Top = y; l.Width = 360; l.Height = 18; l.ForeColor = Color.FromArgb(163, 179, 198); l.Font = new Font("Segoe UI", 8, FontStyle.Bold); Controls.Add(l);
            TextBox box = new TextBox(); box.Text = value; box.Left = x; box.Top = y + 20; box.Width = width; box.Height = 26; box.BackColor = Color.FromArgb(29, 38, 53); box.ForeColor = Color.FromArgb(231, 237, 245); box.BorderStyle = BorderStyle.FixedSingle; box.Font = new Font("Segoe UI", 10, FontStyle.Regular); Controls.Add(box);
            return box;
        }
        private Button AddButton(string text, int x, int y, int width, int height) {
            Button b = new Button(); b.Text = text; b.Left = x; b.Top = y; b.Width = width; b.Height = height; b.FlatStyle = FlatStyle.Flat; b.FlatAppearance.BorderColor = Color.FromArgb(65, 82, 103); b.FlatAppearance.MouseOverBackColor = Color.FromArgb(47, 67, 83); b.BackColor = Color.FromArgb(34, 45, 62); b.ForeColor = Color.FromArgb(238, 243, 249); b.Font = new Font("Segoe UI Semibold", 9, FontStyle.Bold);
            if (text == "Test voice + alert" || text == "Fight summary") { b.BackColor = Color.FromArgb(40, 74, 74); b.FlatAppearance.BorderColor = Color.FromArgb(67, 151, 139); b.FlatAppearance.MouseOverBackColor = Color.FromArgb(51, 91, 88); }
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
                        if (spellName.Length >= 5) screenNotes[spellName] = note;
                        if (currentBoss != null && spellName.Length >= 3) namedNotes[currentBoss][spellName] = note;
                    }
                    if (currentBoss != null && luaLine.Trim() == "},") currentBoss = null;
                }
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
                currentEncounter = f.Count > 2 ? f[2] : "Encounter"; fightStarted = DateTime.UtcNow; lastFightDuration = TimeSpan.Zero; encounterActive = true;
                fightDamageEvents = fightHealingEvents = fightInterrupts = fightDeaths = fightPersonalDebuffs = 0;
                RecordRecent("FIGHT START: " + currentEncounter); status.Text = "Encounter started: " + currentEncounter; return;
            }
            if (ev == "ENCOUNTER_END") {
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
                    if (autoTypeDispelWatch.Checked && dispelTypes.TryGetValue(spellName, out knownDispelType)) TypeDispelRequest(spellName, knownDispelType);
                }
            }
            Dictionary<string, string> bossNotes;
            string note;
            if (!notes.TryGetValue(boss, out bossNotes) || !bossNotes.TryGetValue(spell, out note)) {
                if (!TryNamedNote(boss, spellName, out note) && !importedNotes.TryGetValue(boss + "|" + spell, out note)) return;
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
        private void Alert(string title, string note) {
            overlay.ShowCallout(title, note);
            try { voice.SpeakAsyncCancelAll(); voice.SpeakAsync(note); } catch { }
        }
        private void UpdateTimer() {
            if (timerEnds == DateTime.MinValue) return;
            double remaining = (timerEnds - DateTime.UtcNow).TotalSeconds;
            if (remaining <= 0) { timerEnds = DateTime.MinValue; overlay.ShowCountdown(""); Alert("MECHANIC NOW", timerLabel); return; }
            overlay.ShowCountdown(timerLabel + " in " + Math.Ceiling(remaining).ToString() + "s");
            if (remaining <= 5 && Math.Abs(remaining - Math.Round(remaining)) < 0.12) {
                try { voice.SpeakAsyncCancelAll(); voice.SpeakAsync(Math.Ceiling(remaining).ToString()); } catch { }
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
                    KeyValuePair<string, string> found = new KeyValuePair<string, string>();
                    if ((DateTime.UtcNow - lastScreenAlert).TotalSeconds > 12)
                        foreach (KeyValuePair<string, string> item in screenNotes) if (recognized.IndexOf(item.Key, StringComparison.OrdinalIgnoreCase) >= 0) { found = item; break; }
                    if (found.Key != null && !IsDisposed && IsHandleCreated) BeginInvoke((MethodInvoker)delegate { lastScreenAlert = DateTime.UtcNow; Alert(found.Key, found.Value); status.Text = "Screen tip: " + found.Key; });
                } catch (Exception ex) { if (screenWatch.Checked && !IsDisposed && IsHandleCreated) BeginInvoke((MethodInvoker)delegate { status.Text = "Screen OCR issue: " + ex.Message; }); }
                finally { try { if (File.Exists(shot)) File.Delete(shot); } catch { } screenBusy = false; }
            });
            worker.IsBackground = true; worker.Start();
        }
        private void ShowMechanics() {
            Form f = new Form(); f.Text = "Loaded Mechanic Callouts"; f.StartPosition = FormStartPosition.CenterParent; f.Size = new Size(760, 620); f.BackColor = Color.FromArgb(17, 20, 32); f.ForeColor = Color.White;
            Label intro = new Label(); intro.Text = "Mechanic tips from the installed raid profiles and combat data. Search boss names, spells, or actions."; intro.Left = 18; intro.Top = 16; intro.Width = 700; intro.Height = 28; intro.ForeColor = Color.FromArgb(255, 197, 74); intro.Font = new Font("Segoe UI", 10, FontStyle.Bold); f.Controls.Add(intro);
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
            importedNotes.Clear();
            string addons = Path.GetDirectoryName(Path.GetDirectoryName(addonBox.Text.Trim()));
            if (String.IsNullOrWhiteSpace(addons) || !Directory.Exists(addons)) { status.Text = "Could not find the installed WoW AddOns folder."; return; }
            int imported = 0;
            foreach (string folder in new string[] { "BigWigs_Forever", "DBM-Raids-Forever" }) {
                string root = Path.Combine(addons, folder); if (!Directory.Exists(root)) continue;
                foreach (string file in Directory.GetFiles(root, "*.lua", SearchOption.AllDirectories)) {
                    string source; try { source = File.ReadAllText(file, Encoding.UTF8); } catch { continue; }
                    string boss = FindModuleBoss(file, source); if (boss == null) continue;
                    HashSet<string> ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    foreach (Match m in Regex.Matches(source, @"(?im)^\s*(?:\{\s*)?(?<id>\d{4,})(?:\s*,|\s*\})[^\r\n]*--\s*(?<spell>[A-Za-z][A-Za-z '\-]{2,})")) ids.Add(m.Groups["id"].Value);
                    foreach (Match m in Regex.Matches(source, @"NewSpecialWarning[A-Za-z]+\s*\(\s*(?<id>\d{4,})")) ids.Add(m.Groups["id"].Value);
                    foreach (string id in ids) {
                        string key = boss + "|" + id;
                        if (!importedNotes.ContainsKey(key)) { importedNotes[key] = "Imported " + folder + " mechanic. Follow the matching raid-helper alert for spell " + id + "."; imported++; }
                    }
                }
            }
            status.Text = imported > 0 ? "Imported " + imported + " DBM / BigWigs spell callouts from installed Forever raid modules." : "No readable DBM / BigWigs Forever raid callouts found.";
        }
        private string FindModuleBoss(string file, string source) {
            string haystack = (file + " " + source).ToLowerInvariant();
            foreach (string boss in namedNotes.Keys) {
                string normalized = Regex.Replace(boss.ToLowerInvariant(), "[^a-z0-9]", "");
                string compactText = Regex.Replace(haystack, "[^a-z0-9]", "");
            string moduleName = Regex.Replace(Path.GetFileNameWithoutExtension(file).ToLowerInvariant(), "[^a-z0-9]", "");
            if ((normalized.Length >= 6 && compactText.Contains(normalized)) || (moduleName.Length >= 5 && normalized.StartsWith(moduleName, StringComparison.OrdinalIgnoreCase))) return boss;
            }
            return null;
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




