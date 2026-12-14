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
delete m.browser_specific_settings
delete m.host_permissions
delete m.optional_permissions
delete m.content_scripts
m.permissions = [...new Set(['storage', 'scripting', 'activeTab', 'contextMenus', 'webNavigation'])]
// The Firefox build omits Chromium-only audio capture and offscreen APIs.
m.background.persistent = false
m.web_accessible_resources = (m.web_accessible_resources || []).filter(r => !r.resources.includes('main.js'))
fs.writeFileSync(manifestPath, JSON.stringify(m, null, 2) + '\n')
for (const file of ['main.js','isolated.js','background.js']) {
  if (!fs.existsSync(path.join(dir, file))) throw new Error('Missing ' + file)
}
const popupPath = path.join(dir, m.action.default_popup)
const html = fs.readFileSync(popupPath, 'utf8')
const scripts = [...html.matchAll(/<script\b(?=[^>]*\btype="module")(?=[^>]*\bsrc="([^"]+)")[^>]*><\/script>/g)]
if (scripts.length !== 1) throw new Error('Unexpected popup entry; review Safari adaptation')
const [tag, src] = scripts[0]
const entry = new URL(src, 'https://extension.invalid/' + m.action.default_popup)
if (entry.origin !== 'https://extension.invalid') throw new Error('External popup entry')
const importPath = './' + entry.pathname.replace(/^\//, '')
fs.writeFileSync(popupPath, html.replace(tag, '<script type="module" src="./safari-popup.js"></script>'))
fs.writeFileSync(path.join(dir, 'safari-popup.js'), `
// Activate only the current tab on an explicit toolbar popup invocation.
try {
  const [tab] = await chrome.tabs.query({active: true, currentWindow: true});
  if (tab?.id != null && /^https?:/.test(tab.url || '')) {
    const target = {tabId: tab.id, allFrames: true};
    await chrome.scripting.executeScript({target, files: ['main.js'], world: 'MAIN'});
    await chrome.scripting.executeScript({target, files: ['isolated.js'], world: 'ISOLATED'});
  }
} catch (error) {
  console.warn('Safari activation failed:', error);
}
await import(${JSON.stringify(importPath)});
`)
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
