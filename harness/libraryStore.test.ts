// @vitest-environment node
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { expect, it, vi } from 'vitest'
import { createLibraryStore } from './libraryStore'
import { createStore } from './store'

it('uses the library index for lists and versions even on a database upgraded with damaged rows', () => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'library-store-'))
  const file = path.join(directory, 'app.db')
  const previous = new DatabaseSync(file)
  previous.exec(`create table entries (bot_id text not null, seq integer not null, data text not null, primary key (bot_id, seq)) strict;
    create table kv (key text primary key, value text not null) strict;
    pragma user_version = 1;`)
  const insert = previous.prepare("insert into entries values ('chief', ?, ?)")
  insert.run(1, 'not json')
  insert.run(2, JSON.stringify({ kind: 'file-edit', seq: 2, at: 22, path: 'note.md', content: 'saved' }))
  previous.close()
  const store = createStore(file)
  expect(store.libraryWrites('chief')).toEqual([{ file: 'note.md', at: 22 }])
  expect(store.libraryChanges('chief', 'note.md')).toMatchObject([{ entry: { content: 'saved' } }])
  store.close()
  const upgraded = new DatabaseSync(file, { readOnly: true })
  try {
    const prepare = vi.spyOn(upgraded, 'prepare')
    createLibraryStore(upgraded)
    const statements = prepare.mock.calls.map(([sql]) => sql)
    prepare.mockRestore()
    expect(statements).toHaveLength(2)
    for (const sql of statements) {
      const plan = upgraded.prepare(`explain query plan ${sql}`).all()
      expect(plan.some((row) => String(row.detail).includes('library_changes'))).toBe(true)
    }
  } finally {
    upgraded.close()
    fs.rmSync(directory, { recursive: true, force: true })
  }
})
