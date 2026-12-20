# Raid Assist Companion

Original companion and addon source code is MIT licensed; see [LICENSE](LICENSE). Blizzard-owned game artwork and data, and third-party materials, remain under their respective terms.

Windows helper for WoW Forever: reads the game's `WoWCombatLog*.txt`, speaks supported mechanic callouts, displays an overlay, and uses optional Tesseract OCR to match visible spell names and boss health phases against the installed raid profiles.

The companion scans installed `DBM-Party-*`, `DBM-Raids-*`, `LittleWigs*`, and `BigWigs_*` Lua modules for explicit dungeon and raid spell alerts at startup in the background; **IMPORT DBM / BIGWIGS** rescans your local addon library on demand. It reads DBM spell event registrations and warnings, plus BigWigs/LittleWigs spell log and message calls. Keep the local addons updated to refresh this source. Alerts that a module derives dynamically without an explicit spell ID cannot be imported from static Lua text. The import does not fetch or interpret guide pages or videos. Use **VIEW MECHANICS** to browse the loaded spell-name tips and imported callouts.

The companion now uses the add-on's Pretzel logo. Character names are detected automatically: start the companion, type `/combatlog` in WoW, and attack a hostile mob once. The helper identifies the player-owned attack from the live log, shows the detected name, and saves it in the current Windows user's AppData. It re-detects at each launch rather than assuming a previously saved character is currently logged in, so players do not need to enter or look up their names.

The companion follows the most recently modified `WoWCombatLog*.txt` file. For a log updated within the last 30 minutes, it reads only the final 256 KB to populate recent events; for an older file, it waits at the end for new lines. When it switches to a newer log, the recent feed and encounter counters reset. Older files are left in the WoW Logs folder and are not deleted.

The selected speech voice, rate, and volume are saved per Windows user in `%APPDATA%\BeerAndPretzelsMechanicOverlay\voice.txt` and restored at launch. Voice list refreshes preserve the saved choice if that voice is temporarily unavailable. After replacing companion files, use **RELOAD CHANGES** to start the updated script; the current window stays open if the replacement window fails to start.

Screen watch is optional and off by default. It captures the primary display every 2.2 seconds and runs Tesseract OCR; use windowed or borderless mode. It can miss small or fast text and may match unrelated visible text. When the boss name and health percentage are visible, it calls known phase thresholds for Onyxia (65%, 40%), Elder Tangleclaw (30%), The Wild King (60%, 45%), and the Time-Lost Battalion (45%). OCR mechanic notes require both the profile boss name and mechanic name to be visible, avoiding matches from unrelated alias and loot tables. If OCR detects a changed target name next to a health percentage, it reminds you to press R in WoW to mark the target Skull. Tesseract OCR must be installed for screen and boss health watching.

## Scholomance

The companion includes two verified Scholomance callouts from the installed DBM Party modules: Darkmaster Gandling's Shadow Portal (spell 17950) and Lord Alexei Barov's Veil of Shadow (spell 17820). The other installed Scholomance DBM files currently contain no active warning definitions.

## Locally learned encounter patterns

During watched fights, the companion records cast observations for bosses in the installed mechanic data. It keeps local counts, repeat intervals, and recurring spell-to-spell orderings in `%APPDATA%\BeerAndPretzelsMechanicOverlay\learned-patterns.tsv`; it does not upload combat logs. Open **View mechanics** to see learned observations alongside the installed notes. Learned entries are observations and timing patterns, not verified strategy instructions. Timestamps and sequence gaps can vary with phases, targets, and log coverage.

Additional live combat tools: the companion tracks fight starts/ends, damage and healing event counts, interrupts, deaths, and personal debuffs. **SPEAK EVERY DEBUFF APPLIED TO MY CHARACTER** is on by default and repeats an identical debuff at most once every 18 seconds. **FIGHT SUMMARY** and **RECENT EVENTS** show the current or last encounter telemetry. The main window scrolls on shorter displays.

**Auto-update:** at launch the companion checks the `update.json` manifest at the URL set in `$UpdateManifestUrl` (top of `MechanicBeaconOverlay.ps1`). If a newer version exists it asks before installing, verifies the download's SHA-256, backs up the current files to `_backup` (last 3 kept), installs, and relaunches. Use **Check for updates** in the main window to run the same check manually when needed. If the check fails or you are offline it just starts normally. Optional settings live in `%APPDATA%\BeerAndPretzelsMechanicOverlay\settings.json`: `{"autoUpdate": false}` turns it off, `{"silentUpdate": true}` skips the prompt, and `{"gameRoot": "D:\\Games\\World of Warcraft\\_forever_"}` keeps your game folder across updates. The `.bat` launcher is never overwritten by an update.


**Auto-send dispel/cure request:** when **SPEAK EVERY DEBUFF APPLIED TO MY CHARACTER** fires and the debuff is in the built-in or custom dispel-type list, checking **Auto-send known dispel requests to chat** brings WoW to the foreground, opens a fresh chat line, types a message like `/party Need Poison dispel: Deadly Poison`, and presses Enter to send it. Choose Party, Raid, Guild, Say, or Yell from the chat dropdown. This is off by default and limited to one message every 4 seconds. Run the companion at the same privilege level as WoW (the launcher no longer forces administrator mode) so Windows allows keyboard input. Window titles with extra realm/build text are supported. Spell matching ignores punctuation and spacing differences. If a debuff is not in the list, the status line identifies it so you can add it to `DispellableDebuffs.tsv` (format: `Spell Name<TAB>Type`). Since enabling it sends real chat messages and briefly takes window focus, only turn it on when you want those requests posted to the selected channel.

Use **Test dispel chat** to verify the focus and keyboard path. It sends `Need Magic dispel: TEST DISPEL (please ignore)` to the selected channel, so it posts a real chat message. The sender opens WoW chat with `/` and pastes the complete request in one operation; it does not press Escape, which could open the game menu. The previous clipboard contents are restored after pasting.

Mycosis is classified as a Disease dispel. Its request waits 4 seconds after the debuff is detected before sending.

Use **Reload changes** to close and relaunch the overlay from its current script file, so edits to the Desktop copy take effect without manually reopening it.

**Voice selection:** a Voice dropdown lets you pick from the SAPI5 voices Windows knows about, plus Rate (-10 to 10) and Volume (0-100) controls. It scans both the 64-bit and 32-bit registry voice-token locations so voices that don't show up in some apps due to a 32/64-bit mismatch still appear here. **Refresh voices** rescans without restarting the app (use it after installing a voice package with its own installer). **Import voice (.reg)...** lets you bring in a SAPI5 voice package that ships as a `.reg` file plus a binary rather than a full installer - it runs `reg import` on the file you pick, after a confirmation, since importing a `.reg` file can change any part of the registry, not just voices, so only use files from a package you trust. Your voice, rate and volume are saved to `%APPDATA%\BeerAndPretzelsMechanicOverlay\voice.txt` and reapplied on the next launch.

The Voice dropdown supports **eSpeak NG** directly as a non-SAPI text-to-speech engine. Use **Voice setup...** to browse to `espeak-ng.exe` or import a SAPI voice. The selector also supports **Piper neural voices** for natural-sounding full-text alerts. Choose **Voice setup... → Install / update Piper voices** to install the local Piper engine and English female/male starter voices. Piper runs offline after setup, with model files saved under `%APPDATA%\BeerAndPretzelsMechanicOverlay\Piper\voices`. The starter models are about 126 MB in total. Their model cards identify the source dataset license as CC BY-NC-SA 4.0; check those terms before using the generated audio commercially. The Piper engine itself is GPL-3.0-or-later. SAPI adapters can expose additional Windows or cloud voices through the existing SAPI list.

**DBM and LittleWigs voice pack installer:** run `Install WoW DBM and LittleWigs Voices.bat` to install BBVoicePack into WoW Forever's AddOns folder. It provides DBM voice packs and BigWigs countdown voices; LittleWigs uses BigWigs' voice settings. These are fixed recorded callouts, so they are selected inside DBM or BigWigs and are separate from the companion's arbitrary-text TTS selector.

The companion uses a more compact speech panel. Buttons brighten and gain a teal outline on hover, turn gold while pressed, and show a matching focus ring. Feature checkboxes change accent color when enabled.
## Companion 1.0.5 patch notes

The main window now fits more screen sizes and is no longer always-on-top. Dispel chat lookup supports variable WoW window titles and punctuation-insensitive spell matching. The built-in list includes additional common debuffs, unknown debuffs are reported in the status line, and the launcher no longer elevates itself (which can prevent Windows from accepting simulated input in a normally launched game).

The optional dispel helper sends known requests to the selected Party, Raid, Say, or Yell channel. It remains off by default and has a four-second cooldown. The companion briefly focuses WoW to send the message.
# Launch recovery

Start the companion with `Start Mechanic Beacon Overlay.bat`. It checks for PowerShell and the main script, displays startup errors, then tries `MechanicBeaconOverlay.ps1.bak` if the current script exits with an error. Startup details are appended to `%APPDATA%\BeerAndPretzelsMechanicOverlay\startup-errors.log`.

