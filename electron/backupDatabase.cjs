const fs = require('node:fs')
const { DatabaseSync } = require('node:sqlite')
const { workerData } = require('node:worker_threads')

const { source, target, dev, ino, changed } = workerData

function checkSource() {
  const file = fs.lstatSync(source, { bigint: true })
  if (!file.isFile() || file.dev !== dev || file.ino !== ino) throw new Error(changed)
}

checkSource()
const db = new DatabaseSync(source, { readOnly: true })
try {
  checkSource()
  // VACUUM INTO omits free pages that SQLite's online backup API would also copy.
  db.prepare('vacuum into ?').run(target)
} finally {
  db.close()
}
