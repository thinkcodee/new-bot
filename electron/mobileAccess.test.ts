import { randomBytes } from 'node:crypto'
import { mkdtempSync, rmSync } from 'node:fs'
import { request } from 'node:https'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { afterEach, expect, it, vi } from 'vitest'
import { createStore } from '../harness/store'
import { DATABASE_FILE, exportData, importData, moveData, resolveDataDir } from './dataDir'
import { createMobileAccess } from './mobileAccess'
import { MobileFrame } from '../shared/mobile'
vi.mock('electron', () => ({
  safeStorage: {
    isEncryptionAvailable: () => true,
    encryptString: (text: string) => Buffer.from(text),
    decryptString: (data: Buffer) => data.toString(),
  },
}))

const host = '127.0.0.1'
const read = { versions: [1], capability: 'botNames' }
const bot = { id: 'chief', name: 'Chief' }
const port = 44318
const code = '418263'
const onMac = it.runIf(process.platform === 'darwin')
const folders: string[] = []
function home() {
  const folder = mkdtempSync(path.join(tmpdir(), 'nb-mobile-'))
  folders.push(folder)
  return folder
}
function desktop(
  directory = home(),
  listenPort = port,
  recipient = () => ({ label: 'example.org', id: 'a'.repeat(64) }),
  bots = [bot, { id: 'hidden', name: 'Private' }],
  messages: { seq: number; isUser: boolean; text: string }[] = [],
) {
  const access = createMobileAccess({
    home: directory,
    recipient,
    host: () => host,
    port: listenPort,
    session: {
      snapshot: (grant, allowed) => ({
        thread: (id) => ({ id, messages, tasks: [], questions: [], reply: null }),
        ...(grant && allowed && { groups: [{ kind: 'other', ids: [...allowed] }] }),
      }),
      act: () => ({ kind: 'accepted', ref: '1' }),
    },
    bots: () => bots,
    changed: () => {},
  })
  afterEachClose.push(access.close)
  return access
}
const afterEachClose: (() => void)[] = []
afterEach(() => {
  for (const close of afterEachClose.splice(0)) close()
  for (const folder of folders.splice(0)) rmSync(folder, { recursive: true, force: true })
})
function post(
  url: string,
  body: unknown,
  token?: string,
  extra: Record<string, string> = {},
  target = { port, ca: certificate },
) {
  return new Promise<unknown>((resolve, reject) => {
    const headers: Record<string, string> = { 'Content-Type': 'application/json', ...extra }
    if (token) headers.Authorization = 'Bearer ' + token
    const call = request({ host, ...target, path: url, method: 'POST', headers }, (res) => {
      let text = ''
      res.setEncoding('utf8')
      res.on('data', (part: string) => {
        text += part
        if (text.includes('\n\n')) {
          resolve(JSON.parse(text.split('\n')[0].slice(6)))
          call.destroy()
        }
      })
      res.on('end', () => resolve(JSON.parse(text)))
    })
    call.on('error', reject)
    call.end(JSON.stringify(body))
  })
}
let certificate = ''
async function start(access: ReturnType<typeof desktop>) {
  await access.setEnabled(true)
  certificate = access.certificate()
  access.invite()
  return access.view().invitation?.split(' ').at(-1)
}
async function pair(access: ReturnType<typeof desktop>, invite: string | undefined, listenPort = port) {
  const reply = post(
    '/pair',
    { ...read, phone: 'iPhone', invite, code },
    undefined,
    {},
    { port: listenPort, ca: access.certificate() },
  )
  await vi.waitFor(() => expect(access.view().pending).not.toBeNull())
  const id = access.view().pending?.id
  access.answer(id, { code, botIds: ['chief'] })
  const result = MobileFrame.parse(await reply)
  if (result.kind !== 'grant') throw new Error('Expected grant')
  return result.token
}
onMac(
  'keeps browser calls and unapproved bots out, rotates the certificate without changing identity and revokes on disk',
  async () => {
    const directory = home()
    const access = desktop(directory)
    expect(access.view().isOn).toBe(false)
    const invite = await start(access)
    const pin = access.view().invitation?.split(' ')[2]
    const token = await pair(access, invite)
    expect(JSON.stringify(access.view())).not.toContain(token)
    expect(await post('/pair', { ...read, phone: 'iPhone', invite, code })).toMatchObject({ error: 'expired' })
    expect(await post('/bots', read, token)).toEqual({ kind: 'bots', protocol: 1, botNames: 1, seq: 0, bots: [bot] })
    expect(await post('/bots', { ...read, versions: [2] }, token)).toMatchObject({ error: 'upgrade' })
    expect(await post('/bots', { ...read, botIds: ['hidden'] }, token)).toMatchObject({ error: 'invalid' })
    for (const route of ['/api/session', '/api/pair', '/api/events', '/api/call/send']) {
      expect(await post(route, read, token)).toMatchObject({ error: 'invalid' })
    }
    expect(await post('/bots', read, randomBytes(32).toString('base64url'))).toMatchObject({ error: 'revoked' })
    access.close()
    const again = desktop(directory)
    await start(again)
    expect(again.view().invitation?.split(' ')[2]).toBe(pin)
    expect(await post('/bots', read, token)).toMatchObject({ bots: [bot] })
    again.revoke(again.view().phones[0].id)
    expect(await post('/bots', read, token)).toMatchObject({ error: 'revoked' })
  },
)
onMac('consumes an invitation even if the user denies the request or enters the wrong code', async () => {
  const access = desktop()
  const invite = await start(access)
  const body = { ...read, phone: 'Test', code, invite }
  const pending = post('/pair', body)
  await vi.waitFor(() => expect(access.view().pending).not.toBeNull())
  expect(await post('/pair', body)).toMatchObject({ error: 'expired' })
  expect(() => access.answer(access.view().pending?.id, { code: '000000', botIds: ['chief'] })).toThrow()
  expect(await pending).toMatchObject({ error: 'denied' })
  expect(access.view().phones).toEqual([])
  expect(await post('/pair', body)).toMatchObject({ error: 'expired' })
})
onMac('expires on deadline or after five failed attempts, and cancels in-flight approval', async () => {
  const access = desktop()
  const invite = await start(access)
  const body = { ...read, phone: 'Test', code, invite }
  for (let attempt = 0; attempt < 5; attempt++) {
    expect(await post('/pair', { ...body, invite: randomBytes(16).toString('base64url') })).toMatchObject({
      error: 'expired',
    })
  }
  expect(access.view().invitation).toBeNull()
  expect(await post('/pair', body)).toMatchObject({ error: 'expired' })
  const pending = post('/pair', { ...body, invite: await start(access) })
  await vi.waitFor(() => expect(access.view().pending).not.toBeNull())
  const id = access.view().pending?.id
  access.cancel()
  expect(await pending).toMatchObject({ error: 'denied' })
  expect(() => access.answer(id, { code, botIds: ['chief'] })).toThrow()
  const expired = await start(access)
  const now = vi.spyOn(Date, 'now').mockReturnValue(Date.now() + 120001)
  try {
    expect(await post('/pair', { ...body, invite: expired })).toMatchObject({ error: 'expired' })
    expect(access.view().phones).toEqual([])
  } finally {
    now.mockRestore()
  }
})
onMac('keeps the Mac identity on import but never grants the old phone access to the new chief', async () => {
  const directory = home()
  const access = desktop(directory)
  const invite = await start(access)
  const pin = access.view().invitation?.split(' ')[2]
  const token = await pair(access, invite)
  access.close()
  const dataDir = resolveDataDir(directory)
  const store = createStore(path.join(dataDir, DATABASE_FILE))
  const backup = exportData(store, dataDir, home(), home())
  const moved = path.join(home(), 'moved')
  moveData(store, directory, dataDir, moved)
  const relocated = desktop(directory)
  await start(relocated)
  expect(await post('/bots', read, token)).toMatchObject({ bots: [bot] })
  relocated.close()
  importData(createStore(path.join(moved, DATABASE_FILE)), directory, moved, backup)
  const replacement = desktop(directory)
  await start(replacement)
  expect(replacement.view().invitation?.split(' ')[2]).toBe(pin)
  expect(await post('/bots', read, token)).toMatchObject({ error: 'revoked' })
})

onMac('only an authenticated phone can forget its grant', async () => {
  const access = desktop()
  const token = await pair(access, await start(access))
  expect(await post('/forget', read)).toMatchObject({ error: 'revoked' })
  expect(access.view().phones).toHaveLength(1)
  expect(await post('/forget', read, token)).toEqual({ kind: 'removed' })
  expect(access.view().phones).toEqual([])
  expect(await post('/bots', read, token)).toMatchObject({ error: 'revoked' })
})
onMac('turning off while opening cannot leave a listener behind', async () => {
  const access = desktop()
  const opening = access.setEnabled(true)
  await access.setEnabled(false)
  await opening
  expect(access.view().isOn).toBe(false)
  await start(access)
  expect(access.view().isOn).toBe(true)
})

onMac('rejects browser-originated requests, a foreign host and cookies even with a phone grant', async () => {
  const access = desktop()
  const token = await pair(access, await start(access))
  for (const header of ['Origin', 'Cookie']) {
    expect(await post('/bots', read, token, { [header]: 'browser.invalid' })).toMatchObject({ error: 'invalid' })
  }
  expect(await post('/bots', read, token, { Host: host + ':4317' })).toMatchObject({ error: 'invalid' })
})

onMac('requires explicit scopes and a current bot for every action and never upgrades an old grant', async () => {
  const access = desktop()
  const invite = await start(access)
  const token = await pair(access, invite)
  const request = { kind: 'send', botId: 'chief', operation: '0123456789abcdef0123456789abcdef', text: 'Hello' }
  expect(await post('/action', request, token)).toMatchObject({ error: 'denied' })
  expect(await post('/action', { ...request, kind: 'run_command' }, token)).toMatchObject({ error: 'invalid' })
  const modern = { ...read, versions: [2, 1] }
  expect(await post('/bots', modern, token)).toMatchObject({ kind: 'session', permissions: [], threads: [] })
  access.invite()
  const result = post('/pair', {
    ...modern,
    phone: 'iPhone',
    invite: access.view().invitation?.split(' ').at(-1),
    code,
  })
  await vi.waitFor(() => expect(access.view().pending).not.toBeNull())
  access.answer(access.view().pending?.id, { code, botIds: ['chief'], permissions: ['read', 'send'] })
  const grant = MobileFrame.parse(await result)
  if (grant.kind !== 'grant') throw new Error('Missing grant')
  expect(await post('/action', { ...request, botId: 'hidden' }, grant.token)).toMatchObject({ error: 'denied' })
  expect(await post('/action', { kind: 'stopTask', botId: 'chief', taskId: 'task' }, grant.token)).toMatchObject({
    error: 'denied',
  })
  expect(await post('/action', { ...request, kind: 'handoff' }, grant.token)).toMatchObject({ error: 'denied' })
  expect(
    await post('/action', { kind: 'lookup', operation: request.operation, botId: 'chief' }, grant.token),
  ).toMatchObject({ error: 'denied' })
  expect(await post('/action', request, grant.token)).toMatchObject({ kind: 'accepted' })
  expect(await post('/bots', read, grant.token)).toEqual({
    kind: 'bots',
    protocol: 1,
    botNames: 1,
    seq: 0,
    bots: [bot],
  })
  access.revoke(access.view().phones[1].id)
  expect(await post('/action', request, grant.token)).toMatchObject({ error: 'revoked' })
})

onMac('isolates two live computers with identical bot names across disconnect and revocation', async () => {
  const left = desktop()
  const right = desktop(home(), port + 1)
  const first = await pair(left, await start(left))
  const second = await pair(right, await start(right), port + 1)
  const list = (token: string) => post('/bots', read, token, {}, { port: port + 1, ca: right.certificate() })
  expect(await list(first)).toMatchObject({ error: 'revoked' })
  await left.setEnabled(false)
  expect(await list(second)).toMatchObject({ bots: [bot] })
  await start(left)
  left.revoke(left.view().phones[0].id)
  expect(await post('/bots', read, first)).toMatchObject({ error: 'revoked' })
  expect(await list(second)).toMatchObject({ bots: [bot] })
})

onMac('requires batch support to approve and stream more than eight readable bots', async () => {
  const bots = Array.from({ length: 10 }, (_, index) => ({ id: 'bot' + index, name: 'Bot ' + index }))
  const access = desktop(home(), port, undefined, bots)
  const approval = { code, botIds: bots.slice(1).map((bot) => bot.id), permissions: ['read', 'history'] }
  const old = { ...read, versions: [4, 3, 2, 1] }
  const latest = { ...read, versions: [5, 4, 3, 2, 1] }
  const invite = await start(access)
  const legacy = post('/pair', { ...old, invite, code, phone: 'Test' })
  await vi.waitFor(() => expect(access.view().pending?.canWork).toBe(true))
  expect(() => access.answer(access.view().pending?.id, approval)).toThrow()
  expect(await legacy).toMatchObject({ error: 'denied' })
  const pending = post('/pair', { ...latest, invite: await start(access), code, phone: 'Test' })
  await vi.waitFor(() => expect(access.view().pending?.canBatch).toBe(true))
  access.answer(access.view().pending?.id, approval)
  const grant = MobileFrame.parse(await pending)
  if (grant.kind !== 'grant') throw new Error('Missing grant')
  expect(await post('/bots', old, grant.token)).toMatchObject({ error: 'upgrade' })
  expect(await post('/bots', latest, grant.token)).toMatchObject({
    kind: 'session',
    protocol: 5,
    batch: { offset: 0, total: 9 },
    bots: bots.slice(1, 9),
  })
  const grouped = { ...read, versions: [6, ...latest.versions] }
  expect(await post('/bots', grouped, grant.token)).toMatchObject({
    protocol: 6,
    groups: [{ kind: 'other', ids: approval.botIds }],
  })
  access.restrict(access.view().phones[0].id, ['read'])
  const withoutHistory = await post('/bots', grouped, grant.token)
  expect(withoutHistory).toMatchObject({ protocol: 5 })
  expect(withoutHistory).not.toHaveProperty('groups')
  access.restrict(access.view().phones[0].id, [])
  expect(await post('/bots', old, grant.token)).toMatchObject({ bots: bots.slice(1), permissions: [], threads: [] })
})

onMac('requires the exact v4 scopes even with a valid token, including both sides of a handoff', async () => {
  const access = desktop()
  const invite = await start(access)
  const pending = post('/pair', { ...read, versions: [4, 3, 2, 1], invite, code, phone: 'Test' })
  await vi.waitFor(() => expect(access.view().pending?.canWork).toBe(true))
  access.answer(access.view().pending?.id, {
    code,
    botIds: ['chief'],
    permissions: ['read', 'history', 'core', 'send', 'team', 'reports', 'handoff'],
  })
  const grant = MobileFrame.parse(await pending)
  if (grant.kind !== 'grant') throw new Error('Missing grant')
  expect(await post('/bots', { ...read, versions: [4, 3, 2, 1] }, grant.token)).toMatchObject({ protocol: 4 })
  expect(await post('/bots', { ...read, versions: [3, 2, 1] }, grant.token)).toMatchObject({
    protocol: 3,
    permissions: ['read', 'send', 'handoff'],
  })
  const report = {
    kind: 'handoff',
    botId: 'chief',
    operation: '0123456789abcdef0123456789abcdef',
    text: 'Draft report',
    work: { files: [] },
  }
  const inspect = { kind: 'inspect', section: 'history', botId: 'chief' }
  for (const action of [report, inspect])
    expect(await post('/action', action, grant.token)).toMatchObject({ kind: 'accepted' })
  for (const action of [
    { ...report, origin: 'hidden' },
    { ...report, work: { files: ['doc'] } },
    { ...report, work: { files: [], search: { query: 'test', destination: 'unknown' } } },
    { ...inspect, section: 'file', id: 'doc' },
    { ...inspect, section: 'versions', id: 'doc' },
    { ...inspect, section: 'app', id: 'app' },
    { ...inspect, section: 'web' },
    { ...inspect, section: 'routines' },
    { kind: 'toggle', botId: 'chief', id: 'routine', enabled: true },
    { kind: 'amend', botId: 'chief', taskId: 'work', revision: 0, change: 'amend' },
  ])
    expect(await post('/action', action, grant.token)).toMatchObject({ error: 'denied' })
  const id = access.view().phones[0].id
  access.restrict(id, ['read'])
  expect(() => access.restrict(id, ['read', 'history'])).toThrow()
  expect(await post('/action', inspect, grant.token)).toMatchObject({ error: 'denied' })
})

onMac('hides the recipient after the last permission to send to it is withdrawn', async () => {
  const access = desktop()
  const invite = await start(access)
  const latest = { ...read, versions: [6, 5, 4, 3, 2, 1] }
  const pending = post('/pair', { ...latest, invite, code, phone: 'Test' })
  await vi.waitFor(() => expect(access.view().pending?.canHandoff).toBe(true))
  access.answer(access.view().pending?.id, { code, botIds: ['chief'], permissions: ['read', 'send', 'handoff'] })
  const grant = MobileFrame.parse(await pending)
  if (grant.kind !== 'grant') throw new Error('Missing grant')
  const id = access.view().phones[0].id
  access.restrict(id, ['read', 'handoff'])
  expect(await post('/bots', latest, grant.token)).toMatchObject({ recipient: 'example.org' })
  access.restrict(id, ['read'])
  expect(await post('/bots', latest, grant.token)).toMatchObject({ recipient: null })
  access.restrict(id, [])
  expect(await post('/bots', latest, grant.token)).toMatchObject({ recipient: null, permissions: [], threads: [] })
})

onMac('negotiates handoff separately and keeps protocol two clients compatible', async () => {
  let id = 'a'.repeat(64)
  const access = desktop(home(), port, () => ({ label: 'example.org', id }))
  const invite = await start(access)
  const latest = { ...read, versions: [3, 2, 1] }
  const pending = post('/pair', { ...latest, invite, code, phone: 'Test' })
  await vi.waitFor(() => expect(access.view().pending?.canHandoff).toBe(true))
  access.answer(access.view().pending?.id, { code, botIds: ['chief'], permissions: ['read', 'handoff'] })
  const grant = MobileFrame.parse(await pending)
  if (grant.kind !== 'grant') throw new Error('Missing grant')
  expect(await post('/bots', { ...read, versions: [2, 1] }, grant.token)).toMatchObject({
    protocol: 2,
    permissions: ['read'],
  })
  expect(await post('/bots', latest, grant.token)).toMatchObject({ protocol: 3, permissions: ['read', 'handoff'] })
  const request = { kind: 'handoff', botId: 'chief', operation: '0123456789abcdef0123456789abcdef', text: 'Hello' }
  expect(await post('/action', request, grant.token)).toMatchObject({ kind: 'accepted' })
  id = 'b'.repeat(64)
  expect(await post('/action', request, grant.token)).toMatchObject({ error: 'denied' })
  expect(await post('/bots', latest, grant.token)).toMatchObject({ recipient: null })
  expect(await post('/action', { ...request, kind: 'send' }, grant.token)).toMatchObject({ error: 'denied' })
})

onMac(
  'continues sending heartbeats after two large batches on the same phone connection',
  async () => {
    const bots = Array.from({ length: 10 }, (_, index) => ({ id: 'bot' + index, name: 'Bot ' + index }))
    const messages = Array.from({ length: 16 }, (_, index) => ({
      seq: index + 1,
      isUser: false,
      text: '好'.repeat(1000),
    }))
    const access = desktop(home(), port, undefined, bots, messages)
    const latest = { ...read, versions: [5, 4, 3, 2, 1] }
    const result = post('/pair', { ...latest, invite: await start(access), code, phone: 'Android' })
    await vi.waitFor(() => expect(access.view().pending?.canBatch).toBe(true))
    access.answer(access.view().pending?.id, { code, botIds: bots.map((bot) => bot.id), permissions: ['read'] })
    const grant = MobileFrame.parse(await result)
    if (grant.kind !== 'grant') throw new Error('Missing grant')
    const response = Promise.withResolvers<string>()
    const call = request(
      {
        host,
        port,
        ca: certificate,
        path: '/bots',
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + grant.token },
      },
      (res) => {
        let body = ''
        res.setEncoding('utf8')
        res.on('data', (chunk: string) => {
          body += chunk
          if (body.includes(': alive\n\n')) response.resolve(body)
        })
        res.on('close', () => response.reject(new Error('The stream closed before its first heartbeat')))
      },
    )
    call.on('error', response.reject)
    call.setTimeout(4000, () => call.destroy(new Error('Missing heartbeat after large phone update')))
    call.end(JSON.stringify(latest))
    try {
      const stream = await response.promise
      expect(stream.split('data: ')).toHaveLength(3)
      expect(Buffer.byteLength(stream)).toBeGreaterThan(450000)
    } finally {
      call.destroy()
    }
  },
  6000,
)
