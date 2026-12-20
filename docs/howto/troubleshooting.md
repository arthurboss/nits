# Troubleshooting and recovery

This page covers the failures that can leave a display unusable and the steps that bring it back. Start with the section that matches the symptom. If the screen is black right now, go straight to [Black screen after a HiDPI override](#black-screen-after-a-hidpi-override).

## Black screen after a HiDPI override

A bad override can make a display come up black. If another display still works, open Terminal there and remove the overrides. If no display works, use Recovery.

### From a working session

```sh
sudo rm -rf "/Library/Displays/Contents/Resources/Overrides"
```

Then reconnect the affected display, or reboot. Removing the directory removes every override, including ones created by other tools. If you only want to remove Nits files, delete the vendor and product directory Nits created under that path.

### From Recovery

1. Shut down the Mac.
2. Press and hold the power button until "Loading startup options" appears.
3. Select Options, then Continue.
4. If the data volume is encrypted, unlock it when prompted.
5. Open Utilities, then Terminal.
6. Find the startup volume and remove the overrides:

   ```sh
   for volume in /Volumes/*; do
     overrides="$volume/Library/Displays/Contents/Resources/Overrides"
     if [ -d "$overrides" ]; then
       echo "Removing $overrides"
       rm -rf "$overrides"
     fi
   done
   ```

7. Restart.

The volume may be named something other than "Macintosh HD". The loop handles any name. Do not delete other files under `Library/Displays`.

## Built-in display does not come back

This can happen after turning off the built-in display, especially on base M3 models.

1. Reconnect or unplug the external display. Nits restores the built-in display when the external leaves.
2. Quit Nits from the menu bar panel. Quitting restores the built-in display.
3. Run the CoreGraphics restore call:

   ```sh
   swift -e 'import CoreGraphics; CGRestorePermanentDisplayConfiguration()'
   ```

4. Reboot.

If the built-in display is still dark, start in safe mode and check whether macOS brings it back without loading third-party software. To enter safe mode on Apple Silicon, shut down, hold the power button until the startup options appear, select the startup disk while holding Shift, and choose Continue in Safe Mode. If the display returns in safe mode, quit Nits before restarting normally and report the issue with the details. Do not repeatedly toggle the display while it is failing to return.

## Display stays black after a brightness change

1. Press the keyboard brightness up key. This affects the built-in display even when Nits is not focused.
2. Use the monitor's own controls to raise hardware brightness or leave standby.
3. Quit Nits. Quitting restores the gamma tables captured at launch and removes overlays.
4. Reconnect the display.

A monitor that was put into DDC standby may need a few seconds and a button press before it wakes. If the monitor has no physical controls and does not wake, unplug its power for ten seconds.

## App is blocked by Gatekeeper

Nits is ad-hoc signed, not notarized. On first launch macOS blocks it.

1. Open System Settings, go to Privacy & Security, scroll to Security.
2. Click **Open Anyway** next to the Nits message, then confirm.
3. If the button is not shown, run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Nits.app
   ```

4. Open Nits again.

If the app still refuses to launch, download it again and verify the checksum against `SHA256SUMS.txt` from the same release.

## DDC brightness does not work

1. Connect the monitor directly to the Mac, without a hub or adapter, to test.
2. Enable DDC/CI in the monitor's own menu.
3. Try DisplayPort or USB-C instead of HDMI. DDC over HDMI has known regressions on macOS 26.
4. Wake the monitor before changing brightness.
5. Use software brightness as a fallback. It works even when DDC does not.

Some monitors implement DDC only partially. Brightness may work while power mode does not, or the other way around.

## A display is not remembered

1. Confirm the display is set to be remembered.
2. Check for a second display with the same vendor, model, and serial. Nits refuses to guess between identical monitors.
3. Reapply the mode manually so a fresh entry is saved.
4. Quit Nits, move `~/Library/Application Support/Nits/displays.json` aside, and relaunch to reset the store.

## Updates do not work

- Official releases enable the updater. A source build without a Sparkle public key does not check for updates.
- Nits requests the appcast from GitHub Pages. If Pages is unavailable, use the Releases page for a manual download.
- A manual update follows the same Gatekeeper confirmation as a first install.

## Collecting diagnostics

Include these details in a bug report:

- Nits version, from the About window or the release tag.
- macOS version, from System Settings or `sw_vers`.
- Mac model, from the Apple menu.
- Display list, from `system_profiler SPDisplaysDataType`.
- Connection type for each display: built-in, USB-C, DisplayPort, HDMI, AirPlay, Sidecar, or DisplayLink.
- What you did, what you expected, and what happened.

If you attach logs, open Console, filter by the Nits process, and copy the relevant lines. Remove serial numbers and other personal information before posting publicly.

## Reset all Nits state

1. Quit Nits.
2. Remove the app data:

   ```sh
   rm -rf "$HOME/Library/Application Support/Nits"
   ```

3. If you installed a HiDPI override, turn it off first or remove the override file.
4. Relaunch Nits.

This resets remembered displays and brightness. It does not change any display mode currently in effect until the next change or reboot.

## Reporting a security issue

Do not open a public issue for a security problem. Follow [SECURITY.md](../SECURITY.md).
