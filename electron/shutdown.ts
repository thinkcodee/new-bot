import { app, dialog } from 'electron'
import { strings } from '../shared/strings'

interface Options {
  closeAccess: () => void
  stopBackup?: () => Promise<void> | undefined
  stopTasks: () => Promise<boolean> | undefined
  restart: () => void
}

export type ChangeData = (failureTitle: string, change: () => void, cleanup?: () => void) => Promise<void>

/** Keep the current library and database in place while commands finish their last writes. */
export function createShutdown({ closeAccess, stopBackup, stopTasks, restart }: Options) {
  let isStopping = false
  let isFinished = false

  function stop() {
    const cleanup = stopBackup?.()
    if (!cleanup) return stopTasks()
    // A failed task must not let the process exit with a plaintext database in the temporary folder.
    return Promise.allSettled([Promise.resolve().then(stopTasks), cleanup]).then(([tasks, backup]) => {
      if (tasks.status === 'rejected') throw tasks.reason
      if (backup.status === 'rejected') throw backup.reason
      return tasks.value !== false
    })
  }

  function onQuit(event: Pick<Electron.Event, 'preventDefault'>) {
    if (isFinished) return
    if (isStopping) return event.preventDefault()
    closeAccess()
    const pending = stop()
    if (!pending) return
    event.preventDefault()
    isStopping = true
    void pending
      .catch((error: unknown) => console.error(error))
      .then(() => {
        isFinished = true
        app.quit()
      })
  }

  const changeData: ChangeData = async (title, change, cleanup) => {
    if (isStopping) return cleanup?.()
    isStopping = true
    try {
      closeAccess()
      if ((await stop()) === false) throw new Error(strings().harness.tasks.stopFailed)
      change()
    } catch (error) {
      dialog.showErrorBox(title, error instanceof Error ? error.message : String(error))
    } finally {
      try {
        cleanup?.()
      } finally {
        restart() // the store may be closed even when the change failed
      }
    }
  }

  return { onQuit, changeData }
}
