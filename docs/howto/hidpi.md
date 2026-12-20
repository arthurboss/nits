# HiDPI modes and overrides

HiDPI means the display renders at twice the logical resolution and downsamples to the panel. Text and interface elements look sharper at the same physical size. macOS enables HiDPI automatically for Retina displays, but not for every external monitor.

Nits offers two ways to enable it.

## Option 1: Apply an existing hidden mode

WindowServer often generates HiDPI modes for a display without listing them in System Settings. Nits reads the private display mode table and exposes those modes directly.

1. Select the display in the Nits panel.
2. Open the resolution controls.
3. Pick a HiDPI mode marked with the badge.

This path needs no administrator prompt and takes effect immediately. The mode is a normal display mode, so the screen may blink while the transaction commits.

Hidden HiDPI modes are not always restored by macOS after sleep or a reconnect. Nits reapplies the selected mode through display memory, so the display returns to it when it comes back.

## Option 2: Install a persistent override

Some displays have no hidden HiDPI modes, or the modes macOS generated are not the sizes you want. Nits can add HiDPI modes to the system for that display model.

1. Select the display.
2. Choose the HiDPI sizes you want.
3. Click install. macOS asks for an administrator password. This is the only privileged step in Nits.
4. Nits writes the override and soft-reconnects the display. The screen blinks for about a second.
5. Pick the new mode from the resolution list.

The override applies to every display with the same vendor and product ID, not only the connected unit. If you have two identical monitors, both get the new modes.

### What is written

Nits creates a property list under:

```text
/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<vendor>/DisplayProductID-<product>
```

The file contains `scale-resolutions` entries. Each entry is a backing pixel size in big-endian form. Nits generates the forms macOS accepts for the panel and validates the complete plist before it is installed.

Nits does not write `default-resolution`, does not change the display's preferred mode, and does not patch the EDID. Those changes are the usual cause of an unbootable display and are deliberately out of scope.

### Revert

Turn the override off. Nits deletes only the file it created and soft-reconnects the display. If an override file already existed for that display model, Nits records it before making any change and does not remove it when you revert.

## Recovery

A bad override can leave a display black. Before installing one, know the recovery path:

1. If another display works, use it to open the Nits panel and revert, or open Terminal and remove the overrides.
2. If no display works, boot into Recovery, open Terminal from the Utilities menu, remove the overrides directory, and reboot.

The exact commands are in [Troubleshooting and recovery](troubleshooting.md). Removing the directory also removes overrides from other tools, so use it as a last resort.

## Limits

- Nits 1.0 does not add arbitrary timings. That requires an edited EDID.
- The WindowServer has a maximum backing size on some Apple Silicon models. If a requested HiDPI size exceeds it, Nits will not offer that size.
- A virtual display fallback for panels beyond the system cap is planned after 1.0.
