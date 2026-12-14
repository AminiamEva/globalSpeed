# Experimental Safari port

This fork tracks polywock/globalSpeed in the `upstream-master` branch.
The default `master` branch contains the automation. The scheduled workflow
runs daily at 23:17 UTC, and builds the exact mirrored revision on macOS.
The mirror is fast-forward only; a rewritten upstream history fails visibly.

## Safari packaging

The build uses the upstream Firefox build to avoid Chromium-only audio
capture/effects, removes Firefox-specific manifest metadata and configures
a non-persistent background script for Safari. It retains upstream host
permissions, static content scripts, injection timing, frame coverage,
popup behavior and web-accessible resources. No custom activation policy
is introduced. Safari's own website permission controls apply.

Browser-specific APIs and media behavior still require Safari runtime
testing; a successful Xcode build alone does not establish compatibility.

## Build locally

Requires macOS, Xcode, Node.js 24 and Git. From this repository:

```sh
git clone https://github.com/polywock/globalSpeed.git upstream
bash safari/build.sh upstream "$PWD/safari-output"
```

To request development signing with your own Xcode team, set
`SAFARI_DEVELOPMENT_TEAM` to your team ID before running the build. Otherwise
open the generated Xcode project, select a signing team and build/run it.
The CI output is unsigned and not notarized.

## Automation and releases

Open Actions and enable workflows on the fork if GitHub has disabled them.
Run **Safari upstream sync and build** manually once and inspect the logs.
The scheduled job keeps the mirror branch current and validates packaging.
No successful Safari runtime test is claimed by a packaging build.

The upstream repository currently has no explicit redistribution license.
Public binary publishing is disabled by default. Only after obtaining
redistribution permission, set repository Actions variable
`SAFARI_REDISTRIBUTION_AUTHORIZED=true` to enable a prerelease for each
successfully built upstream revision, including an unsigned ZIP and SHA-256
checksum. This is not App Store distribution or a signed installer.
