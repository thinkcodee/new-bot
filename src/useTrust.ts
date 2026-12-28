import { useMemo } from 'react'
import { trustOf } from '../shared/trust'
import type { Thread } from './harnessState'

export type TrustSource = Pick<Thread, 'entries' | 'historyStats'>

export function useTrust({ entries, historyStats }: TrustSource) {
  return useMemo(() => trustOf(entries, historyStats?.tally), [entries, historyStats])
}
