import { accessSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'

const extension = process.argv[2]
const manifestPath = join(extension, 'manifest.json')
const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'))
if (manifest.manifest_version !== 3 || !manifest.background?.scripts?.length ||
    !manifest.action?.default_popup || !manifest.content_scripts?.length || !manifest.default_locale) {
  throw new Error('Upstream manifest changed; review Safari adaptation')
}

// The extension UI loads upstream's locales/ files directly. Safari also needs
// WebExtension messages for the localized name and description in the manifest.
const defaultMessages = join(extension, '_locales', manifest.default_locale, 'messages.json')
if (!existsSync(defaultMessages)) {
  const localeDir = join(extension, 'locales')
  const defaults = JSON.parse(readFileSync(join(localeDir, `${manifest.default_locale}.json`), 'utf8'))
  for (const file of readdirSync(localeDir).filter((name) => name.endsWith('.json'))) {
    const locale = JSON.parse(readFileSync(join(localeDir, file), 'utf8'))
    const messages = {}
    for (const key of ['appName', 'appDesc']) {
      const message = locale[`:${key}`] ?? defaults[`:${key}`]
      if (typeof message !== 'string' || !message.trim()) {
        throw new Error(`Missing ${key} in ${file} and the default locale`)
      }
      messages[key] = { message }
    }
    const target = join(extension, '_locales', file.slice(0, -5), 'messages.json')
    mkdirSync(dirname(target), { recursive: true })
    writeFileSync(target, JSON.stringify(messages, null, 2) + '\n')
  }
}

accessSync(defaultMessages)
accessSync(join(extension, manifest.action.default_popup))
for (const script of [...manifest.background.scripts, ...manifest.content_scripts.flatMap(({ js = [] }) => js)]) {
  accessSync(join(extension, script))
}

delete manifest.browser_specific_settings
manifest.background.persistent = false
writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + '\n')
