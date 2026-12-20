# Beer-N-Pretzels

Beer-N-Pretzels includes the **Beer And Pretzels** World of Warcraft addon and its optional Windows companion. The companion reads the game's local combat log and displays mechanic callouts. Its optional known-dispel helper can send a request to the selected chat channel when enabled.

The original addon and companion source code are MIT licensed. The license is included in the repository and in both project folders; Blizzard-owned game artwork and data, plus third-party materials, retain their respective terms.

## Preview

![Beer And Pretzels addon preview](previews/addon.png)

![Windows launcher preview](previews/windows-launcher.png)

## Current versions

- **Addon:** 2.8.24 (interface 16001)
- **Windows companion:** 1.0.4

## Install the addon

1. Download `BeerAndPretzels-2.8.24.zip` from the [2.8.24 release](https://github.com/ProtPingu/Beer-N-Pretzels-/releases/tag/v2.8.24).
2. Extract the `BeerAndPretzels` folder into `_forever_\Interface\AddOns\`.
3. Confirm `BeerAndPretzels.toc` is directly inside `_forever_\Interface\AddOns\BeerAndPretzels\`.
4. In WoW, reload the UI with `/reload`.

## Raid planning and readiness

Version 2.8.24 adds a per-boss cooldown and reminder timeline, saved assignment notes for dispels and interrupts, personal buff/cooldown checks, local mechanic notes, optional instance-entry combat logging, a ready check, a one-player invite button, and a floating click-to-mark raid marker bar. Marks and invites require a deliberate click. Teammate readiness and assignments are not automatically detected. The Raid Route Planner remains disabled.

## Start the Windows companion

1. Download `MechanicBeaconOverlay-1.0.4.zip` from the [1.0.4 companion release](https://github.com/ProtPingu/Beer-N-Pretzels-/releases/tag/v1.0.4).
2. Extract the `MechanicBeaconOverlay` folder.
3. Double-click `Start Mechanic Beacon Overlay.bat`.
4. Enable Advanced Combat Logging in WoW, type `/combatlog`, and confirm the companion is watching the `Logs` folder.

The companion offers spoken callouts, a click-through overlay, fight summaries with copy and text export, recent events, optional screen OCR, and local DBM/BigWigs import. Auto-send for known dispel requests is off by default; when enabled, it sends to the selected Party, Raid, Say, or Yell channel. See `MechanicBeaconOverlay/README.md` for details.

## Rollback downloads

Previous addon and companion versions are retained on the GitHub releases page. Each new release includes the immediately previous build as a rollback download.
## Version 2.8.24 patch notes

- Fixed overlapping Raid Plan controls and clipped readiness labels.
- Repaired the floating marker buttons using secure, user-clicked macros, and raised the bar above the settings UI.
- Automatic marking remains unavailable because WoW requires a hardware click for protected raid-mark actions.
- The Raid Route Planner remains disabled.

## Version 2.8.24 and companion 1.0.4 patch notes

### Fixed

- Repositioned Raid Plan controls so schedule status, the auto-start option, and encounter selector no longer overlap.
- Shortened readiness prompts so their labels fit the panel.
- Raised the raid marker bar above the settings screen and changed marker buttons to secure, click-triggered macros.
- Improved companion game-window focus checking before dispel chat messages.

### Added

- Added opt-in automatic sending for known dispel requests to the selected chat channel, with a four-second cooldown. It remains off by default.
- Kept the Raid Route Planner disabled. Automatic raid marking remains blocked by WoW protected-action rules; markers must be clicked.
