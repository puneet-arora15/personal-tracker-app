import { open, api, today, API_PORT, KEY } from './lib.mjs'
import assert from 'node:assert/strict'
import { execSync, spawn } from 'node:child_process'
import { mkdirSync } from 'node:fs'
const S = process.env.E2E_OUT || 'e2e/out'
mkdirSync(S, { recursive: true })
const restartBackend = process.env.E2E_RESTART_BACKEND // script that starts the backend again
const { browser, page, errors } = await open()
page.setDefaultTimeout(7000)
const results = []
async function step(name, fn) {
  try { await fn(); results.push(['PASS', name]) }
  catch (e) { results.push(['FAIL', name + ' — ' + e.message.split('\n')[0].slice(0, 220)]); await page.screenshot({ path: `${S}/fail-${results.length}.png` }) }
}
const nav = n => page.getByRole('tab', { name: n }).click().then(() => page.waitForTimeout(1200))
// Flutter swaps its hidden <input> when focus moves; give it a moment before typing.
const typeInto = async (loc, text) => { await loc.click(); await page.waitForTimeout(350); await page.keyboard.press('Control+A'); await page.keyboard.type(text); await page.waitForTimeout(200) }
const shot = n => page.screenshot({ path: `${S}/${n}.png` })
const checkbox = name => page.getByRole('checkbox', { name })
const scrollTop = async () => { await page.mouse.move(200, 400); await page.mouse.wheel(0, -8000); await page.waitForTimeout(500) }

// ── Today ─────────────────────────────────────────────────────────────────
await step('today: week strip and progress render', async () => {
  await scrollTop()
  assert.ok(await page.getByRole('button', { name: 'TUE 22' }).isVisible())
  await shot('01-today-top')
})

await step('tick an item: UI updates and the server has it', async () => {
  const box = checkbox('Green beans — boil 5 min')
  await box.scrollIntoViewIfNeeded()
  assert.equal(await box.getAttribute('aria-checked'), 'false')
  await box.click(); await page.waitForTimeout(800)
  assert.equal(await box.getAttribute('aria-checked'), 'true')
  const checks = await api(`/checks?date=${today}`)
  assert.ok(Object.values(checks).length > 0)
})

await step('untick it again', async () => {
  const box = checkbox('Green beans — boil 5 min')
  await box.click(); await page.waitForTimeout(800)
  assert.equal(await box.getAttribute('aria-checked'), 'false')
})

await step('gym: open exercise, input is capped, confirm saves + PR + rest timer', async () => {
  const ex = page.getByRole('button', { name: 'Chest Converging Press' })
  await ex.scrollIntoViewIfNeeded(); await ex.click(); await page.waitForTimeout(600)
  const reps = page.getByRole('textbox', { name: 'Reps set 1' }), weight = page.getByRole('textbox', { name: 'Weight set 1' })
  await typeInto(reps, '1234')
  assert.equal(await reps.inputValue(), '12')
  await typeInto(weight, '38.756')
  assert.equal(await weight.inputValue(), '38.75')
  await shot('02-gym-expanded')
  await page.getByRole('button', { name: /^CONFIRM SET 1|SET 1 DONE/ }).click(); await page.waitForTimeout(1200)
  assert.ok(await page.getByRole('button', { name: '✓ SET 1 DONE' }).isVisible())
  const g = await api(`/gym?date=${today}`)
  assert.deepEqual([g.sets.cp_0.reps, g.sets.cp_0.weight, g.sets.cp_0.done, g.sets.cp_0.isPR], [12, 38.75, true, true])
  await shot('03-gym-set-done')
})

await step('gym: edit reps and blur saves without confirming', async () => {
  const reps = page.getByRole('textbox', { name: 'Reps set 2' })
  await typeInto(reps, '11')
  await page.keyboard.press('Tab'); await page.waitForTimeout(900)
  const g = await api(`/gym?date=${today}`)
  assert.equal(g.sets.cp_1.reps, 11); assert.equal(g.sets.cp_1.done, false)
})

await step('gym: un-confirm a set', async () => {
  await page.getByRole('button', { name: '✓ SET 1 DONE' }).click(); await page.waitForTimeout(1000)
  assert.equal((await api(`/gym?date=${today}`)).sets.cp_0.done, false)
})

await step('weigh-in saves; out of range snaps back', async () => {
  await scrollTop()
  const w = page.getByRole('textbox', { name: 'Weight in kg' })
  await typeInto(w, '81.5'); await page.keyboard.press('Enter'); await page.waitForTimeout(1000)
  assert.equal((await api(`/weight?date=${today}`)).weight, 81.5)
  await typeInto(w, '999'); await page.keyboard.press('Enter'); await page.waitForTimeout(700)
  assert.equal(await w.inputValue(), '81.5')
  assert.equal((await api(`/weight?date=${today}`)).weight, 81.5)
  await shot('04-weight')
})

await step('week navigation: next week, pick a day, back to today', async () => {
  await page.getByRole('button', { name: 'Next week' }).click(); await page.waitForTimeout(1500)
  assert.ok(await page.getByRole('button', { name: 'MON 28' }).isVisible())
  assert.ok(await page.getByRole('button', { name: 'TODAY' }).isVisible())
  await page.getByRole('button', { name: 'WED 30' }).click(); await page.waitForTimeout(1500)
  assert.ok(await page.getByText('WEDNESDAY').first().isVisible())
  await shot('05-next-week')
  await page.getByRole('button', { name: 'TODAY' }).click(); await page.waitForTimeout(1500)
  assert.ok(await page.getByText('TUESDAY').first().isVisible())
})

await step('previous day shows its logged ticks', async () => {
  await page.getByRole('button', { name: 'MON 21' }).click(); await page.waitForTimeout(1500)
  assert.ok(await page.getByText('MONDAY').first().isVisible())
  const n = await page.getByRole('checkbox').evaluateAll(els => els.filter(e => e.getAttribute('aria-checked') === 'true').length)
  assert.ok(n > 0, 'expected seeded ticks on Monday')
  await page.getByRole('button', { name: 'TUE 22' }).click(); await page.waitForTimeout(1200)
})

// ── Stats ─────────────────────────────────────────────────────────────────
await step('stats: sections render and range switches', async () => {
  await nav('Stats')
  const has = t => page.locator('flt-semantics', { hasText: t }).count().then(n => n > 0)
  for (const t of ['MOMENTUM', 'STRENGTH']) assert.ok(await has(t), t)
  await shot('06-stats')
  // The list is lazy: scroll in steps until each lower section appears.
  await page.mouse.move(200, 400)
  for (const t of ['CONSISTENCY', 'HYDRATION', 'WEIGHT']) {
    for (let i = 0; i < 12 && !(await has(t)); i++) { await page.mouse.wheel(0, 500); await page.waitForTimeout(250) }
    assert.ok(await has(t), t + ' never appeared')
    await shot('06-stats-' + t.toLowerCase())
  }
  await page.mouse.wheel(0, -9000)
  await page.getByRole('checkbox', { name: '30D' }).click(); await page.waitForTimeout(1500)
  assert.ok((await page.locator('flt-semantics', { hasText: 'MOMENTUM' }).count()) > 0)
})

// ── Chat ──────────────────────────────────────────────────────────────────
await step('chat: server error is shown, not swallowed', async () => {
  await nav('Chat')
  const box = page.getByRole('textbox').last()
  await typeInto(box, 'call plumber friday'); await page.keyboard.press('Enter'); await page.waitForTimeout(1500)
  assert.ok((await page.locator('flt-semantics', { hasText: 'ANTHROPIC_API_KEY not set' }).count()) > 0)
  await shot('07-chat')
})

// ── To-do ─────────────────────────────────────────────────────────────────
await step('todo: list, overdue flag', async () => {
  await nav('To-do')
  assert.match(await checkbox(/Call plumber/).getAttribute('aria-label'), /Overdue · 2026-12-18/)
  assert.ok(await checkbox(/Renew car insurance/).isVisible())
  await shot('08-todos')
})

await step('todo: add via dialog', async () => {
  await page.getByRole('button', { name: /^Add|^New/ }).first().click().catch(async () => { await page.locator('flt-semantics[role=button]').last().click() })
  await page.waitForTimeout(800)
  await page.getByRole('textbox').last().click(); await page.waitForTimeout(350); await page.keyboard.type('Buy milk'); await page.waitForTimeout(300)
  await page.getByRole('button', { name: 'Save' }).click(); await page.waitForTimeout(1200)
  const todos = await api('/todos?status=all')
  assert.ok(todos.some(t => t.title === 'Buy milk'))
})

await step('todo: complete moves it to Done', async () => {
  await checkbox(/Buy milk/).click(); await page.waitForTimeout(1000)
  assert.equal((await api('/todos?status=done')).filter(t => t.title === 'Buy milk').length, 1)
  await page.getByRole('button', { name: 'Done' }).click(); await page.waitForTimeout(600)
  assert.ok(await checkbox(/Buy milk/).isVisible())
  await shot('09-todos-done')
  await page.getByRole('button', { name: 'Open' }).click()
})

// ── More ──────────────────────────────────────────────────────────────────
await step('log: entries, tabs, copy to clipboard', async () => {
  await nav('More')
  await page.getByRole('button', { name: /Activity log/ }).click(); await page.waitForTimeout(1500)
  assert.ok((await page.locator('flt-semantics', { hasText: 'COPY ALL' }).count()) > 0)
  await shot('10-log')
  await page.getByRole('button', { name: 'COPY ALL' }).click(); await page.waitForTimeout(800)
  const clip = await page.evaluate(() => navigator.clipboard.readText())
  assert.match(clip, / \| (MON|TUE) \| (gym|pr|meal|task|supp|water) \| /)
  await page.getByRole('checkbox', { name: 'GYM' }).click(); await page.waitForTimeout(800)
  await shot('10b-log-gym')
  assert.equal(await page.locator('flt-semantics', { hasText: 'Green beans' }).count(), 0, 'non-gym entries hidden')
  await page.getByRole('button', { name: 'Back' }).click(); await page.waitForTimeout(600)
})

await step('settings: shows the URL; a wrong key is rejected, the right key reconnects', async () => {
  await page.getByRole('button', { name: /^Settings/ }).click(); await page.waitForTimeout(1000)
  const url = page.getByRole('textbox', { name: 'Tracker URL' })
  await url.click(); await page.waitForTimeout(400)
  assert.match(await url.inputValue(), new RegExp(`localhost:${API_PORT}`))
  await shot('11-settings')
  const key = page.getByRole('textbox', { name: /API key/ })
  await typeInto(key, 'wrong-key')
  await page.getByRole('button', { name: 'Save' }).click(); await page.waitForTimeout(1500)
  assert.ok((await page.locator('flt-semantics', { hasText: 'Unauthorized' }).count()) > 0, 'expected Unauthorized')
  await typeInto(key, KEY)
  await page.getByRole('button', { name: 'Save' }).click(); await page.waitForTimeout(1500)
  assert.ok((await page.locator('flt-semantics', { hasText: 'Connected' }).count()) > 0, 'expected Connected')
  await page.getByRole('button', { name: 'Back' }).click(); await page.waitForTimeout(500)
})

await step('backend down: a tick rolls back with a clear message; recovers when it is back', async () => {
  await nav('Today'); await scrollTop()
  const box = page.getByRole('checkbox', { name: /Green beans/ }).first()
  await box.scrollIntoViewIfNeeded()
  const before = await box.getAttribute('aria-checked')
  execSync("pkill -f '^node server/index'"); await new Promise(r => setTimeout(r, 800))
  await box.click(); await page.waitForTimeout(1500)
  assert.ok((await page.locator('flt-semantics', { hasText: 'Cannot reach the server' }).count()) > 0, 'expected the error message')
  assert.equal(await box.getAttribute('aria-checked'), before, 'tick rolled back')
  await shot('12-backend-down')
  spawn(restartBackend, { detached: true, stdio: 'ignore' }).unref(); await new Promise(r => setTimeout(r, 3500))
  await box.click(); await page.waitForTimeout(1200)
  assert.notEqual(await box.getAttribute('aria-checked'), before, 'tick works again')
  assert.ok(Object.keys(await api(`/checks?date=${today}`)).length > 0)
})

console.log(results.map(r => r.join('  ')).join('\n'))
console.log('page errors:', errors.length ? errors : 'none')
const failed = results.filter(r => r[0] === 'FAIL').length
console.log(`\n${results.length - failed}/${results.length} passed`)
await browser.close()
process.exit(failed ? 1 : 0)
