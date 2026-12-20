# Security policy

## Supported versions

Nits is pre-1.0. Security fixes are made on `main` and included in the next release. Only the latest release is supported.

| Version | Supported |
| --- | --- |
| Latest release | Yes |
| Older releases | No |

## Reporting a vulnerability

Do not open a public issue for a security problem.

Use the repository's private vulnerability reporting:

1. Open https://github.com/arthurboss/nits/security/advisories.
2. Click **Report a vulnerability**.
3. Describe the issue with enough detail to reproduce it.

If private reporting is unavailable, open a minimal public issue asking the maintainer to contact you, without disclosing the vulnerability.

Please include:

- The Nits version and build, from the About window or the release tag.
- The macOS version and Mac model.
- The feature involved: display mode changes, brightness, DDC, HiDPI override writing, display memory, or display disconnect.
- Steps to reproduce and the observed impact.
- Whether the issue requires local access, an administrator password, a malicious display, a downloaded release, or another precondition.

Reports are acknowledged on a best-effort basis. This is a volunteer project, and there is no bug bounty.

## Scope

In scope:

- The app, its helper code, and its update mechanism.
- The privileged HiDPI override write path, including input validation and the files it creates.
- The Sparkle update channel, appcast handling, and signature verification.
- Handling of display data that comes from external hardware.

Out of scope:

- Vulnerabilities in macOS, private frameworks, or Apple display services that Nits cannot fix. Report those to Apple.
- Attacks that require an already compromised Mac or administrator access.
- Denial of service caused by physically unplugging displays during a configuration transaction.
- Issues in third-party dependencies that are already fixed upstream. Open a pull request for the dependency update.

## Security model

Nits is intentionally small and local:

- No sandbox, because it must load private frameworks and write a system display override.
- No privileged daemon and no background root process.
- One administrator prompt, only when the user installs a persistent HiDPI override.
- No telemetry, analytics, or accounts.
- Network access only for the Sparkle update check.
- Ad-hoc signed releases, verified by SHA256 checksums for manual downloads and EdDSA signatures for automatic updates.

A malicious display can send arbitrary DDC and EDID data. Nits treats that data as untrusted input and validates it before using it in a file path or a privileged command. If you find a path where that is not true, it is a security issue and should be reported privately.

## Release verification

For a manual download:

```sh
shasum -a 256 -c SHA256SUMS.txt
```

Automatic updates are verified by Sparkle against the public key embedded in the app. A release without a valid signature is rejected by the updater.
