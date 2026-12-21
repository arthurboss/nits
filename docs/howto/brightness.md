# Brightness, blackout, and panel off

Nits controls brightness per display. The slider combines two mechanisms: the display's own brightness control where one exists, and a gamma trim that fills the gaps between hardware levels. This guide explains what each step does, why "0" is not always the same as "off", and how to recover if a display becomes too dark.

## The combined brightness control

The slider moves in 2% steps. It combines two mechanisms:

1. **Hardware brightness.** For the built-in display and Apple displays, Nits uses the system display service, which exposes 16 backlight levels. For external monitors it sends DDC/CI brightness values, which are whole percentages.
2. **Gamma trim.** The built-in panel cannot dim smoothly between its 16 hardware levels, so Nits scales the display's gamma table to fill the gaps. On a DDC monitor every 2% slider step lands on a 1% hardware level, so no trim is needed there.

On the built-in display the lowest hardware level is the dimmest level at which the backlight is still on, not off. Nits never selects hardware zero while the slider is above zero, so 20% is a dim but visible screen rather than a black one. The gamma trim scales each hardware level down to the requested percentage. The bottom of the slider is the exception: the gamma table is set to zero (software blackout) and the backlight stays on.

The slider advances evenly by 2%, the low end no longer goes black early, and the screen changes smoothly even though the panel has only 16 hardware steps.

The keyboard brightness keys use the same 2% steps when Nits has Accessibility access: Nits intercepts the key events and applies one 2% step through the slider's curve, hardware and gamma trim included. Without that permission macOS keeps handling the keys and moves the built-in panel through its own 16 hardware levels in 6.25% steps, and Nits adopts each level exactly and shows the matching percentage (6%, 13%, 19%, 25%, 31%, 38%, 44%, 50%, 56%, 63%, 69%, 75%, 81%, 88%, 94%, 100%).

The slider is per display. Each display remembers its own level.

## Keyboard brightness keys

Nits can take over the brightness keys with a keyboard event tap so they move in the same 2% steps as the slider instead of macOS's 16 hardware levels. The event tap needs Accessibility access:

1. Open Nits Settings > General, or the menu bar panel, and click **Enable…** next to **2% brightness keys**.
2. In System Settings > Privacy & Security > Accessibility, turn on Nits. The row changes to **2% steps** within a couple of seconds; no relaunch is needed.
3. Press the brightness keys. Each press moves one 2% step, and holding a key repeats.

Nits is ad-hoc signed, so macOS identifies each build as a different app. After installing an update, turn the Accessibility switch off and on again if the keys fall back to 16 levels. Without the permission Nits does nothing harmful: macOS keeps handling the keys and Nits adopts the resulting hardware level.

## Blackout versus panel off

These are different states and Nits labels them differently:

- **Blackout (backlight on).** The gamma table is set to zero. SDR content is black, but the backlight still emits light. On an LCD you may still see a glow in a dark room. This works on every display that uses the normal macOS compositor.
- Blackout stays disabled when no other visible display remains, so a single-screen Mac cannot lock itself out. Connect a second display to black out the built-in one.
- **Panel off (DDC).** Nits sends DDC power mode `0xD6` to the monitor. The panel enters standby and stops emitting light. Support depends on the monitor, the cable, and the port. Wake-up can take a few seconds.

Nits never claims a measured 0 nits for blackout, because the backlight remains on. If you need true zero emission, use a monitor that supports DDC power, or turn the display off at the hardware.

## How each display type is handled

- **Built-in and Apple displays.** Nits uses the private DisplayServices framework to read and write brightness. This is the same service System Settings and the brightness keys use, so keyboard changes and Nits stay in sync. The service exposes 16 backlight levels: without Accessibility access the keys step through them in 6.25% increments up to 100%, while the slider and the 2% key mode trim gamma between them to stay smooth.
- **External displays with DDC/CI.** Nits finds the display's AV service, matches it to the display by EDID vendor, model, and serial number, verifies that the channel answers a VCP `0x10` brightness read, and writes whole-percent brightness values over I2C. It retries failed writes and reads back the result where the monitor allows it. If the channel does not answer, Nits routes the display to software gamma dimming instead of claiming hardware control.
- **DisplayLink, AirPlay, Sidecar, and virtual displays.** These ignore gamma in some configurations. Nits uses a click-through black overlay window on the affected screen instead.
- **Displays with no controllable brightness.** Software dimming still works, unless the compositor ignores gamma on that path.

## DDC notes

DDC/CI is convenient but not guaranteed. Common reasons a monitor does not respond:

- The monitor has DDC/CI disabled in its own menu.
- The cable or adapter does not pass the I2C side channel. Some USB-C hubs and HDMI adapters block it.
- The monitor is connected over HDMI on macOS 26, where DDC regressions have been reported.
- The monitor is in standby or is still waking.

When DDC fails, Nits falls back to software brightness and reports the failure in the interface. A monitor that is black at the hardware level may need its own buttons to come back.

## Auto Brightness, Night Shift, and other tools

- **Auto Brightness.** Manual writes fight the ambient-light adjustment. Turn Auto Brightness off while using Nits, or Nits will warn that its value may be overwritten.
- **Night Shift and f.lux.** Both rewrite the gamma table. Nits captures a baseline table per display and reapplies its factor on top. If colors look wrong after Night Shift changes, reset the display brightness or relaunch Nits.
- **Other brightness tools.** Do not run two tools that write the same DDC register or gamma table at the same time. The last writer wins.

## Restoring a display

Nits restores brightness on reconnect and after wake. If a display stays black after a brightness change:

1. Raise brightness with the keyboard brightness keys. This works for the built-in display even when Nits is not focused.
2. Use the monitor's own buttons or joystick to raise hardware brightness.
3. Quit Nits. Quitting restores the gamma tables captured at launch and removes any overlay.
4. If the screen is still dark, see [Troubleshooting and recovery](troubleshooting.md).

## Persistence

Brightness is stored per display identity under `~/Library/Application Support/Nits`. A display that is not remembered still responds to the slider for the current session. Deleting Nits state while the app is closed resets all remembered brightness levels. User-driven changes snap to the 2% slider grid; a level adopted from the display at launch, from the keyboard keys, or after a reconnect snaps to the display's own hardware grid (16 levels on the built-in panel), so an upgrade does not shift it to a different level.
