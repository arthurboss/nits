# Turning off the built-in display

Nits can disconnect the built-in display while an external monitor is connected and the lid is open. The Mac keeps running, the external display stays active, and the built-in panel goes dark. This is useful for a desk setup where the laptop screen would otherwise sit next to a larger monitor.

This feature is Apple Silicon only. It uses a private SkyLight call that performs a real display disconnect, not a mirror or a black overlay.

## Manual toggle

Select the built-in display in the Nits panel and choose the turn-off action. The built-in display disappears from the display list. To bring it back, choose the restore action in the panel, or use any of the automatic restore paths below.

The toggle requires at least one other active physical display. Nits refuses to disable the last display.

## Automatic rule

Nits can turn off the built-in display automatically when an external display connects. The rule is off by default.

When enabled, the rule:

- Requires at least one physical external display to be active.
- Ignores AirPlay, Sidecar, DisplayLink, and virtual displays. A TV streamed over AirPlay does not count as an external display for this rule.
- Counts a real monitor as physical even when it reports no EDID vendor or model, as some KVM, dock, and capture-adapter setups do. A display without a physical external display engine behind it still never counts.
- Breaks mirror sets before changing anything, so the external display is not left mirroring a disabled panel.
- Records which external display was attached. If that display leaves and returns, Nits reapplies the rule; when it leaves for good, Nits restores the built-in display.

## Safety rules

Turning off a display is the feature most likely to leave you without a screen, so Nits enforces several rules:

- Never disable the only active display.
- Never disable a display while fewer than two physical displays are active.
- Do not run DDC or I2C operations during the display transaction.
- Do not toggle while displays are asleep or while the lid is closing.
- Re-enable the built-in display when the external display is unplugged.
- Re-enable the built-in display when Nits quits.
- Check the display state after wake and restore the built-in display if the external display did not come back.

## Known hardware issue: base M3 models

Some base M3 MacBook Air and entry M3 Pro configurations have a known problem where the built-in display does not reconnect reliably after a disconnect. Nits shows a warning on those models, and the automatic rule stays off unless you turn it on yourself.

If you use the feature on one of these machines, keep the recovery paths below within reach and avoid enabling the automatic rule.

## Restore paths

Try these in order:

1. Use the Nits panel to restore the built-in display.
2. Unplug the external display. Nits restores the built-in display when the external leaves.
3. Quit Nits. Quitting restores the built-in display.
4. Sleep and wake the Mac. Nits checks display state on wake.
5. Reconnect the external display, then use the Nits panel again.

## If the built-in display does not return

First try `CGRestorePermanentDisplayConfiguration`, which asks WindowServer to restore the permanent display configuration for the current user:

```sh
swift -e 'import CoreGraphics; CGRestorePermanentDisplayConfiguration()'
```

If `swift -e` is not available, save the same code to a file and run it:

```sh
cat > /tmp/restore-displays.swift <<'EOF'
import CoreGraphics

CGRestorePermanentDisplayConfiguration()
EOF
swift /tmp/restore-displays.swift
```

Then reboot. If the built-in display is still dark after a reboot, boot into Recovery and follow [Troubleshooting and recovery](troubleshooting.md). Do not repeatedly toggle the display while it is failing to return.

## What this feature does not do

- It does not change the clamshell behavior of the Mac. Closing the lid with an external display connected is handled by macOS, not Nits.
- It does not turn off the external display. Use the same toggle on that display if it supports being disconnected.
- It does not promise to keep the built-in display disabled after a reboot. Nits restores the built-in display on quit and when the external display disconnects. If the display is still off after a restart, use the restore paths above.
