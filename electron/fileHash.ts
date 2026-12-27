import crypto from 'node:crypto'
import fs from 'node:fs'
import { pipeline } from 'node:stream/promises'

export async function fileHash(file: string, signal?: AbortSignal): Promise<string> {
  const hash = crypto.createHash('sha256')
  await pipeline(fs.createReadStream(file), hash, { signal })
  return hash.digest('hex')
}
