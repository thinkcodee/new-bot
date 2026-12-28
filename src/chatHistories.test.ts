import { expect, it, vi } from 'vitest'
import type { Entry, HarnessEvent } from '../shared/bridge'
import { MAX_CREATED_BOTS } from '../shared/sidebar'
import { trustOf } from '../shared/trust'
import { createChatHistories } from './chatHistories'
import { harnessState, type Threads } from './harnessState'

const user = (seq: number, text = '消息'): Entry => ({ kind: 'user', seq, at: seq, text })
const transcript = Array.from({ length: 100 }, (_, index) => user(index + 1))

function cache() {
  let threads: Threads = {}
  const histories = createChatHistories((event) => {
    threads = harnessState(threads, event)
  })
  return {
    visit: histories.visit,
    all: () => Object.values(threads),
    of: (id: string) => threads[id],
    push(event: Extract<HarnessEvent, { kind: 'entry' | 'deleted' | 'unignored' | 'routine-reviews' }>) {
      threads = harnessState(threads, event)
      histories.changed(event)
    },
  }
}

it('keeps full histories by recency, small previews within a separate limit, and never trims the active chat', async () => {
  const chats = cache()
  const read = vi.fn(async () => transcript)
  const count = MAX_CREATED_BOTS + 10
  for (let index = 0; index < count; index++) {
    chats.visit(String(index), read)
    await Promise.resolve()
    chats.visit('frequent', read)
    await Promise.resolve()
  }
  expect(read.mock.calls).toHaveLength(count + 1)
  expect(chats.all().filter((thread) => thread.hasHistory)).toHaveLength(4)
  expect(chats.all().filter((thread) => thread.entries.length === 32)).toHaveLength(MAX_CREATED_BOTS)
  expect(chats.of('0').entries).toEqual([])
  expect(chats.of('frequent').entries).toEqual(transcript)
  const preview = chats.of('10')
  expect(preview.entries).toEqual(transcript.slice(-32))
  expect(preview.historyStats?.joinedAt).toBe(1)
  expect(trustOf(preview.entries, preview.historyStats?.tally)).toEqual(trustOf(transcript))
})

it('evicts an oversized inactive history and gives it the full transcript again on return', async () => {
  const chats = cache()
  const large = Array.from({ length: 100 }, (_, index) => user(index + 1, '字'.repeat(50_000)))
  const read = vi.fn(async () => large)
  chats.visit('first', read)
  await Promise.resolve()
  expect(chats.of('first').entries).toHaveLength(100)
  chats.visit('other', async () => [])
  expect(chats.of('first').entries).toHaveLength(0)
  chats.visit('first', read)
  await Promise.resolve()
  expect(chats.of('first').entries).toHaveLength(100)
  expect(chats.of('first').historyStats).toBeUndefined()
  expect(read).toHaveBeenCalledTimes(2)
})

it('does not retain an unbounded transcript for an unopened bot receiving events', () => {
  const chats = cache()
  for (const entry of transcript) chats.push({ kind: 'entry', botId: 'background', entry })
  expect(chats.of('background').entries).toEqual(transcript.slice(-32))
  expect(chats.of('background').hasHistory).toBe(false)
})

it('does not let a late read from an evicted chat overwrite a more recent visit', async () => {
  const chats = cache()
  const old = Promise.withResolvers<Entry[]>()
  chats.visit('first', () => old.promise)
  for (const id of ['b', 'c', 'd', 'e']) chats.visit(id, async () => [])
  chats.visit('first', async () => [user(2)])
  old.resolve([user(1)])
  await old.promise
  expect(chats.of('first').entries).toEqual([user(2)])
})

it('keeps the cache bounded across failed reads and retries on return', async () => {
  const chats = cache()
  for (let index = 0; index < MAX_CREATED_BOTS + 10; index++) {
    const botId = String(index)
    chats.visit(botId, async () => {
      throw new Error('offline')
    })
    chats.push({ kind: 'entry', botId, entry: user(1) })
    await Promise.resolve()
  }
  chats.visit('online', async () => [])
  expect(chats.all().filter((thread) => thread.entries.length)).toHaveLength(MAX_CREATED_BOTS)
  chats.visit('0', async () => transcript)
  await Promise.resolve()
  expect(chats.of('0').entries).toHaveLength(100)
})

it('applies restorations and routine reviews that arrive during a read', async () => {
  const chats = cache()
  const read = Promise.withResolvers<Entry[]>()
  chats.visit('a', () => read.promise)
  chats.push({ kind: 'unignored', botId: 'a', seq: 1 })
  chats.push({ kind: 'routine-reviews', botId: 'a', reviews: [{ taskId: 'task', replySeq: 3, isUnchanged: true }] })
  read.resolve([
    { kind: 'ask-ignored', ask: 1, seq: 2, at: 2 },
    {
      kind: 'bot',
      text: '结论',
      seq: 3,
      at: 3,
      routineReport: { kind: 'review', taskId: 'task', routineId: 'routine' },
    },
  ])
  await read.promise
  expect(chats.of('a').entries).toMatchObject([{ seq: 3, routineReport: { kind: 'unchanged' } }])
})

it('keeps new live replies visible after a read failure until the user actually switches chats', async () => {
  const chats = cache()
  chats.visit('live', async () => {
    throw new Error('offline')
  })
  await Promise.resolve()
  const reply: Entry = { kind: 'bot', seq: 1, at: 1, text: '答'.repeat(50_000) }
  chats.push({ kind: 'entry', botId: 'live', entry: reply })
  expect(chats.of('live').entries).toEqual([reply])
  chats.visit('other', async () => [])
  expect(chats.of('live').entries).toHaveLength(0)
  chats.visit('live', async () => [reply])
  await Promise.resolve()
  expect(chats.of('live').hasHistory).toBe(true)
})
