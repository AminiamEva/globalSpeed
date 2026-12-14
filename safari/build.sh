#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source_dir=$(cd "${1:?upstream checkout required}" && pwd)
mkdir -p "${2:?output directory required}"
out=$(cd "$2" && pwd)
cd "$source_dir"
npm ci
# The public checkout does not include the locale compiler used by prodFf.
if [[ -f tools/localeTools/index.cjs ]]; then
  npm run prodFf
else
  FIREFOX=true NODE_ENV=production node tools/viteBuild.js
fi
extension="$source_dir/buildFf/unpacked"
node "$script_dir/prepare-extension.mjs" "$extension"
packager=safari-web-extension-packager
if ! xcrun --find "$packager" >/dev/null 2>&1; then
  packager=safari-web-extension-converter
fi
xcrun "$packager" "$extension" --project-location "$out" \
  --app-name "Global Speed Safari" --bundle-identifier "${SAFARI_BUNDLE_ID:-com.aminiam.globalspeed.safari}" \
  --swift --macos-only --no-open --no-prompt --force --copy-resources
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

app="$out/products/Global Speed Safari.app"
appex=$(find "$app/Contents/PlugIns" -maxdepth 1 -type d -name '*.appex' -print -quit)
test -n "$appex"
manifest=$(find "$appex/Contents/Resources" -type f -name manifest.json -print -quit)
test -n "$manifest"
resources=$(dirname "$manifest")
default_locale=$(node -p 'require(process.argv[1]).default_locale' "$manifest")
test -s "$resources/_locales/$default_locale/messages.json"
test -s "$resources/locales/$default_locale.json"
printf 'Verified embedded Safari extension in %s\n' "$app"
