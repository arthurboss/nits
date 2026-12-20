# Contributing to Nits

Thanks for taking the time to improve Nits. This project is small, so a few conventions keep it easy to review and release.

## Before you start

- Open an issue for anything larger than a bug fix or a small documentation change. Describe the problem and the behavior you expect.
- Do not open a public issue for a security problem. Follow [SECURITY.md](SECURITY.md).
- Read the relevant guide in [docs/howto](docs/howto) before changing a display feature. The guides describe the intended behavior and the recovery paths.

## Development setup

Requirements:

- macOS 26 or later
- Xcode 26 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

```sh
brew install xcodegen
git clone https://github.com/arthurboss/nits.git
cd nits
xcodegen generate
open Nits.xcodeproj
```

The generated `Nits.xcodeproj` is ignored by git. Regenerate it after changing `project.yml`.

## Project layout

- `Nits/`: app target. SwiftUI views, the menu bar panel, Settings, and the Sparkle controller.
- `Packages/NitsCore/`: platform-independent logic and unit tests. Keep AppKit and CoreGraphics out of this package so tests run without displays.
- `Packages/NitsPlatform/`: macOS APIs, including private framework shims and display configuration.
- `docs/`: user guides and the release process.
- `.github/workflows/`: CI and release automation.

## Code guidelines

- Use Swift 6 with strict concurrency. Mark UI code `@MainActor` and keep display transactions on a serial queue or actor.
- Put pure logic in `NitsCore` and test it there. Hardware access belongs in `NitsPlatform`.
- Resolve private symbols at runtime with `dlsym` or `dlopen`, check that the symbol exists, and degrade gracefully when it does not. A missing symbol must never crash the app.
- Validate all input that reaches a privileged or system path. Do not construct shell commands from unvalidated display data.
- Prefer small focused files and named values over long inline expressions.
- Comment non-obvious behavior, invariants, and private API quirks. Do not narrate edits in comments.
- Do not add runtime dependencies beyond Sparkle. Sparkle is MIT licensed.

## Tests

Run the unit tests before opening a pull request:

```sh
swift test --package-path Packages/NitsCore
```

Build the app:

```sh
xcodebuild -project Nits.xcodeproj -scheme Nits -configuration Debug build
```

Display behavior is hardware dependent. If your change touches resolution switching, brightness, DDC, HiDPI overrides, display memory, or turning off the built-in display, test it on a real Mac with at least one external display and describe the matrix in the pull request:

- Built-in only, and built-in plus external
- USB-C and HDMI where available
- Unplug and replug, sleep and wake, lid open and closed
- Auto Brightness on and off, Night Shift on and off

Do not include private display serial numbers in issues, pull requests, or screenshots.

## Commits and pull requests

- Use conventional commit messages: `feat:`, `fix:`, `docs:`, `ci:`, `chore:`, `refactor:`, `test:`.
- Keep each pull request focused on one change. Split unrelated cleanup into separate pull requests.
- Fill in the pull request template. Explain the problem, the approach, and how you tested it.
- Link the issue the change addresses when there is one.

## Documentation

- Use plain prose and short sections. Put user-facing steps in `docs/howto`.
- Use fenced code blocks with a language where possible.
- Keep commands copyable. Prefer absolute paths when a command touches a system directory.
- Avoid em dashes; use a colon, a comma, or a hyphen instead.
- Do not add screenshots with personal information. See [docs/images](docs/images/README.md) for the shot list.

## Licensing

Nits is MIT licensed. By contributing, you agree that your contribution is licensed under the same terms.

Do not copy code from GPL or AGPL projects. When adapting MIT-licensed code, keep the original copyright notice and add a short note naming the source project and file. The acknowledgements in the README list the projects that informed Nits.
