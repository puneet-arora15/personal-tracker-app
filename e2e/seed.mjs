import { B, H } from './lib.mjs'
const j = (m, p, b) => fetch(B + p, { method: m, headers: H, body: b && JSON.stringify(b) }).then(r => r.json())
const ds = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
const plans = await j('GET', '/gym/plans')
for (let i = 14; i >= 0; i--) {
  const d = new Date(); d.setDate(d.getDate() - i); const date = ds(d), dow = (d.getDay() + 6) % 7
  const blocks = await j('GET', `/schedule?date=${date}`)
  let n = 0
  for (const b of blocks) for (const it of b.items) if (!it.readonly && n++ % 5 < 3 && !(b.isGym && it.type !== 'water'))
    await j('POST', '/checks', { date, dow, key: it.id, label: it.label, type: it.type })
  const gym = blocks.find(b => b.isGym)
  if (gym && i > 0 && i % 2 === 0) {
    const plan = plans[gym.gymKey]
    for (const ex of plan.exercises.slice(0, 3)) for (let s = 0; s < ex.sets; s++)
      await j('POST', '/gym/set-done', { date, dow, exercise: ex.id, setIndex: s, reps: ex.reps + (s === 0 && i < 6 ? 2 : 0), weight: ex.weight, unit: ex.unit, planReps: ex.reps, planWeight: ex.weight, exName: ex.name })
  }
  await j('POST', '/weight', { date, weight: Math.round((81 - 0.1 * (14 - i)) * 10) / 10 })
}
for (const t of [['Call plumber', '2026-12-18', 'high'], ['Renew car insurance', '2026-12-30', 'normal'], ['Book dentist', null, 'low']])
  await j('POST', '/todos', { title: t[0], due: t[1], priority: t[2] })
console.log('seeded', (await j('GET', '/stats?days=14')).workouts)
