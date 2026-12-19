# Beer-N-Pretzels

Beer-N-Pretzels includes the **Beer And Pretzels** World of Warcraft addon and its optional Windows companion. The companion reads the game's local combat log and displays mechanic callouts; it does not send raid chat messages.

## Previews

![Beer And Pretzels addon preview](previews/addon.png)

![Windows launcher batch file preview](previews/windows-launcher.png)

## Current versions

- **Addon:** 2.8.21 (interface 16001)
- **Windows companion:** 1.0.1

## Install the addon

1. Download `BeerAndPretzels-2.8.21.zip` from the [2.8.21 release](https://github.com/ProtPingu/Beer-N-Pretzels-/releases/tag/v2.8.21).
2. Extract the `BeerAndPretzels` folder into `_forever_\Interface\AddOns\`.
3. Confirm `BeerAndPretzels.toc` is directly inside `_forever_\Interface\AddOns\BeerAndPretzels\`.
4. In WoW, reload the UI with `/reload`.

## Start the Windows companion

1. Download `MechanicBeaconOverlay-1.0.1.zip` from the [1.0.1 companion release](https://github.com/ProtPingu/Beer-N-Pretzels-/releases/tag/v1.0.1).
2. Extract the `MechanicBeaconOverlay` folder.
3. Double-click `Start Mechanic Beacon Overlay.bat`.
4. Enable Advanced Combat Logging in WoW, type `/combatlog`, and confirm the companion is watching the `Logs` folder.

The companion offers spoken callouts, a click-through overlay, fight summaries, recent events, optional screen OCR, and local DBM/BigWigs import. Auto-type for dispel requests is off by default. See `MechanicBeaconOverlay/README.md` for details.

## Rollback downloads

Older addon and companion ZIPs saved locally are attached to the [latest addon release](https://github.com/ProtPingu/Beer-N-Pretzels-/releases/tag/v2.8.21) with their original filenames. Their embedded `.toc` versions are used in the release notes where they differ from an archive filename.
