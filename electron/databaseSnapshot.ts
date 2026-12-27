import fs from 'node:fs'
import path from 'node:path'
import { Worker } from 'node:worker_threads'
import { strings } from '../shared/strings'

export function createDatabaseSnapshot(source: string) {
  const { dev, ino } = fs.statSync(source, { bigint: true })
  let pending: Promise<void> | undefined
  let isStopping = false

  async function copyTo(target: string) {
    if (isStopping || pending) throw new Error(strings().backup.errors.busy)
    const changed = strings().backup.errors.fileChanged(path.basename(source))
    const worker = new Worker(path.join(__dirname, 'backupDatabase.cjs'), {
      workerData: { source, target, dev, ino, changed },
    })
    let failure: Error | undefined
    worker.once('error', (error) => {
      failure = error
    })
    pending = new Promise<void>((resolve) => {
      worker.once('exit', (code) => {
        if (code !== 0) failure ??= new Error(strings().backup.errors.damaged(path.basename(source)))
        resolve()
      })
    })
    await pending
    pending = undefined
    if (failure) throw failure
  }

  return {
    copyTo,
    stop() {
      isStopping = true
      return pending
    },
  }
}
