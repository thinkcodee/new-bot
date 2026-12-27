import path from 'node:path'
import type { DatabaseSync } from 'node:sqlite'
import { z } from 'zod'
import { Entry } from '../shared/bridge'
import { parseRows } from './parseRows'

// Without INDEXED BY SQLite can prefer the primary key and parse every task step to find the handful of file writes.
const LIBRARY_WRITES = `from entries indexed by library_changes where library_file is not null
  and transcript_id in (select :botId union all select id from tasks where bot_id = :botId)`
const WRITE_ORDER = "order by json_extract(data, '$.at'), seq, transcript_id <> :botId, transcript_id"
const LibraryWrite = z.object({ file: z.string(), at: z.number() }) // a failed write has no file: it is skipped

export function createLibraryStore(db: DatabaseSync) {
  // Old Windows entries use backslashes. Compare both spellings without rewriting the original transcripts.
  const libraryPath = (field: string) => (path.sep === '\\' ? `replace(${field}, char(92), '/')` : field)
  const readLibraryWrites = db.prepare(
    `select ${libraryPath('library_file')} as file, json_extract(data, '$.at') as at ${LIBRARY_WRITES} ${WRITE_ORDER}`,
  )
  const readLibraryChanges = db.prepare(
    `select transcript_id, data ${LIBRARY_WRITES} and ${libraryPath('library_file')} = ${libraryPath(':file')} ${WRITE_ORDER}`,
  )
  return {
    /** Each file a bot's tasks wrote or edited, or the user saved in its library, and when: oldest first. */
    libraryWrites: (botId: string) =>
      readLibraryWrites.all({ botId }).flatMap((row) => {
        const parsed = LibraryWrite.safeParse(row)
        return parsed.success ? [parsed.data] : []
      }),
    /** Those records of one file, whole, with the transcript of each. */
    libraryChanges: (botId: string, file: string) =>
      readLibraryChanges
        .all({ botId, file })
        .flatMap((row) => parseRows(Entry, [row]).map((entry) => ({ transcriptId: String(row.transcript_id), entry }))),
  }
}
