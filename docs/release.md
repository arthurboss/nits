# Release process

Nits ships ad-hoc signed builds from GitHub Releases and updates them with Sparkle. No Apple Developer account, notarization, or paid service is involved. This document covers the one-time setup and the steps for each release.

## How a release works

A maintainer pushes a tag such as `v1.0.0`. The Release workflow in `.github/workflows/release.yml` then:

1. Checks out the tag, validates the tag format, and derives the marketing version from it.
2. Runs the `NitsCore` unit tests.
3. Generates the Xcode project and archives a Release build with ad-hoc signing and hardened runtime enabled.
4. Re-signs the app with a stable designated requirement and verifies the code signature.
5. Packages `Nits-<version>.zip` and `Nits-<version>.dmg` and writes `SHA256SUMS.txt`.
6. Creates or updates the GitHub Release and uploads the three files.
7. If the Sparkle signing key is configured, downloads the Sparkle tools, adds the zip to the `updates/` directory on the `gh-pages` branch, regenerates `appcast.xml`, and pushes the branch.

GitHub Pages serves `appcast.xml` at:

```text
https://arthurboss.github.io/nits/appcast.xml
```

That URL is already set as `SUFeedURL` in `Nits/Resources/Info.plist`. The appcast points at archives under `https://arthurboss.github.io/nits/updates/`.

The GitHub Release assets are for manual downloads. The Pages copies are what Sparkle uses.

## One-time setup

### 1. Sparkle signing key

Sparkle verifies every update with an EdDSA signature. Generate one key pair for Nits and keep the private key out of the repository.

Download the Sparkle tools for the version referenced by the appcast step. The workflow pins `2.7.0`.

```sh
curl --fail --location \
  "https://github.com/sparkle-project/Sparkle/releases/download/2.7.0/Sparkle-2.7.0.tar.xz" \
  --output Sparkle-2.7.0.tar.xz
mkdir -p sparkle-tools
tar -xJf Sparkle-2.7.0.tar.xz -C sparkle-tools
```

Generate the key pair. The private key is stored in your login keychain and the command prints the public key:

```sh
sparkle-tools/bin/generate_keys
```

Add the printed public key to `Nits/Resources/Info.plist` as the value of `SUPublicEDKey`. The key is a base64 string. Commit that change. Without it, the updater stays disabled.

The public key must match the private key used by the workflow. Sparkle refuses to attach an EdDSA signature when the key in the app does not match, and the workflow fails at the appcast step with an explicit error. This check is intentional: an unsigned appcast would be ignored by every installed copy of Nits.

Export the private key so it can be stored as a repository secret:

```sh
sparkle-tools/bin/generate_keys -x sparkle-private-key
```

Treat the exported file as a secret. Delete it after it is stored.

### 2. Repository secret

In the repository, open Settings, then Secrets and variables, then Actions, and create a repository secret named:

```text
SPARKLE_PRIVATE_KEY
```

Paste the entire contents of `sparkle-private-key`. The workflow passes it to `generate_appcast` on standard input, so it is never written to disk.

If the secret is missing, the build still produces a release, but the appcast job is skipped with a warning. Existing users will not see the new version until an appcast is published.

### 3. GitHub Pages

The first release creates an orphan `gh-pages` branch. After that:

1. Open Settings, then Pages.
2. Set Source to "Deploy from a branch".
3. Choose the `gh-pages` branch and the `/ (root)` folder.
4. Save.

Alternatively, create the branch before the first release with an empty commit, then enable Pages. A root `.nojekyll` file is written by the workflow so Jekyll does not process the appcast.

### 4. Actions permissions

Open Settings, then Actions, then General. Ensure workflows can write to the repository, either through the default `GITHUB_TOKEN` permissions or the `contents: write` permission already declared in the workflow. If an organization policy restricts write tokens, the release and appcast steps will fail without that permission.

## Cutting a release

1. Make sure CI is green on `main`.
2. Update `CHANGELOG.md`: move entries from `Unreleased` into the new version and add the date.
3. Commit the changelog.
4. Create and push an annotated tag:

   ```sh
   git tag -a v0.2.0 -m "Nits 0.2.0"
   git push origin v0.2.0
   ```

5. The Release workflow starts automatically. The tag must look like `vMAJOR.MINOR.PATCH`. The workflow overrides `MARKETING_VERSION` with the tag value and uses the GitHub run number as the build number, so `project.yml` does not need a version bump for a release.
6. Watch the workflow. When it finishes, verify:
   - The GitHub Release contains `Nits-<version>.zip`, `Nits-<version>.dmg`, and `SHA256SUMS.txt`.
   - `codesign -d --verbose=4 Nits.app` shows a `runtime` flag, confirming hardened runtime.
   - `https://arthurboss.github.io/nits/appcast.xml` lists the new version with a `sparkle:edSignature`.
   - The `updates/` directory on `gh-pages` contains the new zip.
7. Test an update from the previous version by launching it and running Check for Updates.

To release an existing tag through the UI, run the Release workflow manually and enter the tag. Manual runs still require the tag to exist on the remote.

## Version rules

- `CFBundleShortVersionString` is the tag without the `v`.
- `CFBundleVersion` is the GitHub run number. It increases on every run, including manual reruns, so Sparkle always sees a newer build.
- Tags are immutable. If a release is broken, publish a new patch version. Do not move a tag that has been published, because installed apps may already have seen it.

## What the workflow does with the appcast

The `gh-pages` branch holds:

```text
appcast.xml
.nojekyll
updates/
  Nits-<version>.zip
  ...
  old_updates/
```

Each run copies the new zip into `updates/` and regenerates the feed over everything there. Sparkle keeps the newest versions in the feed per branch point and moves older archives into `old_updates/`. `--auto-prune-update-files` removes archive files there after two weeks. The feed itself is committed at the repository root of the branch.

The download prefix is derived from the repository owner and name, so the same workflow works on a fork as long as Pages is enabled there. A fork must also change `SUFeedURL` and `SUPublicEDKey` in `Nits/Resources/Info.plist`, because the app cannot receive updates from a feed it does not point at.

## Manual fallback

If the workflow cannot run, the same artifacts can be produced locally. The commands mirror the workflow:

```sh
xcodegen generate
xcodebuild \
  -project Nits.xcodeproj \
  -scheme Nits \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath build/Nits.xcarchive \
  MARKETING_VERSION=0.2.0 \
  CURRENT_PROJECT_VERSION=1 \
  CODE_SIGN_IDENTITY=- \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGNING_REQUIRED=YES \
  CODE_SIGNING_ALLOWED=YES \
  ENABLE_HARDENED_RUNTIME=YES \
  archive
scripts/sign-app.sh build/Nits.xcarchive/Products/Applications/Nits.app
codesign --verify --deep --strict build/Nits.xcarchive/Products/Applications/Nits.app
ditto -c -k --sequesterRsrc --keepParent \
  build/Nits.xcarchive/Products/Applications/Nits.app \
  build/Nits-0.2.0.zip
```

Generate the appcast with the Sparkle tools. The archives directory must contain only the zip files that should appear in the feed:

```sh
mkdir -p build/updates
cp build/Nits-0.2.0.zip build/updates/
printf '%s\n' "$SPARKLE_PRIVATE_KEY" | \
  sparkle-tools/bin/generate_appcast \
    --ed-key-file - \
    --download-url-prefix "https://arthurboss.github.io/nits/updates/" \
    build/updates
```

Then commit `appcast.xml` and the zip to `gh-pages` and push. Upload the GitHub Release assets with `gh release create`.

## Key rotation and loss

If the private key is lost, existing installations will reject updates signed with a new key. Generate a new pair, update `SUPublicEDKey`, and ask users to install that release manually once. After they do, automatic updates work again.

If the key is exposed, rotate it immediately and publish a manual download. Do not reuse the old key.

Never commit the private key, paste it into an issue, or include it in build logs. The workflow reads it from the repository secret and passes it on standard input.

## Gatekeeper and signing notes

- Releases are ad-hoc signed with `CODE_SIGN_IDENTITY=-` and hardened runtime enabled. There is no Developer ID and no notarization.
- Users confirm the first launch through System Settings, Privacy & Security, Open Anyway, or remove the quarantine attribute with `xattr -dr com.apple.quarantine`.
- Publishing SHA256 checksums lets users verify a manual download. They do not replace the Sparkle signature.
- Do not enable App Sandbox. Nits needs to load private frameworks and write a system display override. The entitlements file contains only the `disable-library-validation` entitlement.
- Builds are re-signed after archiving with `scripts/sign-app.sh`, which sets an identifier-only designated requirement (`designated => identifier "com.arthurboss.nits"`) and keeps hardened runtime and the entitlements. Without this step each ad-hoc build carries a requirement made of its own code hashes, so every update changes the app's TCC identity and macOS asks for Accessibility permission again. The stable requirement keeps the grant across updates.
- The identifier-only requirement is weaker than a code-hash requirement: any ad-hoc signed app with that bundle identifier matches it. That is the accepted tradeoff for keeping permissions across ad-hoc updates. Each user grants Accessibility once on the first build that carries the stable requirement.
