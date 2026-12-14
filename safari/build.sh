#!/usr/bin/env bash
set -euo pipefail
source_dir=$(cd "${1:?upstream checkout required}" && pwd)
mkdir -p "${2:?output directory required}"
out=$(cd "$2" && pwd)
cd "$source_dir"
npm ci
npm run prodFf
extension="$source_dir/buildFf/unpacked"
node --input-type=module - "$extension" <<'JS'
import fs from 'node:fs'
import path from 'node:path'
const dir = process.argv[2]
const manifestPath = path.join(dir, 'manifest.json')
const m = JSON.parse(fs.readFileSync(manifestPath, 'utf8'))
if (m.manifest_version !== 3 || !m.background?.scripts || !m.action?.default_popup || !m.content_scripts?.length) {
  throw new Error('Upstream manifest changed; review Safari adaptation')
}
// Remove Firefox-only metadata; keep upstream permissions, content scripts,
// injection timing, frame coverage, popup and web-accessible resources intact.
delete m.browser_specific_settings
m.background.persistent = false
fs.writeFileSync(manifestPath, JSON.stringify(m, null, 2) + '\n')
JS
packager=safari-web-extension-packager
if ! xcrun --find "$packager" >/dev/null 2>&1; then
  packager=safari-web-extension-converter
fi
xcrun "$packager" "$extension" --project-location "$out" \
  --app-name "Global Speed Safari" --bundle-identifier com.aminiam.globalspeed.safari \
  --macos-only --no-open --no-prompt --force --copy-resources
project=$(find "$out" -name '*.xcodeproj' -type d -print -quit)
test -n "$project"
scheme=$(xcodebuild -list -json -project "$project" | python3 -c 'import json,sys; s=json.load(sys.stdin)["project"]["schemes"]; a=[x for x in s if "extension" not in x.lower()]; assert len(a)==1, s; print(a[0])')
# A local development team may sign the app; CI deliberately builds unsigned.
signing=(CODE_SIGNING_ALLOWED=NO)
if [[ -n "${SAFARI_DEVELOPMENT_TEAM:-}" ]]; then
  signing=(CODE_SIGN_STYLE=Automatic "DEVELOPMENT_TEAM=$SAFARI_DEVELOPMENT_TEAM" -allowProvisioningUpdates)
fi
xcodebuild -project "$project" -scheme "$scheme" -configuration Release \
  -destination 'generic/platform=macOS' CONFIGURATION_BUILD_DIR="$out/products" \
  "${signing[@]}" build
