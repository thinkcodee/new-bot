// @vitest-environment node
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { afterEach, beforeEach, expect, it } from 'vitest'
import { createStore, type Store } from '../harness/store'
import { createDatabaseSnapshot } from './databaseSnapshot'

let folder: string
let file: string
let copy: string
let store: Store
beforeEach(() => {
  folder = fs.mkdtempSync(path.join(os.tmpdir(), 'database-snapshot-'))
  file = path.join(folder, 'source.db')
  copy = path.join(folder, 'copy.db')
  store = createStore(file)
  store.append('chief', { kind: 'user', text: 'before' })
})
afterEach(() => {
  store.close()
  fs.rmSync(folder, { recursive: true, force: true })
})

it('keeps transactions intact while other work continues before the database copy finishes', async () => {
  const snapshots = createDatabaseSnapshot(file)
  const pending = snapshots.copyTo(copy)
  store.transaction(() => {
    store.append('chief', { kind: 'user', text: 'question' })
    store.append('chief', { kind: 'bot', text: 'answer' })
  })
  await pending
  const db = new DatabaseSync(copy, { readOnly: true })
  try {
    expect(db.prepare('pragma integrity_check').get()?.integrity_check).toBe('ok')
    const messages = db.prepare("select json_extract(data, '$.text') as text from entries order by seq").all()
    expect([['before'], ['before', 'question', 'answer']]).toContainEqual(messages.map((row) => row.text))
  } finally {
    db.close()
  }
})

it('lets shutdown wait for an active snapshot and refuses any subsequent copy', async () => {
  const snapshots = createDatabaseSnapshot(file)
  const pending = snapshots.copyTo(copy)
  const stopped = snapshots.stop()
  expect(stopped).toBeDefined()
  await stopped
  const restored = createStore(copy)
  expect(restored.history('chief')).toMatchObject([{ text: 'before' }])
  restored.close()
  await pending
  await expect(snapshots.copyTo(copy)).rejects.toThrow()
})

it('rejects an unrelated database placed at the same path', async () => {
  const other = path.join(folder, 'other.db')
  createStore(other).close()
  const snapshots = createDatabaseSnapshot(other)
  fs.renameSync(other, path.join(folder, 'moved.db'))
  fs.copyFileSync(file, other)
  await expect(snapshots.copyTo(copy)).rejects.toThrow()
  expect(fs.existsSync(copy)).toBe(false)
})

it('never overwrites an existing destination and can retry after a failed copy', async () => {
  const snapshots = createDatabaseSnapshot(file)
  fs.writeFileSync(copy, 'preserve')
  await expect(snapshots.copyTo(copy)).rejects.toThrow()
  expect(fs.readFileSync(copy, 'utf8')).toBe('preserve')
  fs.unlinkSync(copy)
  await snapshots.copyTo(copy)
  const restored = createStore(copy)
  expect(restored.history('chief')).toMatchObject([{ text: 'before' }])
  restored.close()
})
