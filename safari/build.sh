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
bundle_id=${SAFARI_BUNDLE_ID:-com.aminiam.globalspeed.safari}
xcrun "$packager" "$extension" --project-location "$out" \
  --app-name "Global Speed Safari" --bundle-identifier "$bundle_id" \
  --swift --macos-only --no-open --no-prompt --force --copy-resources
project=$(find "$out" -name '*.xcodeproj' -type d -print -quit)
test -n "$project"
# Some packager versions replace the app ID's final component with the app
# name while retaining the requested ID for the extension. Align the app ID
# with the extension's prefix before Xcode validates the embedded binary.
python3 - "$project/project.pbxproj" "$bundle_id" <<'PY'
import pathlib
import re
import sys

project = pathlib.Path(sys.argv[1])
bundle_id = sys.argv[2]
if not re.fullmatch(r'[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+', bundle_id):
    raise SystemExit('Invalid Safari bundle identifier')
text = project.read_text()
pattern = r'(PRODUCT_BUNDLE_IDENTIFIER\s*=\s*)([^;]+)(;)'
identifiers = re.findall(pattern, text)
generated_id = bundle_id.rsplit('.', 1)[0] + '.Global-Speed-Safari'
values = {value.strip(' "') for _, value, _ in identifiers}
if generated_id in values and generated_id + '.Extension' in values:
    def set_bundle_id(match):
        value = match.group(2)
        if value.strip(' "').startswith(generated_id):
            value = value.replace(generated_id, bundle_id, 1)
        return match.group(1) + value + match.group(3)
    text = re.sub(pattern, set_bundle_id, text)
elif not {bundle_id, bundle_id + '.Extension'}.issubset(values):
    raise SystemExit('Unexpected generated bundle identifiers: ' + repr(sorted(values)))
project.write_text(text)
PY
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
