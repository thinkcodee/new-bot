import type { TaskView } from '../../shared/bridge'

/** The tasks before it in its coding agent session, oldest first: the one it took up, the one that took up, and so on. */
export function earlierInSession(
  tasks: TaskView[],
  task: TaskView,
  past?: (id: string) => TaskView | undefined,
): TaskView[] {
  const earlier: TaskView[] = []
  const seen = new Set([task.id])
  let id = task.continues
  while (id && !seen.has(id)) {
    const previous = tasks.find((other) => other.id === id) ?? past?.(id)
    if (!previous) break
    seen.add(id)
    earlier.push(previous)
    id = previous.continues
  }
  return earlier.reverse()
}
