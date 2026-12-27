import type { AppBridge, Entry, HarnessEvent, ReportReview } from '../shared/bridge'
import { MAX_CREATED_BOTS } from '../shared/sidebar'
import { strings } from '../shared/strings'
import type { ThreadEvent } from './harnessState'
import { ipcErrorMessage } from './ipcErrorMessage'

const RECENT_CHATS = 4
const INACTIVE_CHARS = 4_000_000
const PREVIEW_ENTRIES = 32
const PREVIEW_CHARS = 32_000

interface Read {
  size: number
  failed?: boolean
  pending?: {
    deleted: Set<number>
    restored: Set<number>
    reviews: Map<number, ReportReview>
  }
}

type Change = Extract<HarnessEvent, { kind: 'entry' | 'deleted' | 'unignored' | 'routine-reviews' }>

/** The entries live only in Threads. The read itself is the token invalidated when a chat leaves the cache. */
export function createChatHistories(dispatch: (event: ThreadEvent) => void) {
  const recent = new Map<string, Read>()
  const previews = new Set<string>()
  let active: string

  function preview(botId: string) {
    previews.delete(botId)
    previews.add(botId)
    dispatch({ kind: 'trim-history', botId, keepPreview: true })
    // Even a full sidebar can keep one bounded tail per inactive bot. Older, departed bots age out.
    if (previews.size <= MAX_CREATED_BOTS) return
    const oldest = previews.values().next().value
    if (oldest === undefined) return
    previews.delete(oldest)
    dispatch({ kind: 'trim-history', botId: oldest, keepPreview: false })
  }

  function trim() {
    let remaining = INACTIVE_CHARS
    let count = 1
    for (const [id, read] of Array.from(recent).reverse()) {
      if (id === active) continue
      if (!read.failed && read.size <= remaining && count < RECENT_CHATS) {
        remaining -= read.size
        count++
        continue
      }
      recent.delete(id)
      preview(id)
    }
  }

  return {
    visit(botId: string, history: AppBridge['history']) {
      active = botId
      const known = recent.get(botId)
      recent.delete(botId)
      const read: Read = known ?? { size: 0 }
      recent.set(botId, read)
      previews.delete(botId)
      trim()
      if (known) return
      const pending = {
        deleted: new Set<number>(),
        restored: new Set<number>(),
        reviews: new Map<number, ReportReview>(),
      }
      read.pending = pending
      history(botId).then(
        (entries) => {
          if (recent.get(botId) !== read) return
          read.pending = undefined
          const visible =
            pending.deleted.size || pending.restored.size
              ? entries.filter(
                  (entry) =>
                    !pending.deleted.has(entry.seq) &&
                    !(entry.kind === 'ask-ignored' && pending.restored.has(entry.ask)),
                )
              : entries
          for (const entry of visible) read.size += entrySize(entry)
          dispatch({ kind: 'loaded', botId, entries: visible })
          if (pending.reviews.size)
            dispatch({ kind: 'routine-reviews', botId, reviews: Array.from(pending.reviews.values()) })
          trim()
        },
        (error) => {
          if (recent.get(botId) !== read) return
          read.pending = undefined
          read.failed = true
          trim()
          dispatch({
            kind: 'error',
            botId,
            message: strings().app.failure(strings().app.failures.readChat, ipcErrorMessage(error)),
          })
        },
      )
    },
    changed(event: Change) {
      const read = recent.get(event.botId)
      switch (event.kind) {
        case 'entry':
          if (!read) return preview(event.botId)
          read.size += entrySize(event.entry)
          if (event.botId !== active) trim()
          return
        case 'deleted':
          if (read?.pending) for (const seq of event.seqs) read.pending.deleted.add(seq)
          return
        case 'unignored':
          read?.pending?.restored.add(event.seq)
          return
        case 'routine-reviews':
          if (read?.pending) for (const review of event.reviews) read.pending.reviews.set(review.replySeq, review)
          return
        default:
          return event satisfies never
      }
    },
  }
}

export function historyPreview(entries: Entry[]) {
  let start = entries.length
  let remaining = PREVIEW_CHARS
  while (start > 0 && entries.length - start < PREVIEW_ENTRIES) {
    remaining -= entrySize(entries[start - 1])
    if (remaining < 0) break
    start--
  }
  return start ? entries.slice(start) : entries
}

function entrySize(entry: Entry) {
  if ('text' in entry) return 96 + entry.text.length + ('quote' in entry && entry.quote ? entry.quote.text.length : 0)
  if (entry.kind === 'tool') return 96 + JSON.stringify(entry).length
  return 96
}
