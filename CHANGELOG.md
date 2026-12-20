# Changelog

All notable changes to Nits are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Feature guides under `docs/howto` for resolutions, brightness, HiDPI, display memory, and turning off the built-in display.
- Troubleshooting and recovery guide, including the HiDPI override recovery path.
- Contributing, security, and code of conduct documents.
- Issue templates and a pull request template.
- Release workflow for tagged builds, packaging, checksums, GitHub Releases, and the Sparkle appcast.
- Release process documentation.

## [0.1.0] - 2026-12-20

### Added

- Menu bar app shell with a display panel and Settings scene.
- Display enumeration and identity model.
- `NitsCore` package with display identity and mode descriptors, plus unit tests.
- `NitsPlatform` package with display APIs, configuration monitoring, and launch at login.
- XcodeGen project, CI workflow, ad-hoc signing configuration, and Sparkle skeleton.
- MIT license and initial README.

[Unreleased]: https://github.com/arthurboss/nits/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/arthurboss/nits/releases/tag/v0.1.0
