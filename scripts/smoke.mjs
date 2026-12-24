// Smoke test: boots the title, starts a hunt, opens the enemy library, and fails on page errors.
// Usage: pnpm smoke [baseUrl]   (defaults to http://127.0.0.1:3000/)
import { chromium } from 'playwright'
import { existsSync } from 'node:fs'

const base = process.argv[2] ?? 'http://127.0.0.1:3000/'
const executablePath = ['/usr/bin/chromium', '/usr/bin/chromium-browser'].find(p => existsSync(p))
const browser = await chromium.launch({
  executablePath,
  args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
})
const errors = []
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } })
page.on('pageerror', e => errors.push(`pageerror: ${e.message}`))
page.on('console', m => m.type() === 'error' && errors.push(`console: ${m.text()}`))
const fail = msg => {
  console.error(`SMOKE FAIL: ${msg}`)
  if (errors.length) console.error(errors.join('\n'))
  process.exit(1)
}
try {
  await page.goto(base)
  await page.waitForSelector('[data-a="start"]', { state: 'visible', timeout: 30000 })
  await page.click('[data-a="start"]')
  await page.waitForTimeout(2500)
  const hud = await page.locator('.hud').first().isVisible().catch(() => false)
  if (!hud) fail('HUD did not appear after starting the hunt')
  await page.goto(new URL('enemies/', base).href)
  await page.waitForSelector('.lib-item', { timeout: 30000 })
  await page.click('[data-m="ashwing"]')
  await page.click('[data-tab="compare"]')
  await page.waitForSelector('.ctable', { timeout: 10000 })
  await page.waitForTimeout(800)
} catch (e) {
  fail(String(e))
}
await browser.close()
if (errors.length) fail('errors were logged')
console.log('SMOKE OK: title, hunt start, and enemy library all ran without errors')
