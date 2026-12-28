import type { ReactNode, RefObject } from 'react'
import { usePageWindow } from '../ui/usePageWindow'
import type { Message } from './chatMessages'

const PAGE_SIZE = 16
const TAIL_PAGES = 2
const ESTIMATED_ROW_PX = 88

interface Props {
  messages: Message[]
  scrollRef: RefObject<HTMLElement | null>
  snapshot?: RefObject<ReadonlyMap<number, number>>
  initialPages?: ReadonlyMap<number, number>
  target?: number
  isReady?: boolean
  children: (message: Message, index: number, atTail: boolean) => ReactNode
}

export function MessagePages({ messages, scrollRef, initialPages, snapshot, target, isReady, children }: Props) {
  const count = Math.ceil(messages.length / PAGE_SIZE)
  const focused = target === undefined ? -1 : messages.findIndex((message) => containsMessage(message, target))
  const { list, ranges } = usePageWindow({
    scroll: scrollRef,
    isReady,
    count,
    tail: TAIL_PAGES,
    estimate: PAGE_SIZE * ESTIMATED_ROW_PX,
    initial: initialPages,
    snapshot,
    target: Math.floor(focused / PAGE_SIZE),
  })
  return (
    <div ref={list} data-pages="" className="flex flex-col">
      {ranges.map(({ start: page, end, height }) => {
        const start = page * PAGE_SIZE
        return (
          <div
            key={page}
            data-page={page}
            data-end={end}
            className="group/page flex flex-col gap-1.5 pb-1.5 last:pb-0"
            style={{ height: height || undefined }}
          >
            {!height &&
              messages
                .slice(start, start + PAGE_SIZE)
                .map((message, offset) => children(message, start + offset, page >= count - TAIL_PAGES))}
          </div>
        )
      })}
    </div>
  )
}

function containsMessage(message: Message, seq: number): boolean {
  if (message.kind === 'unchanged') return message.items.some((item) => containsMessage(item, seq))
  return (message.kind === 'bot' || message.kind === 'user') && message.seq === seq
}
