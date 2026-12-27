import { expect, it, vi } from 'vitest'
import { demoContext } from '../demo/demoDebug'
import { createDebugContext } from './debugContext'

it('retains only the gauge when a prompt leaves the island and restores details on the next visit', async () => {
  const debug = createDebugContext()
  const initial = { ...demoContext([], 'initial'), measured: { input: 734, output: 0, cached: 0 } }
  const stop = debug.watch('chief', Promise.resolve(initial), vi.fn())
  await Promise.resolve()
  expect(debug.of('chief')?.context).toBe(initial)
  stop()
  expect(debug.of('chief')).toEqual({ context: null, fill: { tokens: 734, windowTokens: initial.windowTokens } })
  const current = demoContext([], 'current')
  debug.watch('chief', Promise.resolve(current), vi.fn())
  expect(debug.of('chief')?.fill.tokens).toBe(734)
  await Promise.resolve()
  expect(debug.of('chief')?.context).toBe(current)
})

it('ignores a previous visit to the same bot even when its request finishes last', async () => {
  const debug = createDebugContext()
  const first = Promise.withResolvers<ReturnType<typeof demoContext>>()
  debug.watch('chief', first.promise, vi.fn())()
  const latest = demoContext([], 'current')
  debug.watch('chief', Promise.resolve(latest), vi.fn())
  first.resolve(demoContext([], 'old'))
  await first.promise
  expect(debug.of('chief')?.context).toBe(latest)
})

it('does not subscribe the island to other bots or let a late event repopulate it after debug closes', async () => {
  const debug = createDebugContext()
  const changed = vi.fn()
  const report = vi.fn()
  const delayed = Promise.withResolvers<null>()
  debug.subscribe(changed)
  debug.watch('chief', delayed.promise, report)
  debug.update('writer', demoContext([], 'background'))
  expect(debug.of('writer')).toBeUndefined()
  debug.update('chief', demoContext([], 'current'))
  debug.clear()
  debug.update('chief', demoContext([], 'off'))
  delayed.reject(new Error('late error'))
  await Promise.resolve()
  expect(report).not.toHaveBeenCalled()
  expect(debug.of('chief')).toBeUndefined()
  expect(changed).toHaveBeenCalledTimes(1)
})

it('bounds even the numeric gauges when visiting many bots', async () => {
  const debug = createDebugContext()
  const context = demoContext([], '')
  for (let index = 0; index < 100; index++) {
    const stop = debug.watch(String(index), Promise.resolve(context), vi.fn())
    await Promise.resolve()
    stop()
  }
  expect(debug.of('0')).toBeUndefined()
  expect(debug.of('99')?.context).toBeNull()
})
