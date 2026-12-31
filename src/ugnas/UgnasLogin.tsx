import { useState, type FormEvent } from 'react'
import { MAIN_BOT } from '../../shared/bot'
import { strings } from '../../shared/strings'
import { BotAvatar } from '../bot/BotAvatar'
import { ugnasLogin } from './ugnasBridge'

/** UGOS tab 模式的登录页：浏览器无法使用 UGOS Core 鉴权，因此由应用自行校验访问口令。 */
export function UgnasLogin({ onSuccess }: { onSuccess: () => void }) {
  const words = strings().ugnas.login
  const [password, setPassword] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')

  async function submit(event: FormEvent) {
    event.preventDefault()
    if (!password || busy) return
    setBusy(true)
    setError('')
    try {
      await ugnasLogin(password)
      onSuccess()
    } catch (cause) {
      const reason = cause instanceof Error ? cause.message : String(cause)
      setError(
        reason === 'invalid_password'
          ? words.wrongPassword
          : reason.includes('Too many attempts')
            ? words.tooManyAttempts
            : words.unreachable,
      )
      setBusy(false)
    }
  }

  return (
    <main className="flex h-dvh flex-col items-center justify-center gap-4 px-9 text-center">
      <BotAvatar bot={MAIN_BOT} size={64} />
      <h1 className="text-xl font-semibold">NewBot</h1>
      <p className="text-md text-soft">{words.hint}</p>
      <form onSubmit={submit} className="flex w-full max-w-xs flex-col gap-3">
        <input
          type="password"
          autoFocus
          autoComplete="current-password"
          value={password}
          onChange={(event) => setPassword(event.target.value)}
          placeholder={words.password}
          aria-label={words.password}
          className="h-11 rounded-xl bg-bubble px-4 text-md outline-none"
        />
        {error && (
          <p role="alert" className="text-sm text-danger">
            {error}
          </p>
        )}
        <button
          type="submit"
          disabled={busy || !password}
          className="h-11 rounded-full bg-ink px-6 text-md text-canvas disabled:opacity-50"
        >
          {busy ? words.submitting : words.submit}
        </button>
      </form>
      <p className="text-xs text-muted">{words.settingsHint}</p>
    </main>
  )
}
