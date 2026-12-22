# Nits

Nits is a free, open-source menu bar app that gives you control over the displays connected to your Mac. It covers the display features that usually require a paid utility: custom resolutions and refresh rates, per-display brightness down to black, HiDPI, remembered display settings, and turning off the built-in display while an external monitor is connected.

Nits is MIT licensed and built for macOS 26 or later on Apple Silicon. It is distributed directly through GitHub Releases, without an Apple Developer ID or notarization.

> **Status:** 0.1.0. All five core features are implemented: resolutions and refresh rates, brightness to black, HiDPI, display memory, and turning off the built-in display. Core paths are verified on macOS 26 with Apple Silicon built-in and external displays; features that depend on monitor DDC support or the one-time HiDPI administrator write depend on the hardware and are documented in the feature guides. Interfaces may still change before 1.0.

## Features

- **Resolutions and refresh rates.** Choose from every mode macOS exposes for a display, including hidden and duplicate modes, and pick the refresh rate for each resolution. Nits matches modes by size and refresh rate instead of array position, so the same display gets the mode you expect after a reconnect.
- **Brightness to black.** Dim built-in and Apple displays through the system brightness service, external displays through DDC/CI, and everything else through a software gamma table. Reaching zero produces true SDR black with the backlight still on. Where the monitor supports it, Nits can also put the panel into standby with DDC power.
- **HiDPI on any display.** Enable HiDPI modes that WindowServer already generated without any prompt. For displays that need it, install a persistent override with a single administrator prompt, then revert it from the app.
- **Display memory.** Remember the resolution, refresh rate, HiDPI choice, and optionally the arrangement for each display. Nits reapplies them when a display reconnects, after sleep, and after a reboot.
- **Built-in display off.** Turn off the MacBook panel while an external display is connected and the lid is open. Safety rules prevent disabling the last display, and Nits restores the built-in display when the external disconnects or the app quits.
- **Keep display awake.** Prevent the display from sleeping while Nits is running. Toggle it from the menu bar panel or Settings > General; the choice is remembered across launches and updates.
- **Menu bar first.** Nits lives in the menu bar, respects Reduce Transparency and Increase Contrast, and can launch at login.
- **One instance.** Launching Nits again brings the running menu bar app forward instead of starting a second copy.

<!--
Screenshots are not committed yet. Intended layout:

| Menu bar panel | Display settings | HiDPI modes |
| --- | --- | --- |
| `docs/images/menu-bar-panel.png` | `docs/images/settings-displays.png` | `docs/images/hidpi-modes.png` |

Capture guidance and the full shot list live in docs/images/README.md.
Do not commit placeholder or mock images.
-->

## Requirements

- macOS 26 (Tahoe) or later
- An Apple Silicon Mac (M1 or later)
- Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) to build from source

Intel Macs can build and run parts of Nits, but turning off the built-in display is not supported. Features that depend on private display services may also behave differently.

## Install

Nits is ad-hoc signed, not notarized, so macOS asks you to confirm the first launch. This is expected for a free, independently distributed app.

1. Download the latest `Nits-x.y.z.zip` (or the `.dmg`) from [Releases](https://github.com/arthurboss/nits/releases).
2. If you downloaded the zip, move `Nits.app` to `/Applications`. If you downloaded the dmg, open it and drag Nits to Applications.
3. Open Nits once. macOS blocks it. Open System Settings, go to Privacy & Security, scroll to Security, and click **Open Anyway**, then confirm.
4. If the **Open Anyway** button is not shown, remove the quarantine flag and open the app again:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Nits.app
   ```

Each release includes `SHA256SUMS.txt` so you can verify a manual download:

```sh
shasum -a 256 -c SHA256SUMS.txt
```

After the first launch, Nits updates itself through Sparkle. The updater only runs when the build has a Sparkle public key configured, which is the case for official releases.

## Build from source

Install XcodeGen, generate the project, and build:

```sh
brew install xcodegen
git clone https://github.com/arthurboss/nits.git
cd nits
xcodegen generate
open Nits.xcodeproj
```

Or build from the command line:

```sh
xcodebuild -project Nits.xcodeproj -scheme Nits -configuration Debug build
```

Run the platform-independent unit tests:

```sh
swift test --package-path Packages/NitsCore
```

Source builds are ad-hoc signed and not sandboxed. Nits needs no special permissions for its core features. The only administrator prompt is the one-time write of a HiDPI override.

## Privacy

Nits has no telemetry, analytics, crash reporting, accounts, or advertising. It does not collect display contents and does not send usage data anywhere.

The only network activity is the update check. Sparkle requests the appcast from GitHub Pages and downloads a new release from GitHub when one is available. GitHub sees the same request metadata it sees for any download. If you build from source, the updater stays disabled until a Sparkle public key is added to `Info.plist`.

Settings and remembered displays are stored locally under `~/Library/Application Support/Nits`. HiDPI overrides are written to `/Library/Displays/Contents/Resources/Overrides` only when you explicitly install one.

## Recovery note for HiDPI overrides

Persistent HiDPI overrides live outside the app in `/Library/Displays/Contents/Resources/Overrides`. If a display comes up black or unusable after installing an override, boot into Recovery, open Terminal from the Utilities menu, remove the overrides, and reboot:

```sh
rm -rf "/Volumes/Macintosh HD - Data/Library/Displays/Contents/Resources/Overrides"
```

The volume name may differ. If you have another Mac or an external display, try those first. Removing the directory also removes overrides created by other tools. See [Troubleshooting and recovery](docs/howto/troubleshooting.md) for the full procedure.

## Documentation

- [Custom resolutions and refresh rates](docs/howto/custom-resolutions.md)
- [Brightness, blackout, and panel off](docs/howto/brightness.md)
- [HiDPI modes and overrides](docs/howto/hidpi.md)
- [Display memory](docs/howto/display-memory.md)
- [Turning off the built-in display](docs/howto/built-in-display-off.md)
- [Keeping the display awake](docs/howto/keep-awake.md)
- [Troubleshooting and recovery](docs/howto/troubleshooting.md)
- [Release process](docs/release.md) (for maintainers)

## Acknowledgements

Nits exists because several MIT-licensed projects documented and solved these problems in the open. Their code and notes were essential references:

- [Crisp](https://github.com/didriksg/Crisp) for HiDPI overrides, display toggling, and display notes.
- [MonitorControl](https://github.com/MonitorControl/MonitorControl) for DDC/CI on Apple Silicon and brightness handling.
- [displayplacer](https://github.com/jakehilborn/displayplacer) for the private display mode table and transaction ordering.
- [m1ddc](https://github.com/waydabber/m1ddc) for I2C and AV service access.
- [Sparkle](https://github.com/sparkle-project/Sparkle) for secure, free update distribution.

Any adapted code keeps the original copyright notice and names the project it came from. Nits does not include code from GPL or AGPL projects.

## License

MIT. See [LICENSE](LICENSE).
