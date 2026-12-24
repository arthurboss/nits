# Changelog

All notable changes to Nits are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.7] - 2026-12-24

### Fixed

- The built-in display is now restored when the external display is unplugged while the built-in is off. A SkyLight-disabled panel can disappear from every display list, so Nits keeps it from its remembered identity, reacts to the screen-parameter change even without a CoreGraphics callback, and enables it with the permanent display configuration so the same reconfiguration does not undo the restore.
- Turning off the built-in display now works with real external monitors that report no EDID identity because a KVM, dock, or capture adapter sits in between. Vendor and model zero no longer implies virtual: only a display without a physical external display engine is treated as virtual, so AirPlay, Sidecar, DisplayLink, BetterDisplay-style screens, and phantom displays still never count as a physical external.

## [0.2.6] - 2026-12-22

### Added

- Keep the display awake. A new option in the menu bar panel and in Settings > General prevents the display from sleeping while Nits is running. The choice is remembered across launches and updates, and Nits explains when the system power assertion cannot be created.

## [0.2.5] - 2026-12-21

### Fixed

- Accessibility permission for the 2% brightness keys now survives app updates. Builds are re-signed with a stable code-signing requirement based on the bundle identifier instead of a per-build code hash, so macOS keeps the grant instead of asking for it again after every update.

## [0.2.4] - 2026-12-21

### Added

- Keyboard brightness keys can drive the 2% steps. With Accessibility permission, Nits intercepts the brightness keys and applies its own 2% step through the slider's curve, including the hardware level and gamma trim. Without the permission macOS keeps its 16 hardware levels and Nits adopts them. Grant it from Settings > General or the menu bar panel; ad-hoc signed builds may need the toggle re-enabled after an update.

### Changed

- Brightness now moves in 2% steps. The built-in display's 16 hardware backlight levels are bridged with a gamma trim, so the low end dims smoothly instead of going black at 20%, and hardware zero is never selected while the slider is above zero. DDC monitors map each 2% step to a 1% hardware level.
- Without Accessibility access, keyboard brightness keys are handled by macOS, which moves the built-in panel through its own 16 hardware levels in 6.25% steps up to 100%. Nits adopts each level exactly and shows the matching percentage.

### Fixed

- Keyboard brightness keys now reach 100%. DisplayServices reports a hardware level with float noise, and a reading just above a level was rounded up to the next one, so the panel stopped at 94% and the next key press was ignored. Readings and adopted levels now snap to macOS's own 16 hardware levels, and a backlight-off reading is recovered by the next key press.

## [0.2.1] - 2026-12-21

### Fixed

- Launch at login now persists across version updates. Nits stores the preference as a user LaunchAgent instead of an SMAppService login item, which stopped matching after an update because each ad-hoc signed build gets a new code hash. Existing enabled login items migrate automatically on first launch.

## [0.2.0] - 2026-12-21

### Added

- Redesigned menu bar panel with collapsible per-display cards, a compact footer for Settings, version, and Quit, and dynamic height that scrolls once content exceeds the panel limit.
- Redesigned brightness HUD and Settings with shared glass surfaces, slider rows, badges, and icon tiles that follow Reduce Transparency and Increase Contrast.

### Changed

- Menu bar panel uses a borderless Liquid Glass surface with a visible border and rounded window shadow, and all expanded card buttons share the same regular control size.

### Fixed

- Blackout is disabled when no other visible display remains, and the manager refuses the action, so a single-screen Mac cannot black itself out. The built-in display help text and how-to guide explain the requirement.
- Menu bar panel footer stays fully visible in collapsed, expanded, and scrolling states, and the titlebar strip and clipped glass shadow no longer appear behind the panel.

## [0.1.4] - 2026-12-21

### Fixed

- The menu bar icon stays visible and clickable after launch. The restored-window cleanup was closing the status bar window, which left a blank slot and made the app reachable only from Spotlight. The app stays in the menu bar until Quit is chosen from its panel.

## [0.1.3] - 2026-12-21

### Added

- App version shown in the menu bar panel footer.
- Update-available dot on the menu bar icon, driven by Sparkle delegate callbacks, with daily automatic update checks enabled.
- Brightness HUD now updates in real time: state is published before hardware/gamma work, the HUD view is stable per panel, and system brightness changes from keyboard, Control Center, and System Settings are observed via DisplayServices notifications.
- Menu bar panel placement and hit-testing helpers in NitsPlatform with tests.

### Fixed

- Clicking the menu bar icon no longer intermittently fails to open the panel: the global dismiss monitor runs only while the panel is visible, hit-tests synchronously and ignores status item and panel clicks, and the status item symbol uses an explicit symbol configuration so the slot renders and accepts clicks.
- Panel positioning clamps correctly near screen edges.

## [0.1.2] - 2026-12-21

### Fixed

- The built-in display off toggle and menu bar quick action are disabled when no physical external display is attached, with a hint to connect one. Turning an already-off built-in display back on stays available.
- Sparkle signing key rotated for this release; install 0.1.2 manually once if updating from 0.1.0 or 0.1.1. Private key backup saved on the build Mac at `~/.config/nits/sparkle-private-key`.

## [0.1.1] - 2026-12-21

### Added

- Enforced menu-bar-only lifecycle: accessory activation policy, no Dock or Cmd-Tab entry, no window at launch, Settings closes back to the menu bar, and the status item persists for the app lifetime.
- Single-instance guard using a non-blocking exclusive lock plus running-app check: a second launch activates the existing instance and exits without creating UI.
- README notes one-instance behavior and Settings/quit guidance in General settings.

### Changed

- Sparkle signing key rotated for this release; install 0.1.1 manually once if updating from 0.1.0.

## [0.1.0] - 2026-12-21

### Added

- **Resolutions and refresh rates.** Public and hidden CoreGraphics/SkyLight modes per display, mode matching by geometry and nearest refresh rate, and a per-display resolution and refresh picker.
- **HiDPI.** Hidden HiDPI modes exposed and applied without root, plus persistent override generation with a single administrator prompt, soft reconnect, and revert.
- **Brightness.** Built-in and Apple display brightness through DisplayServices, external DDC/CI with channel probing and retries, software gamma dimming to black, overlay fallback, combined slider, blackout and DDC panel-off actions, per-display persistence, and an on-screen HUD.
- **Display memory.** Opt-in remembered mode per display, schema-versioned atomic JSON store, reconnect and wake restore (including hidden HiDPI modes), optional arrangement origin restore, and ambiguity refusal for identical panels.
- **Built-in display off.** Manual toggle and opt-in auto rule using SkyLight display enable, parked-record restore, mirror breaking, sleep and last-display safety guards, restore on quit/unplug/wake, and recovery path.
- **Menu bar UI.** 380x600 Liquid Glass panel with Reduce Transparency and Increase Contrast support, keyboard shortcuts, accessibility labels, Settings sections per display, About links, and an app icon.
- **Display identity.** EDID UUID and display location metadata used to keep persistence keys stable across display engines.
- **Docs and release.** Feature guides under `docs/howto`, troubleshooting and recovery guide, contributing, security, code of conduct, issue templates, release workflow, Sparkle appcast workflow, and release process documentation.
- **Distribution.** Ad-hoc signed and hardened-runtime builds, zip and dmg packaging, SHA256 checksums, GitHub Releases, GitHub Pages appcast, and Sparkle EdDSA signing.

### Known limitations

- Persistent HiDPI override installation requires an administrator password and was validated from generated scripts and unit tests, not automated end-to-end.
- DDC panel power and hardware brightness depend on the monitor and cable; Nits probes VCP 0x10 and falls back to software dimming when a channel does not answer.
- Other tools holding the DDC user client (for example BetterDisplay) can block DDC traffic.
- A virtual-display mirror fallback for panels beyond the WindowServer HiDPI cap is deferred past 1.0.

[Unreleased]: https://github.com/arthurboss/nits/compare/v0.1.4...HEAD
[0.1.4]: https://github.com/arthurboss/nits/releases/tag/v0.1.4
[0.1.3]: https://github.com/arthurboss/nits/releases/tag/v0.1.3
[0.1.2]: https://github.com/arthurboss/nits/releases/tag/v0.1.2
[0.1.1]: https://github.com/arthurboss/nits/releases/tag/v0.1.1
[0.1.0]: https://github.com/arthurboss/nits/releases/tag/v0.1.0
