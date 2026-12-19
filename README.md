# Beer-N-Pretzels

Beer-N-Pretzels includes the **Beer And Pretzels** World of Warcraft addon and its optional Windows companion. The companion reads the game's local combat log and displays mechanic callouts; it does not send raid chat messages.

## Preview

![Beer And Pretzels addon preview](previews/addon.png)

## Current versions

- **Addon:** 2.8.23 (interface 16001)
- **Windows companion:** 1.0.2

## Install the addon

1. Download `BeerAndPretzels-2.8.23.zip` from the [2.8.23 release](https://github.com/ProtPingu/Beer-N-Pretzels-/releases/tag/v2.8.23).
2. Extract the `BeerAndPretzels` folder into `_forever_\Interface\AddOns\`.
3. Confirm `BeerAndPretzels.toc` is directly inside `_forever_\Interface\AddOns\BeerAndPretzels\`.
4. In WoW, reload the UI with `/reload`.

## Raid planning and readiness

Version 2.8.23 adds a per-boss cooldown and reminder timeline, saved assignment notes for dispels and interrupts, personal buff/cooldown checks, local mechanic notes, optional instance-entry combat logging, a ready check, a one-player invite button, and a floating click-to-mark raid marker bar. Marks and invites require a deliberate click. Teammate readiness and assignments are not automatically detected. The Raid Route Planner remains disabled.

## Start the Windows companion

1. Download `MechanicBeaconOverlay-1.0.2.zip` from the [1.0.2 companion release](https://github.com/ProtPingu/Beer-N-Pretzels-/releases/tag/v1.0.2).
2. Extract the `MechanicBeaconOverlay` folder.
3. Double-click `Start Mechanic Beacon Overlay.bat`.
4. Enable Advanced Combat Logging in WoW, type `/combatlog`, and confirm the companion is watching the `Logs` folder.

The companion offers spoken callouts, a click-through overlay, fight summaries with copy and text export, recent events, optional screen OCR, and local DBM/BigWigs import. Auto-type for dispel requests is off by default. See `MechanicBeaconOverlay/README.md` for details.

## Rollback downloads

Previous addon and companion versions are retained on the GitHub releases page. Each new release includes the immediately previous build as a rollback download.