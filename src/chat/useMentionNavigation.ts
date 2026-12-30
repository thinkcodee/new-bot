import { useRef, useState } from 'react'
import type { Bot } from '../../shared/bot'
import type { Thread } from '../harnessState'

interface Jump {
  from: string
  to: string
  scrollTop: number
  pages: ReadonlyMap<number, number>
  firstSeq?: number
}

export function useMentionNavigation(
  botId: string,
  bots: Bot[],
  { hasHistory, beforeSeq }: Thread,
  openBot: (id: string) => void,
) {
  const scrollRef = useRef<HTMLDivElement>(null)
  const pages = useRef<ReadonlyMap<number, number>>(new Map())
  const [jumps, setJumps] = useState<Jump[]>([])
  const [returnTo, setReturnTo] = useState<Jump>()
  const back = jumps.at(-1)
  const isReturning = returnTo?.from === botId

  return {
    scrollRef,
    pages,
    returnSeq: isReturning ? returnTo.firstSeq : undefined,
    initialPages: returnTo?.pages,
    backBot: back && bots.find((bot) => bot.id === back.from),
    onBotChange() {
      if (returnTo && !isReturning) setReturnTo(undefined)
      if (back && back.to !== botId) setJumps([])
    },
    jumpTo(to: string) {
      if (to !== botId) {
        const jump = {
          from: botId,
          to,
          scrollTop: scrollRef.current?.scrollTop ?? 0,
          pages: pages.current,
          firstSeq: hasHistory ? (beforeSeq ?? 0) : undefined,
        }
        setJumps([...jumps, jump])
      }
      openBot(to)
    },
    goBack(startNextAt: (top: number) => void) {
      if (!back) return
      setJumps(jumps.slice(0, -1))
      setReturnTo(back)
      startNextAt(back.scrollTop)
      openBot(back.from)
    },
  }
}
