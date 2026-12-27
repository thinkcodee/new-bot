import { motion } from 'motion/react'
import type { Bot } from '../../shared/bot'
import type { TaskView } from '../../shared/bridge'
import { strings } from '../../shared/strings'
import { BotAvatar } from '../bot/BotAvatar'
import { ELAPSED_REFRESH_MS, elapsedLabel } from '../elapsedLabel'
import { taskProgressLabel } from '../taskProgressLabel'
import { ENTER } from '../ui/motion'
import { useNow } from '../ui/useNow'

/** Working row: the bot's avatar plus a shimmering line saying what it is doing, with elapsed time after a minute. */
export function ProgressRow({ bot, label, since }: { bot: Bot; label: string; since: number }) {
  const elapsed = elapsedLabel(useNow(ELAPSED_REFRESH_MS) - since)
  return (
    <motion.div {...ENTER} className="mt-4 flex items-center gap-2.5 self-start pl-1" data-testid="progress">
      <BotAvatar bot={bot} size={28} />
      <span role="status" className="text-md">
        <span className="shimmer-text">{label}</span>
        {elapsed && <span className="ml-1.5 text-muted tabular-nums">{elapsed}</span>}
      </span>
    </motion.div>
  )
}

/** While the chat is quiet but tasks run in the background: what each one is doing, so the chat does not look stalled. */
export function TaskProgressRow({ bot, tasks }: { bot: Bot; tasks: TaskView[] }) {
  const now = useNow(ELAPSED_REFRESH_MS)
  return (
    <motion.div {...ENTER} className="mt-4 flex items-start gap-2.5 pl-1" data-testid="task-progress">
      <BotAvatar bot={bot} size={28} />
      <div role="status" className="flex min-w-0 max-w-[600px] flex-col pt-0.5 text-md">
        <span className="shimmer-text">{strings().chat.view.tasksRunning(tasks.length)}</span>
        <ul aria-label={strings().chat.view.tasks} className="text-sm text-muted">
          {tasks.map((task) => (
            <li key={task.id} className="truncate">
              <span className="text-soft">{task.title}</span>
              <span className="ml-1.5">{taskProgressLabel(task, now)}</span>
            </li>
          ))}
        </ul>
      </div>
    </motion.div>
  )
}
