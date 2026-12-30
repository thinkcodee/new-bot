import type { Store } from './store'
import type { Task } from './types'

export function taskInstruction(store: Store, taskId: string): string | undefined {
  const [first] = store.range(taskId, 1, 1)
  return first?.kind === 'from-bot' ? first.text : undefined
}

export function taskConclusionText(store: Store, task: Task): string | undefined {
  if (task.status !== 'done') return
  const last = store.lastEntry(task.id)
  return last?.kind === 'bot' ? last.text : undefined
}
