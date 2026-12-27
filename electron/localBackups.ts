import fs from 'node:fs'
import path from 'node:path'
import { strings } from '../shared/strings'
import { SNAPSHOT } from './backupSnapshot'

// Only move the files this app owns. A backup folder can also contain unrelated documents.
interface CopiedBackup {
  file: string
  stat: fs.BigIntStats
}

export async function copyLocalBackups(source: string, staging: string) {
  const copied: CopiedBackup[] = []
  await fs.promises.cp(source, staging, {
    recursive: true,
    async filter(file) {
      if (file === source) return true
      const [folder, name] = path.relative(source, file).split(path.sep)
      if (folder !== 'blobs' && folder !== 'snapshots') return false
      const stat = await fs.promises.lstat(file, { bigint: true })
      if (!name) {
        if (!stat.isDirectory()) throw new Error(strings().backup.errors.unreadable)
        return true
      }
      const pattern = folder === 'blobs' ? /^[0-9a-f]{64}$/ : SNAPSHOT
      if (!pattern.test(name)) return false
      if (!stat.isFile()) throw new Error(strings().backup.errors.unreadable)
      copied.push({ file, stat })
      return true
    },
  })
  return copied
}

export async function removeCopiedBackups(source: string, copied: CopiedBackup[]) {
  for (const { file, stat } of copied) {
    const current = await fs.promises.lstat(file, { bigint: true })
    if (current.dev === stat.dev && current.ino === stat.ino && current.ctimeNs === stat.ctimeNs)
      await fs.promises.unlink(file)
  }
  for (const dir of [path.join(source, 'snapshots'), path.join(source, 'blobs'), source]) {
    try {
      await fs.promises.rmdir(dir)
    } catch (error) {
      if (!(error instanceof Error && 'code' in error && (error.code === 'ENOTEMPTY' || error.code === 'ENOENT')))
        throw error
    }
  }
}
