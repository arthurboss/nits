# Custom resolutions and refresh rates

Nits lets you pick a display mode directly instead of cycling through System Settings, and lets you add resolutions macOS does not offer. This guide covers both paths, what Nits writes to disk, and how to undo it.

## Pick an existing mode

1. Open the Nits menu bar panel.
2. Select the display you want to change.
3. Open the resolution and refresh controls.
4. Pick a resolution, then a refresh rate.

Nits lists the modes macOS reports for that display. HiDPI modes are marked with a badge and grouped next to their logical size. Duplicate modes hidden by System Settings are included.

Mode changes are applied as one transaction. If the display rejects the new mode, the previous mode stays in place. Nits does not fall back to a low refresh rate or a non-native resolution when a saved mode is missing.

### Refresh rate matching

Nits identifies a mode by its size and refresh rate, not by its position in the mode list or by `ioDisplayModeID` alone. Refresh rates are matched with a small tolerance, so a display that reports `59.94` and one that reports `60` are treated as the same mode where appropriate. Fractional rates reported by the system are preserved. Built-in panels that report `0` Hz fall back to the display link's nominal rate.

A monitor connected over HDMI may offer fewer rates than the same monitor over DisplayPort. Check the cable and input before assuming a rate is missing.

## Add a resolution macOS does not list

Some panels support timings that macOS never advertises, or you may want a specific HiDPI backing size. The custom resolution editor creates a model override for the display.

1. Select the display.
2. Open the custom resolution editor.
3. Enter the logical resolution and the backing scale.
4. Apply. macOS asks for an administrator password once per display model.

Nits writes a property list to:

```text
/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-<vendor>/DisplayProductID-<product>
```

The file contains `scale-resolutions` entries for the requested backing sizes. Nits validates the plist with `plutil`, sets permissions to `644`, and moves it into place atomically. It does not write `default-resolution` and does not patch the display EDID.

The override applies to every display with the same vendor and product ID, not just the unit that is connected. Two identical monitors share one file. The app says so before writing.

After writing, Nits soft-reconnects the display by disabling and re-enabling it inside one configuration transaction. The screen blinks for about a second. The new modes appear when the display comes back.

### Revert

Turn the custom resolution or HiDPI override off for that display. Nits deletes only the file it created, then soft-reconnects the display. If an override file already existed for that display model, Nits records it before making any change and does not remove it when you revert.

## Limits

- Timings that the monitor does not advertise require an edited EDID. That is outside Nits 1.0 and belongs in a dedicated EDID tool.
- Some panels cannot back a 2x buffer at high logical resolutions. On affected Apple Silicon models the system caps HiDPI backing sizes; Nits will not offer a size the WindowServer cannot allocate.
- A resolution can be valid and still look wrong if the monitor scales it. Prefer native timings when image quality matters.

## Safety

The override path is the riskiest operation in Nits because it changes a system directory. The app keeps the risk bounded:

- Only `scale-resolutions` is written. `default-resolution` and EDID patching are deliberately excluded.
- Input is validated before the privileged command runs.
- Files are written through a temporary file in the destination directory, checked, then moved.
- The display is soft-reconnected instead of restarting the Mac.
- Removal deletes only the file Nits created.

If the display stays black after an override, see [Troubleshooting and recovery](troubleshooting.md). The short version is to boot into Recovery and remove `/Library/Displays/Contents/Resources/Overrides`.
