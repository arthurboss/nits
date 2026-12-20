# Display memory

Nits remembers how each display is configured and reapplies the settings when the display reconnects. This is the feature that makes a docked setup feel native: plug in the monitor and the resolution, refresh rate, and HiDPI choice come back without opening System Settings.

## What is remembered

For each display identity:

- Resolution
- Refresh rate
- HiDPI mode choice
- Optionally, the display's origin and which display is the main display

Brightness is stored separately and restored through the same reconnect path.

Remembering is opt-in per display: turn on **Remember this display's mode** in Settings > Displays. While it is on, a successful resolution, refresh-rate, or HiDPI change made in Nits updates the saved mode.

A setting is saved only after a successful user-initiated change. Nits does not save a mode that failed to commit, and it does not record changes that macOS made on its own.

## When settings are restored

Nits watches display reconfiguration events. When a display is added or enabled, it waits for the event stream to settle before applying anything:

1. The reconfiguration callback reports the change. Nits ignores the begin phase and acts on the end phase.
2. A short debounce runs, so a dock that brings up two displays and an audio device produces one restore, not several.
3. Nits confirms the display is online, active, and has modes.
4. All changes are applied in one transaction. If the transaction fails, Nits retries with a bounded backoff, then leaves the display alone.

The same flow runs after sleep and after a reboot, when the display is already connected.

## How a display is identified

Apple Silicon can assign a new CoreGraphics UUID to a display when it moves between display engines, and identical monitors can swap identifiers. Nits therefore does not rely on the UUID alone. It resolves identity in this order:

1. Panel serial string, vendor, and model. When the panel exposes no serial string, Nits uses the panel's EDID UUID as the stable identifier.
2. CoreGraphics display UUID.
3. Vendor, model, serial, and unit number or location.

If two connected displays resolve to the same identity, Nits does not guess. It flags the ambiguity and leaves automatic restore off for those displays until you assign them manually. This is the safe behavior for two identical monitors.

## What is not restored

- Mirroring relationships. Nits breaks mirror sets when it needs to act on a single display, but it does not recreate a mirror layout in 1.0.
- Virtual displays, AirPlay, and Sidecar sessions. These have unstable identities and are ignored.
- Arrangement, unless you enable the remember arrangement option. Arrangement restore is off by default because moving windows between displays is disruptive if the layout is not what you expect.
- Modes that are no longer available. If the monitor no longer offers the saved resolution or refresh rate, Nits keeps the current mode instead of forcing a lower rate or a non-native resolution.

## Where the data lives

```text
~/Library/Application Support/Nits/displays.json
```

The file is schema-versioned and written atomically. It contains identity fingerprints and mode tuples, not display contents. Deleting it while Nits is closed resets all remembered displays; Nits creates a new file on the next change.

## If a display is not restored

1. Confirm **Remember this display's mode** is on for the display in Settings > Displays.
2. Check whether another connected display has the same vendor, model, and serial. Identical monitors are intentionally not guessed.
3. Reapply the mode manually once. That creates a fresh saved entry.
4. If the saved mode no longer exists on the monitor, choose a currently available mode and save it.

For persistent problems, quit Nits, move `displays.json` aside, and relaunch. That starts from a clean store without touching any system settings.
