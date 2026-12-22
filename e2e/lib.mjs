import { chromium } from 'playwright-core'
import { readdirSync } from 'node:fs'
import { join } from 'node:path'

export const API_PORT = process.env.E2E_API_PORT || 3777
export const WEB_PORT = process.env.E2E_WEB_PORT || 8099
export const KEY = process.env.E2E_KEY || 'e2e-key'
export const B = `http://localhost:${API_PORT}/api`
export const H = { 'content-type': 'application/json', authorization: `Bearer ${KEY}` }

// CHROME=/path/to/chrome, else the newest Playwright-downloaded Chromium.
function chromePath() {
  if (process.env.CHROME) return process.env.CHROME
  const root = join(process.env.HOME, '.cache/ms-playwright')
  const dir = readdirSync(root).filter(d => /^chromium-\d+$/.test(d)).sort((a, b) => b.slice(9) - a.slice(9))[0]
  if (!dir) throw new Error('No Chromium found. Run: npx playwright-core install chromium  (or set CHROME)')
  return join(root, dir, 'chrome-linux64/chrome')
}
export const api = (p, m = 'GET', b) => fetch(B + p, { method: m, headers: H, body: b && JSON.stringify(b) }).then(r => r.json())
export const today = (() => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}` })()
export async function open(url = `http://localhost:${WEB_PORT}`) {
  const browser = await chromium.launch({ executablePath: chromePath(), args: ['--no-sandbox', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] })
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 })
  await ctx.grantPermissions(['clipboard-read', 'clipboard-write'], { origin: `http://localhost:${WEB_PORT}` })
  const page = await ctx.newPage()
  const errors = []
  page.on('pageerror', e => errors.push(e.message.slice(0, 300)))
  page.on('console', m => m.type() === 'error' && errors.push(m.text().slice(0, 300)))
  await page.goto(url)
  await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 30000 })
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder').click())
  await page.waitForSelector('flt-semantics', { timeout: 15000 })
  await page.waitForTimeout(1500)
  return { browser, page, errors }
}
