// Fails the build when the shipped game grows past its loading budget.
// The game streams content in stages (see src/game/manifest.ts), so the budget that matters for
// "time to title" is the BOOT payload: code + fonts + critical loading art + the `boot` bundle.
// Stage bundles, background prefetch and music are budgeted separately as streamed content.
// JS/CSS/HTML are measured gzipped (what the CDN sends); media is measured as-is.
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { gzipSync } from 'node:zlib'

const MB = 1024 * 1024
const BUDGET = { js: 2.0 * MB, fonts: 2.2 * MB, boot: 9.0 * MB, streamed: 30 * MB }
const walk = dir => readdirSync(dir).flatMap(name => {
  const p = join(dir, name)
  return statSync(p).isDirectory() ? walk(p) : [p]
})
const wire = path => {
  const raw = readFileSync(path)
  return /\.(js|css|html|json|svg)$/.test(path) ? gzipSync(raw).length : raw.length
}
const files = walk('dist').map(path => ({ path, wire: wire(path) }))
const sum = pred => files.filter(pred).reduce((n, f) => n + f.wire, 0)
const js = sum(f => f.path.endsWith('.js'))
const css = sum(f => f.path.endsWith('.css'))
const html = sum(f => f.path.endsWith('.html'))
const fonts = sum(f => f.path.endsWith('.woff2'))

// Boot bundle entries come straight from the runtime manifest (Node strips the TS types).
const { MANIFEST } = await import('../src/game/manifest.ts')
const bootUrls = new Set(MANIFEST.boot.map(e => e.url))
for (const critical of ['assets/ui/loading_bg.webp', 'assets/ui/loading_bg_tiny.webp', 'favicon.png']) bootUrls.add(critical)
let bootMedia = 0
for (const url of bootUrls) {
  const p = join('dist', url)
  if (existsSync(p)) bootMedia += statSync(p).size
  else console.warn(`boot asset missing from dist: ${url}`)
}
const boot = js + css + html + fonts + bootMedia
const total = sum(f => !f.path.endsWith('.txt'))
const streamed = total - boot

const mb = n => `${(n / MB).toFixed(2)} MB`
console.log(`bundle: js ${mb(js)} (gzip) / fonts ${mb(fonts)} / boot payload ${mb(boot)} / streamed later ${mb(streamed)} / total ${mb(total)}`)
const over = Object.entries({ js, fonts, boot, streamed }).filter(([k, v]) => v > BUDGET[k])
if (over.length) {
  for (const [k, v] of over) console.error(`over budget: ${k} ${mb(v)} > ${mb(BUDGET[k])}`)
  process.exit(1)
}
