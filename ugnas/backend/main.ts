/**
 * NewBot UGOS 原生后端入口。
 *
 * 复用 NewBot 的 handlers / harness / store，通过 UGOS 动态端口提供与桌面远程访问一致的
 * `/api/call/*` + `/api/events` 协议，同时伺服 UGOS 安装目录下的 `www` 前端静态资源。
 * 与 Electron 主进程的差异：没有 BrowserWindow、系统托盘与自动更新，由 UGOS 管理端口和生命周期。
 */
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto'
import fs from 'node:fs'
import http, { type IncomingMessage, type ServerResponse } from 'node:http'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { z } from 'zod'
import { createHandlers, type Handler } from '../../electron/handlers'
import { DATABASE_FILE, LIBRARY_DIR } from '../../electron/dataDir'
import { savedLanguage } from '../../electron/language'
import { imageResponse, libraryFileResponse, miniAppResponse, pdfResponse } from '../../electron/libraryResponses'
import { scheduleRoutines } from '../../harness/routines'
import { createStore } from '../../harness/store'
import { isPdf } from '../../shared/attachment'
import { app as electronApp } from 'electron'
import type { HarnessEvent } from '../../shared/bridge'
import { BYTES_KEY, REMOTE_API } from '../../shared/devices'
import { setLanguage } from '../../shared/language'
import { strings } from '../../shared/strings'

const FOLLOW_UP_TICK_MS = 30_000
const PING_MS = 15_000
const MAX_BODY_BYTES = 64 * 1024 * 1024 // 附件上限（含 base64 编码余量）
const SESSION_COOKIE = 'ugnas_session'
const SESSION_TTL_MS = 7 * 24 * 60 * 60 * 1000
const LOGIN_WINDOW_MS = 10 * 60 * 1000
const LOGIN_MAX_ATTEMPTS = 10
// UGOS tab 模式无法使用桌面 JS-SDK 鉴权，访问口令由用户在应用设置页配置（parameters 注入同名环境变量）。
const ACCESS_TOKEN = (process.env.UGNAS_ACCESS_TOKEN || '').trim()

// 仅把与网页端相关的事件推送给浏览器，桌面窗口/菜单/更新事件不外发
const DEVICE_EVENTS: ReadonlySet<HarnessEvent['kind']> = new Set([
  'entry',
  'routine-reviews',
  'deleted',
  'streaming',
  'busy',
  'queued',
  'activity',
  'bot-created',
  'bot-renamed',
  'routines',
  'flows',
  'duty',
  'okr-mode',
  'skills',
  'mini-apps',
  'mini-app-data',
  'library',
  'tasks',
  'task-process',
  'decisions',
  'unignored',
  'models',
  'error',
])

const BIN_DIR = path.dirname(fileURLToPath(import.meta.url)) // 运行时位于 <安装目录>/bin
const HOME = process.env.UGAPP_DATA_DIR || path.resolve(BIN_DIR, '..', 'data')
const DATA_DIR = path.join(HOME, 'data')
const INSTALL_DIR = process.env.UGAPP_INSTALL_DIR || path.resolve(BIN_DIR, '..')
const WWW_DIR = process.env.UGNAS_WWW_DIR || path.join(INSTALL_DIR, 'www')
const HOST = '127.0.0.1' // project.yaml dynamic_port.http.scope = loopback，由 UGOS 网关代理访问

function dynamicHttpPort(): number {
  const direct = process.env.APP_HTTP_PORT || process.env.UGAPP_PORT_HTTP
  if (direct && /^\d+$/.test(direct)) return Number(direct)
  try {
    const ports: unknown = JSON.parse(process.env.UGAPP_PORTS_JSON || '{}')
    if (ports && typeof ports === 'object' && 'http' in ports && typeof ports.http === 'number' && ports.http > 0)
      return ports.http
  } catch {
    // 非法环境变量时回退到默认端口
  }
  return 21010
}

const LISTEN_PORT = dynamicHttpPort()

class HttpError extends Error {
  constructor(
    readonly status: number,
    message: string,
  ) {
    super(message)
  }
}

const EncodedBytes = z.object({ [BYTES_KEY]: z.string() })
const reviveBytes = (_key: string, value: unknown) => {
  const encoded = EncodedBytes.safeParse(value)
  return encoded.success ? Buffer.from(encoded.data[BYTES_KEY], 'base64') : value
}

async function bodyOf(request: IncomingMessage, maxBytes: number): Promise<string> {
  const chunks: Buffer[] = []
  let size = 0
  for await (const chunk of request) {
    const bytes = Buffer.from(chunk)
    size += bytes.byteLength
    if (size > maxBytes) throw new HttpError(413, 'Request body too large')
    chunks.push(bytes)
  }
  return Buffer.concat(chunks).toString('utf8')
}

function sendJson(response: ServerResponse, value: unknown) {
  response.writeHead(200, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' })
  response.end(JSON.stringify(value))
}

const MIME: Record<string, string> = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.gif': 'image/gif',
  '.ico': 'image/x-icon',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.txt': 'text/plain; charset=utf-8',
  '.map': 'application/json; charset=utf-8',
}

function sendStatic(response: ServerResponse, urlPath: string) {
  const decoded = decodeURIComponent(urlPath)
  const relative = decoded === '/' || decoded === '' ? 'index.html' : decoded.replace(/^\/+/, '')
  const full = path.resolve(WWW_DIR, relative)
  if (full !== WWW_DIR && !full.startsWith(WWW_DIR + path.sep)) {
    response.writeHead(403).end('Forbidden')
    return
  }
  let file = full
  try {
    if (fs.statSync(file).isDirectory()) file = path.join(file, 'index.html')
  } catch {
    // SPA 路由回退到首页
    file = path.join(WWW_DIR, 'index.html')
  }
  try {
    const bytes = fs.readFileSync(file)
    response.writeHead(200, {
      'content-type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream',
      'x-content-type-options': 'nosniff',
    })
    response.end(bytes)
  } catch {
    response.writeHead(404, { 'content-type': 'text/plain; charset=utf-8' }).end('Not found')
  }
}

async function sendResponse(response: ServerResponse, web: Response) {
  const headers = [...web.headers].filter(
    ([name]) => !['content-encoding', 'content-length', 'transfer-encoding', 'connection'].includes(name),
  )
  response.writeHead(web.status, {
    ...Object.fromEntries(headers),
    'x-content-type-options': 'nosniff',
  })
  response.end(Buffer.from(await web.arrayBuffer()))
}

function fail(response: ServerResponse, error: unknown) {
  if (response.headersSent) return void response.end()
  const status = error instanceof HttpError ? error.status : 400
  const message = error instanceof Error ? error.message : String(error)
  console.error(`[ugnas] HTTP ${status}: ${message}`)
  response.writeHead(status, { 'content-type': 'application/json; charset=utf-8' }).end(JSON.stringify({ message }))
}

/** 对口令与请求头令牌做常量时间比较，避免通过响应时长侧信道泄露内容。 */
function equalSecret(provided: string | undefined, expected: string): boolean {
  if (!provided) return false
  const a = createHash('sha256').update(provided).digest()
  const b = createHash('sha256').update(expected).digest()
  return timingSafeEqual(a, b)
}

function cookieOf(request: IncomingMessage, name: string): string | undefined {
  const header = request.headers.cookie
  if (!header) return undefined
  for (const part of header.split(';')) {
    const [key, ...rest] = part.trim().split('=')
    if (key === name) return decodeURIComponent(rest.join('='))
  }
  return undefined
}

const sessions = new Map<string, number>()
const loginAttempts = new Map<string, { count: number; resetAt: number }>()

function authenticated(request: IncomingMessage): boolean {
  if (!ACCESS_TOKEN) return true
  const token = cookieOf(request, SESSION_COOKIE)
  if (token) {
    const expires = sessions.get(token)
    if (expires && expires > Date.now()) return true
    if (expires) sessions.delete(token)
  }
  // 兼容脚本或反代直接携带 X-Ugnas-Token 的场景
  return equalSecret(request.headers['x-ugnas-token'], ACCESS_TOKEN)
}

function clientKey(request: IncomingMessage): string {
  return request.socket.remoteAddress || 'unknown'
}

function tooManyLogins(request: IncomingMessage): boolean {
  const key = clientKey(request)
  const now = Date.now()
  const entry = loginAttempts.get(key)
  if (!entry || entry.resetAt <= now) {
    loginAttempts.set(key, { count: 0, resetAt: now + LOGIN_WINDOW_MS })
    return false
  }
  return entry.count >= LOGIN_MAX_ATTEMPTS
}

function recordFailedLogin(request: IncomingMessage) {
  const key = clientKey(request)
  const now = Date.now()
  const entry = loginAttempts.get(key)
  if (!entry || entry.resetAt <= now) {
    loginAttempts.set(key, { count: 1, resetAt: now + LOGIN_WINDOW_MS })
  } else {
    entry.count += 1
  }
}

function setSessionCookie(response: ServerResponse, token: string) {
  // 局域网可能通过 HTTP 访问，因此不设置 Secure；HttpOnly + SameSite=Lax 降低窃取与 CSRF 风险。
  response.setHeader(
    'set-cookie',
    `${SESSION_COOKIE}=${token}; Path=/; HttpOnly; SameSite=Lax; Max-Age=${SESSION_TTL_MS / 1000}`,
  )
}

function clearSessionCookie(response: ServerResponse) {
  response.setHeader('set-cookie', `${SESSION_COOKIE}=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0`)
}

function main() {
  fs.mkdirSync(DATA_DIR, { recursive: true })
  const store = createStore(path.join(DATA_DIR, DATABASE_FILE))
  const locale = Intl.DateTimeFormat().resolvedOptions().locale
  setLanguage(savedLanguage(HOME, locale))

  const streams = new Set<ServerResponse>()
  let followUpTimer: NodeJS.Timeout | undefined
  let isShuttingDown = false

  const emit = (event: HarnessEvent) => {
    if (!DEVICE_EVENTS.has(event.kind)) return
    const message = `data: ${JSON.stringify(event)}\n\n`
    for (const response of streams) {
      try {
        response.write(message)
      } catch {
        streams.delete(response)
      }
    }
  }

  const core = createHandlers({
    home: HOME,
    dataDir: DATA_DIR,
    store,
    emit,
    window: () => null,
    onLanguageChange: () => {},
  })
  const handlers: Record<string, Handler> = core.handlers

  // 与 Electron 主进程保持一致的后台例行任务与后续跟进检查
  scheduleRoutines(store, emit, core.harness.startRoutine)
  const checkFollowUps = () => void core.harness.checkFollowUps()
  checkFollowUps()
  followUpTimer = setInterval(checkFollowUps, FOLLOW_UP_TICK_MS)

  const server = http.createServer((request, response) => {
    handle(request, response).catch((error) => fail(response, error))
  })

  async function handle(request: IncomingMessage, response: ServerResponse) {
    if (isShuttingDown) throw new HttpError(503, 'Shutting down')
    const url = new URL(request.url ?? '/', `http://${request.headers.host || 'localhost'}`)
    const pathname = url.pathname

    // 非 /api 请求直接返回前端静态资源
    if (!pathname.startsWith('/api/')) return sendStatic(response, pathname)

    // 仅允许同源页面调用 API（防止 DNS rebinding / 跨站请求）
    const origin = request.headers.origin
    if (request.method === 'POST' && origin) {
      const host = request.headers.host
      if (host && origin !== `http://${host}` && origin !== `https://${host}`)
        throw new HttpError(403, 'Same-origin only')
    }
    // 会话管理：tab 模式自行实现登录、会话保持、过期与接口鉴权
    if (pathname === '/api/auth/session' && request.method === 'GET')
      return sendJson(response, { required: Boolean(ACCESS_TOKEN), authenticated: authenticated(request) })

    if (pathname === '/api/auth/login' && request.method === 'POST') {
      if (!ACCESS_TOKEN) return sendJson(response, { ok: true, required: false })
      if (tooManyLogins(request)) throw new HttpError(429, 'Too many attempts')
      const body = z.object({ password: z.string() }).parse(JSON.parse(await bodyOf(request, 4096)))
      if (!equalSecret(body.password, ACCESS_TOKEN)) {
        recordFailedLogin(request)
        throw new HttpError(401, 'invalid_password')
      }
      loginAttempts.delete(clientKey(request))
      for (const [key, expires] of sessions) if (expires <= Date.now()) sessions.delete(key)
      const token = randomBytes(32).toString('base64url')
      sessions.set(token, Date.now() + SESSION_TTL_MS)
      setSessionCookie(response, token)
      return sendJson(response, { ok: true })
    }

    if (pathname === '/api/auth/logout' && request.method === 'POST') {
      const token = cookieOf(request, SESSION_COOKIE)
      if (token) sessions.delete(token)
      clearSessionCookie(response)
      return sendJson(response, { ok: true })
    }

    if (!authenticated(request)) throw new HttpError(401, 'Unauthorized')

    // UGOS 网关校验后可注入当前登录用户信息，便于后续做多用户隔离与审计
    if (request.headers['ugreen-user-id'])
      process.stdout.write(`[ugnas] request by UGOS user ${request.headers['ugreen-user-id']}\n`)

    if (pathname === REMOTE_API.session) return sendJson(response, { kind: 'paired' }) // UGOS 应用由系统鉴权，无需桌面配对流程

    if (pathname === REMOTE_API.events) {
      response.writeHead(200, {
        'content-type': 'text/event-stream',
        'cache-control': 'no-store',
        connection: 'keep-alive',
      })
      response.write('retry: 3000\n\n')
      streams.add(response)
      const ping = setInterval(() => {
        try {
          response.write('event: ping\ndata: {}\n\n')
        } catch {
          clearInterval(ping)
        }
      }, PING_MS)
      request.on('close', () => {
        clearInterval(ping)
        streams.delete(response)
      })
      return
    }

    if (pathname.startsWith(REMOTE_API.call) && request.method === 'POST') {
      const method = pathname.slice(REMOTE_API.call.length)
      const handler = Object.hasOwn(handlers, method) ? handlers[method] : undefined
      if (!handler) throw new HttpError(404, `${method} is not available on UGOS`)
      const args = z.array(z.unknown()).parse(JSON.parse(await bodyOf(request, MAX_BODY_BYTES), reviveBytes))
      return sendJson(response, (await handler(...args)) ?? null)
    }

    if (pathname.startsWith(REMOTE_API.attachment)) {
      const rel = pathname.slice(REMOTE_API.attachment.length)
      const web = isPdf(rel) ? await pdfResponse(core.workspace, rel) : await imageResponse(core.workspace, rel)
      return sendResponse(response, web)
    }
    if (pathname.startsWith(REMOTE_API.miniApp))
      return sendResponse(response, miniAppResponse(store, core.workspace, pathname.slice(REMOTE_API.miniApp.length)))
    if (pathname.startsWith(REMOTE_API.library))
      return sendResponse(
        response,
        await libraryFileResponse(core.workspace, pathname.slice(REMOTE_API.library.length)),
      )

    throw new HttpError(404, 'Not found')
  }

  function shutdown(signal: string) {
    if (isShuttingDown) return
    isShuttingDown = true
    process.stdout.write(`[ugnas] received ${signal}, shutting down gracefully...\n`)
    clearInterval(followUpTimer)
    for (const response of streams) response.end()
    streams.clear()
    server.close()
    electronApp.emit('will-quit')
    core.harness.stopAllTasks()
    store.close()
    // UGOS 要求收到 SIGTERM 后 10 秒内退出，这里留出余量等待连接释放
    setTimeout(() => process.exit(0), 8_000).unref()
    server.close(() => process.exit(0))
  }

  process.on('SIGTERM', () => shutdown('SIGTERM'))
  process.on('SIGINT', () => shutdown('SIGINT'))

  server.listen(LISTEN_PORT, HOST, () => {
    process.stdout.write(`[ugnas] NewBot listening on http://${HOST}:${LISTEN_PORT}\n`)
    process.stdout.write(`[ugnas] home=${HOME} data=${DATA_DIR} www=${WWW_DIR}\n`)
  })
}

main()
