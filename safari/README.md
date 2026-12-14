# Experimental Safari port

This fork tracks polywock/globalSpeed in the `upstream-master` branch.
The default `master` branch contains the automation. The scheduled workflow
runs daily at 23:17 UTC, and builds the exact mirrored revision on macOS.
The mirror is fast-forward only; a rewritten upstream history fails visibly.

## Safari packaging

The build uses the upstream Firefox build to avoid Chromium-only audio
capture/effects, removes Firefox-specific manifest metadata and configures
a non-persistent background script for Safari. When the public checkout lacks
the upstream locale compiler, the build runs Vite directly and generates the
manifest's localized name and description from the tracked translations.
It retains upstream host
permissions, static content scripts, injection timing, frame coverage,
popup behavior and web-accessible resources. No custom activation policy
is introduced. Safari's own website permission controls apply.

Browser-specific APIs and media behavior still require Safari runtime
testing; a successful Xcode build alone does not establish compatibility.

## Build and sign on macOS

Install Xcode, Node.js 24 and Git. Add your Apple account in Xcode → Settings →
Accounts and choose a development team. From the root of this fork, clone the
mirrored upstream branch to build the same source revision used by CI.

```sh
git clone --single-branch --branch upstream-master https://github.com/AminiamEva/globalSpeed.git upstream
SAFARI_DEVELOPMENT_TEAM=YOUR_TEAM_ID \
SAFARI_BUNDLE_ID=com.example.globalspeed.safari \
  bash safari/build.sh upstream "$PWD/safari-output"

app="$PWD/safari-output/products/Global Speed Safari.app"
codesign --verify --deep --strict --verbose=2 "$app"
open "$app"
```

Use a bundle identifier available to your team. Enable Global Speed in Safari
→ Settings → Extensions and grant access to the sites where you want to use it.
If Xcode reports a signing issue, open the generated `.xcodeproj` in
`safari-output`. In Signing & Capabilities, enable Automatically manage signing
and choose your team for both the app and the extension targets. Build and run
the macOS app scheme.

For local testing without a development certificate, build without
`SAFARI_DEVELOPMENT_TEAM`. In Safari Settings, enable the web developer
features under Advanced, allow unsigned extensions under Developer, then
enable the extension after opening the app. Safari resets this developer
setting on quit. [Apple's instructions for running a Safari web extension](https://developer.apple.com/documentation/safariservices/running-your-safari-web-extension).

Distribution outside the Mac App Store uses a Developer ID Application
certificate and Apple notarization. CI builds an unsigned development package.
[Apple's Safari distribution instructions](https://developer.apple.com/documentation/safariservices/distributing-your-safari-web-extension).

## Automation and releases

Open Actions and enable workflows on the fork if GitHub has disabled them.
Run **Safari upstream sync and build** manually once and inspect the logs.
The scheduled job keeps the mirror branch current and validates packaging.
No successful Safari runtime test is claimed by a packaging build.

The upstream author reserves redistribution rights. [Upstream licensing statement](https://github.com/polywock/globalSpeed/issues/247#issuecomment-1221108622).
Public binary publishing is disabled by default. Only after obtaining
redistribution permission, set repository Actions variable
`SAFARI_REDISTRIBUTION_AUTHORIZED=true` to enable a prerelease for each
successfully built upstream revision, including an unsigned ZIP and SHA-256
checksum. This is not App Store distribution or a signed installer.
