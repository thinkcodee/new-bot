import type { Entry } from '../shared/bridge'
import { askOf } from '../shared/decisions'
import { taskCardOf } from '../shared/taskCard'

export type TaskReply = 'acknowledgement' | 'report'

/** A task start alone is quiet. Reporting a result or asking a question still warrants a notice. */
export function taskReplyAfter(entries: Entry[], prior?: TaskReply, end = entries.length): TaskReply | undefined {
  let started: TaskReply | undefined
  for (let index = end - 1; index >= 0; index--) {
    const entry = entries[index]
    if (entry.kind === 'task-result') return 'report'
    if (entry.kind !== 'tool') return started
    if (askOf(entry)) return 'report'
    const card = taskCardOf(entry)
    if (!card) continue
    if (card.name !== 'start_task') return 'report'
    started = 'acknowledgement'
  }
  return prior ?? started
}
