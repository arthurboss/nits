# Nits

A free, open-source display utility for macOS: custom resolutions and refresh rates, per-display brightness down to black, HiDPI, remembered display settings, and turning off the built-in display with the lid open.

## Status

Early development (Phase 0: app shell, display enumeration, identity model, launch at login). Features land in phases; see the project plan.

## Requirements

- macOS 26 or later
- Apple Silicon (Intel is not supported for display disconnect)
- Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) to build

## Build

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project Nits.xcodeproj -scheme Nits -configuration Debug build
```

Run unit tests:

```sh
swift test --package-path Packages/NitsCore
```

## License

MIT. See [LICENSE](LICENSE).
