import { AnimatePresence } from 'motion/react'
import { useState } from 'react'
import { extraPermissions, type Permissions } from '../../shared/mobileSession'
import { MAX_MOBILE_THREADS, type MobileBridge, type MobileView } from '../../shared/mobile'
import { strings } from '../../shared/strings'
import { ipcErrorMessage } from '../ipcErrorMessage'
import { SettingsPage, SettingsRow, SettingsSection } from '../settings/SettingsSection'
import { Button, PrimaryButton } from '../ui/Button'
import { Dialog } from '../ui/Dialog'
import { Icon } from '../ui/Icon'
import { IconButton } from '../ui/IconButton'
import { QrCode } from '../ui/QrCode'
import { Switch } from '../ui/Switch'
import { COPIED_LABEL, useCopy } from '../ui/useCopy'
import { useReadOnMount } from '../ui/useReadOnMount'
import { useSubscription } from '../ui/useSubscription'
import { PairedPhone, sharedBots } from './PairedPhone'

export function MobileSettings({ bridge }: { bridge: MobileBridge }) {
  const words = strings().devices.mobile
  const [view, setView] = useState<MobileView | null>(null)
  const [failure, setFailure] = useState<string | null>(null)
  const [preparing, setPreparing] = useState<string | null>(null)
  const [isChecking, setIsChecking] = useState(false)
  const fail = (error: unknown) => setFailure(ipcErrorMessage(error))
  useSubscription(bridge.subscribe, setView)
  useReadOnMount(bridge.read, (initial) => setView((current) => current ?? initial), fail)
  const pending = view?.pending
  const tailscale = view?.tailscale
  const target = view?.phones.find((phone) => phone.id === (tailscale?.phoneId ?? preparing))
  const run = (task: Promise<void>) => {
    setFailure(null)
    task.catch(fail)
  }
  async function inviteRemote(phoneId: string) {
    setIsChecking(true)
    try {
      await bridge.inviteRemote(phoneId)
      setPreparing(null)
    } finally {
      setIsChecking(false)
    }
  }
  function cancelRemote() {
    if (isChecking) return
    setPreparing(null)
    setFailure(null)
    if (tailscale) run(bridge.cancel())
  }
  const error = failure && (
    <p role="alert" className="mt-2 text-sm text-danger">
      {failure}
    </p>
  )
  return (
    <SettingsPage title={strings().settings.dialog.pages.devices} intro={words.intro}>
      {view && (
        <SettingsSection>
          <SettingsRow id="mobile-access" label={words.title} hint={words.hint}>
            <Switch id="mobile-access" isOn={view.isOn} onChange={(value) => run(bridge.setEnabled(value))} />
          </SettingsRow>
          {view.isOn && (
            <div className="px-5 py-4">
              {!tailscale && pending ? (
                <Approval
                  key={pending.id}
                  request={pending}
                  bots={view.bots}
                  answer={(value) => run(bridge.answer(pending.id, value))}
                />
              ) : !tailscale && view.invitation ? (
                <Invitation text={view.invitation} cancel={() => run(bridge.cancel())} />
              ) : (
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <span className="min-w-0 flex-1 basis-48 text-sm text-soft">{words.inviteHint}</span>
                  <Button
                    disabled={Boolean(tailscale)}
                    onClick={() => run(bridge.invite())}
                    className="flex items-center gap-1.5"
                  >
                    <Icon name="plus" size={15} />
                    {words.invite}
                  </Button>
                </div>
              )}
            </div>
          )}
        </SettingsSection>
      )}
      {!target && error}
      {view && view.phones.length > 0 && (
        <SettingsSection title={words.paired(view.phones.length)}>
          {view.phones.map((phone) => (
            <PairedPhone
              key={phone.id}
              phone={phone}
              bots={view.bots}
              isOn={view.isOn}
              bridge={bridge}
              canInvite={!view.invitation && !pending}
              onSetup={() => {
                setFailure(null)
                setPreparing(phone.id)
              }}
            />
          ))}
        </SettingsSection>
      )}
      <AnimatePresence>
        {view?.isOn && target && (
          <Dialog
            labelledBy="tailscale-title"
            onClose={cancelRemote}
            className="max-h-[85vh] w-[min(540px,92vw)] overflow-y-auto rounded-2xl bg-canvas p-6"
          >
            <div className="mb-4 flex items-center justify-between gap-2">
              <h2 id="tailscale-title" className="min-w-0 text-lg font-semibold wrap-anywhere">
                {words.tailscale} · <bdi>{target.phone}</bdi>
              </h2>
              <IconButton icon="close" label={strings().ui.cancel} onClick={cancelRemote} disabled={isChecking} />
            </div>
            {tailscale && pending ? (
              <Approval
                key={pending.id}
                request={pending}
                bots={sharedBots(view.bots, target.botIds)}
                localPermissions={target.permissions ?? []}
                answer={(value) => run(bridge.answer(pending.id, value))}
              />
            ) : tailscale && view.invitation ? (
              <div className="space-y-4">
                <p className="text-sm text-soft">{words.remoteScan}</p>
                <Invitation text={view.invitation} cancel={cancelRemote} />
                <dl className="rounded-lg border border-line bg-surface p-4 text-sm">
                  <dt className="text-soft">{words.remoteAddress}</dt>
                  <dd className="font-mono select-text">{tailscale.host}</dd>
                  <dt className="mt-2 text-soft">{words.fingerprint}</dt>
                  <dd className="font-mono break-all select-text">{tailscale.pin}</dd>
                </dl>
              </div>
            ) : (
              <div className="space-y-4 text-sm leading-relaxed">
                <div>
                  <p>{words.remoteSetup}</p>
                  <a
                    href="https://tailscale.com/download"
                    target="_blank"
                    rel="noreferrer"
                    className="mt-1 inline-flex items-center gap-1 text-accent hover:underline"
                  >
                    {words.downloadTailscale}
                    <Icon name="arrowUpRight" size={14} />
                  </a>
                </div>
                <p>{words.remoteLimit}</p>
                <div className="flex items-start gap-2 rounded-lg bg-accent/5 p-4 text-soft">
                  <Icon name="lock" size={18} />
                  <p>{words.remotePrivacy}</p>
                </div>
                {target.remote && <p>{words.remoteReplace}</p>}
                <div className="flex justify-end gap-2">
                  <Button onClick={cancelRemote} disabled={isChecking}>
                    {strings().ui.cancel}
                  </Button>
                  <PrimaryButton onClick={() => run(inviteRemote(target.id))} disabled={isChecking}>
                    {isChecking ? words.checking : words.generateRemote}
                  </PrimaryButton>
                </div>
              </div>
            )}
            {error}
          </Dialog>
        )}
      </AnimatePresence>
    </SettingsPage>
  )
}

function Invitation({ text, cancel }: { text: string; cancel: () => void }) {
  const words = strings().devices.mobile
  const [copied, copy] = useCopy()
  return (
    <div className="flex flex-wrap items-center gap-5">
      <QrCode text={text} size={156} label={words.qr} />
      <div className="min-w-0 flex-1 basis-60">
        <p className="text-sm text-soft">{words.instructions}</p>
        <p className="my-3 font-mono text-xs break-all select-text">{text}</p>
        <div className="flex flex-wrap gap-2">
          <Button onClick={() => copy(text)}>{copied ? COPIED_LABEL[copied] : words.copy}</Button>
          <Button onClick={cancel}>{words.cancel}</Button>
        </div>
      </div>
    </div>
  )
}

interface Props {
  request: NonNullable<MobileView['pending']>
  bots: MobileView['bots']
  localPermissions?: Permissions
  answer: (value: Parameters<MobileBridge['answer']>[1]) => void
}

function Approval({ request, bots, answer, localPermissions }: Props) {
  const words = strings().devices.mobile
  const [checked, setPermissions] = useState<Permissions>([])
  const isRemote = localPermissions !== undefined
  const supported: Permissions = ['read', 'send', 'stopReply', 'stopTask', 'decide']
  if (request.canHandoff) supported.push('handoff')
  if (request.canWork) supported.push(...extraPermissions)
  const choices = localPermissions ? supported.filter((choice) => localPermissions.includes(choice)) : supported
  const canChoose = request.canChoose && choices.length > 0
  const available = choices.filter((choice) => request.recipient || (choice !== 'send' && choice !== 'handoff'))
  const permissions = checked.filter((choice) => available.includes(choice))
  const [code, setCode] = useState('')
  const [selected, setSelected] = useState<ReadonlySet<string>>(() => new Set())
  const allIds = bots.map((bot) => bot.id)
  const botIds = allIds.filter((id) => selected.has(id))
  const hasAllBots = botIds.length === bots.length
  const hasAllPermissions = available.every((choice) => permissions.includes(choice))
  const isAll = hasAllBots && hasAllPermissions
  const canSelectAll = request.canBatch || bots.length <= MAX_MOBILE_THREADS
  const isOverLimit = !request.canBatch && permissions.length > 0 && botIds.length > MAX_MOBILE_THREADS
  const reason = isOverLimit
    ? words.tooManyBots(botIds.length, MAX_MOBILE_THREADS)
    : !botIds.length
      ? words.chooseBot
      : code.length !== 6
        ? words.enterCode
        : null
  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-2">
        <p className="text-md font-semibold break-all">
          <bdi>{request.phone}</bdi> {canChoose ? words.requestAccess : words.request}
        </p>
        {canChoose && canSelectAll && (
          <Button
            disabled={!bots.length}
            onClick={() => {
              setSelected(new Set(isAll ? [] : allIds))
              setPermissions(isAll ? [] : available)
            }}
          >
            {isAll ? words.clearAll : words.selectAll}
          </Button>
        )}
      </div>
      <p className="mt-1 text-sm text-soft">
        {isRemote && request.canChoose
          ? canChoose
            ? words.remoteScope
            : words.remoteNames
          : request.canChoose
            ? words.scope
            : words.choose}
      </p>
      {canChoose && !canSelectAll && <p className="mt-1 text-sm">{words.legacyLimit(MAX_MOBILE_THREADS)}</p>}
      <div className="mt-3 flex flex-wrap items-center justify-between gap-2 text-sm">
        <span>{words.selectedBots(botIds.length, bots.length)}</span>
        <Button disabled={!bots.length} onClick={() => setSelected(new Set(hasAllBots ? [] : allIds))}>
          {hasAllBots ? words.clearBots : words.selectBots}
        </Button>
      </div>
      <div className="mt-2 mb-3 grid max-h-40 grid-cols-2 gap-2 overflow-y-auto">
        {bots.map(({ id, name }) => (
          <label key={id} className="flex min-w-0 items-start gap-2 text-sm">
            <input
              type="checkbox"
              className="mt-1 shrink-0 accent-accent"
              checked={selected.has(id)}
              onChange={(event) =>
                setSelected(new Set(event.target.checked ? [...botIds, id] : botIds.filter((other) => other !== id)))
              }
            />
            <span className="wrap-anywhere">{name}</span>
          </label>
        ))}
      </div>
      {canChoose && (
        <div className="mb-3 grid gap-1 text-sm">
          <div className="flex flex-wrap items-center justify-between gap-2">
            {(choices.includes('send') || choices.includes('handoff')) && (
              <bdi className="break-all text-soft">
                {request.recipient ?? (isRemote ? words.remoteNoModel : words.noModel)}
              </bdi>
            )}
            <Button onClick={() => setPermissions(hasAllPermissions ? [] : available)}>
              {hasAllPermissions ? words.clearPermissions : words.selectPermissions}
            </Button>
          </div>
          {choices.map((choice) => (
            <label key={choice} className="flex items-start gap-2 py-0.5">
              <input
                type="checkbox"
                className="mt-1 shrink-0 accent-accent"
                checked={permissions.includes(choice)}
                disabled={(choice !== 'read' && !permissions.includes('read')) || !available.includes(choice)}
                onChange={(event) =>
                  setPermissions(
                    event.target.checked
                      ? [...permissions, choice]
                      : choice === 'read'
                        ? []
                        : permissions.filter((item) => item !== choice),
                  )
                }
              />
              {words[choice]}
            </label>
          ))}
        </div>
      )}
      <p
        id="mobile-approval-hint"
        role="status"
        data-error={isOverLimit}
        className="mb-2 text-sm text-soft data-[error=true]:text-danger"
      >
        {reason ?? words.selection(botIds.length, permissions.length)}
      </p>
      <div className="flex flex-wrap items-center gap-2">
        <input
          className="h-8 min-w-0 flex-1 basis-48 rounded-md border border-line px-3 text-sm"
          aria-label={words.code}
          placeholder={words.code}
          inputMode="numeric"
          autoComplete="off"
          maxLength={6}
          value={code}
          onChange={(event) => setCode(event.target.value.replace(/\D/g, ''))}
        />
        <Button onClick={() => answer(null)}>{words.deny}</Button>
        <PrimaryButton
          aria-describedby="mobile-approval-hint"
          disabled={reason !== null}
          onClick={() => answer({ code, botIds, ...(permissions.length ? { permissions } : {}) })}
        >
          {isRemote ? words.approveRemote : permissions.length ? words.approve : words.allow}
        </PrimaryButton>
      </div>
    </div>
  )
}
