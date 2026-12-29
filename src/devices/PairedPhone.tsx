import { AnimatePresence } from 'motion/react'
import { useState } from 'react'
import type { MobileBridge, MobileView } from '../../shared/mobile'
import type { Permissions } from '../../shared/mobileSession'
import { strings } from '../../shared/strings'
import { ipcErrorMessage } from '../ipcErrorMessage'
import { Button, PrimaryButton } from '../ui/Button'
import { Collapsible } from '../ui/Collapsible'
import { ConfirmDialog } from '../ui/ConfirmDialog'
import { Icon } from '../ui/Icon'

interface PhoneProps {
  phone: MobileView['phones'][number]
  bots: MobileView['bots']
  bridge: MobileBridge
  isOn: boolean
  canInvite: boolean
  onSetup: () => void
}

export function PairedPhone({ phone, bots, bridge, isOn, canInvite, onSetup }: PhoneProps) {
  const words = strings().devices.mobile
  const [expanded, setExpanded] = useState<'local' | 'remote' | null>(null)
  const [isRemoving, setIsRemoving] = useState(false)
  const [failure, setFailure] = useState<string | null>(null)
  const isOpen = expanded === 'local'
  const permissions = phone.permissions ?? []
  const shared = sharedBots(bots, phone.botIds)
  const run = (task: Promise<void>) => {
    setFailure(null)
    task.catch((error) => setFailure(ipcErrorMessage(error)))
  }
  return (
    <article aria-label={phone.phone} className="px-5 py-4">
      <div className="flex flex-wrap items-center gap-3">
        <div className="flex min-w-0 flex-1 basis-48 items-center gap-3">
          <span className="grid size-9 shrink-0 place-items-center rounded-md bg-bubble text-soft">
            <Icon name="phone" size={20} />
          </span>
          <div className="min-w-0">
            <div className="flex flex-wrap items-center gap-x-2">
              <bdi className="text-md font-medium wrap-anywhere">{phone.phone}</bdi>
              <span className="flex items-center gap-1.5 text-xs text-soft">
                <span
                  data-online={phone.isOnline || phone.remote?.isOnline || undefined}
                  className="size-1.5 rounded-full bg-hover data-online:bg-online"
                />
                {phone.remote?.isOnline ? words.remoteConnected : phone.isOnline ? words.online : words.offline}
              </span>
            </div>
            <p className="mt-0.5 text-xs text-soft">
              {phone.remote && <span>{words.localGrant} · </span>}
              {words.grant(shared.length, permissions.length)}
              {permissions.includes('execute') && ' · ' + words.executionOn}
            </p>
          </div>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <Button
            aria-expanded={isOpen}
            className="flex items-center gap-1"
            onClick={() => setExpanded(isOpen ? null : 'local')}
          >
            {words.manage}
            <span data-open={isOpen || undefined} className="text-soft transition-transform data-open:rotate-180">
              <Icon name="down" size={14} />
            </span>
          </Button>
          <Button onClick={() => setIsRemoving(true)}>{words.revoke}</Button>
        </div>
      </div>
      <Collapsible isOpen={isOpen}>
        <PhoneAccess
          bots={shared}
          phone={phone.phone}
          botIds={phone.botIds}
          permissions={permissions}
          onGrantExecution={(ids) => run(bridge.grantExecution(phone.id, ids))}
          onRestrict={(next) => run(bridge.restrict(phone.id, next))}
        />
        {phone.remote && <p className="mt-2 text-xs text-soft">{words.remoteLimit}</p>}
      </Collapsible>
      {phone.remote ? (
        <RemoteAccess
          key={phone.remote.id}
          remote={phone.remote}
          phone={phone.phone}
          localPermissions={permissions}
          bots={shared}
          bridge={bridge}
          isOn={isOn}
          canInvite={canInvite}
          onSetup={onSetup}
          isOpen={expanded === 'remote'}
          onToggle={() => setExpanded(expanded === 'remote' ? null : 'remote')}
        />
      ) : (
        isOn && (
          <div className="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-lg bg-accent/5 p-4">
            <div className="min-w-0 flex-1 basis-56">
              <h4 className="flex items-center gap-2 text-md font-semibold">
                <Icon name="lock" size={16} />
                {words.tailscale}
              </h4>
              <p className="mt-1 text-sm text-soft">{words.remoteIntro}</p>
            </div>
            <PrimaryButton disabled={!canInvite || !shared.length} onClick={onSetup}>
              {words.setupRemote}
            </PrimaryButton>
          </div>
        )
      )}
      {failure && (
        <p role="alert" className="mt-2 text-sm text-danger">
          {failure}
        </p>
      )}
      <AnimatePresence>
        {isRemoving && (
          <ConfirmDialog
            title={words.revoking}
            body={phone.remote ? words.revokeBoth(phone.phone) : words.notice(phone.phone)}
            confirmLabel={words.revoke}
            onConfirm={() => run(bridge.revoke(phone.id))}
            onClose={() => setIsRemoving(false)}
          />
        )}
      </AnimatePresence>
    </article>
  )
}

export function sharedBots(bots: MobileView['bots'], ids: string[]) {
  const allowed = new Set(ids)
  return bots.filter((bot) => allowed.has(bot.id))
}

interface RemoteProps extends Omit<PhoneProps, 'phone'> {
  phone: string
  remote: NonNullable<PhoneProps['phone']['remote']>
  localPermissions: Permissions
  isOpen: boolean
  onToggle: () => void
}

function RemoteAccess({
  remote,
  phone,
  localPermissions,
  bots,
  bridge,
  isOn,
  canInvite,
  onSetup,
  isOpen,
  onToggle,
}: RemoteProps) {
  const words = strings().devices.mobile
  const [confirm, setConfirm] = useState<'pause' | 'revoke' | 'grant' | null>(null)
  const [failure, setFailure] = useState<string | null>(null)
  const shared = sharedBots(bots, remote.botIds)
  const permissions = remote.permissions ?? []
  const ordinary = localPermissions.filter((item) => item !== 'execute')
  const canGrant = ordinary.some((item) => !permissions.includes(item))
  const canRetry = isOn && remote.isEnabled && !remote.isAvailable
  const state = !isOn
    ? words.remoteOff
    : !remote.isEnabled
      ? words.remotePaused
      : canRetry
        ? words.remoteDisconnected
        : remote.isOnline
          ? words.remoteConnected
          : words.remoteReady
  const run = (task: Promise<void>) => {
    setFailure(null)
    task.catch((error) => setFailure(ipcErrorMessage(error)))
  }
  const isPausing = confirm === 'pause'
  return (
    <div className="mt-4 rounded-lg bg-accent/5 p-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h4 className="flex items-center gap-2 text-md font-semibold">
          <Icon name="lock" size={16} />
          {words.tailscale}
        </h4>
        <span className="text-xs text-soft">{state}</span>
      </div>
      <p className="mt-1 text-sm text-soft">
        {words.grant(shared.length, permissions.length)}
        {permissions.includes('execute') && ' · ' + words.executionOn}
      </p>
      {isOn && remote.isEnabled && remote.isAvailable && !remote.isOnline && (
        <p className="mt-1 text-xs text-soft">{words.remoteTest}</p>
      )}
      <div className="mt-3 flex flex-wrap items-center gap-2">
        <Button aria-expanded={isOpen} onClick={onToggle}>
          {words.remoteManage}
        </Button>
        {isOn && (!remote.isEnabled || canRetry) && (
          <Button onClick={() => run(bridge.setRemoteEnabled(remote.id, true))}>
            {canRetry ? words.retryRemote : words.resumeRemote}
          </Button>
        )}
        {isOn && remote.isEnabled && <Button onClick={() => setConfirm('pause')}>{words.pauseRemote}</Button>}
      </div>
      <Collapsible isOpen={isOpen}>
        {canGrant && (
          <div className="mt-3">
            <PrimaryButton onClick={() => setConfirm('grant')}>{words.grantRemote}</PrimaryButton>
          </div>
        )}
        <PhoneAccess
          bots={shared}
          phone={phone}
          botIds={remote.botIds}
          permissions={permissions}
          localPermissions={localPermissions}
          onGrantExecution={(ids) => run(bridge.grantExecution(remote.id, ids))}
          onRestrict={(next) => run(bridge.restrict(remote.id, next))}
          onRemoveBot={(id) =>
            run(
              bridge.restrict(
                remote.id,
                permissions,
                remote.botIds.filter((item) => item !== id),
              ),
            )
          }
        />
        <div className="mt-4 flex flex-wrap gap-2">
          {isOn && (
            <Button disabled={!canInvite || !bots.length} onClick={onSetup}>
              {words.remoteReissue}
            </Button>
          )}
          <Button className="text-danger" onClick={() => setConfirm('revoke')}>
            {words.revokeRemote}
          </Button>
        </div>
      </Collapsible>
      {failure && (
        <p role="alert" className="mt-2 text-sm text-danger">
          {failure}
        </p>
      )}
      <AnimatePresence>
        {confirm === 'grant' && canGrant && (
          <ConfirmDialog
            title={words.grantRemote}
            body={words.grantNotice(phone, remote.botIds.length, ordinary.length)}
            confirmLabel={words.confirmGrant}
            onConfirm={() => run(bridge.grantRemotePermissions(remote.id, ordinary))}
            onClose={() => setConfirm(null)}
          />
        )}
        {(isPausing || confirm === 'revoke') && (
          <ConfirmDialog
            title={isPausing ? words.remotePausing : words.revokingRemote}
            body={isPausing ? words.pauseNotice(phone) : words.remoteNotice(phone)}
            confirmLabel={isPausing ? words.pauseRemote : words.revokeRemote}
            onConfirm={() => run(isPausing ? bridge.setRemoteEnabled(remote.id, false) : bridge.revoke(remote.id))}
            onClose={() => setConfirm(null)}
          />
        )}
      </AnimatePresence>
    </div>
  )
}

interface AccessProps {
  bots: MobileView['bots']
  phone: string
  botIds: string[]
  permissions: Permissions
  localPermissions?: Permissions
  onGrantExecution: (botIds: string[]) => void
  onRestrict: (permissions: Permissions) => void
  onRemoveBot?: (botId: string) => void
}

function PhoneAccess({
  bots,
  phone,
  botIds,
  permissions,
  localPermissions,
  onGrantExecution,
  onRestrict,
  onRemoveBot,
}: AccessProps) {
  const words = strings().devices.mobile
  const [confirmedBots, setConfirmedBots] = useState<string[] | null>(null)
  const hasExecution = permissions.includes('execute')
  const canGrant = permissions.includes('send') && (!localPermissions || localPermissions.includes('execute'))
  const title = localPermissions ? words.grantRemoteExecution : words.grantExecution
  return (
    <div className="mt-4 space-y-4 border-t border-line pt-4 text-sm">
      {!hasExecution && (
        <div className="flex flex-wrap items-center gap-2">
          {canGrant && <Button onClick={() => setConfirmedBots(botIds)}>{title}</Button>}
          <p className="min-w-0 flex-1 basis-48 text-xs text-soft">
            {canGrant
              ? words.executionHint
              : localPermissions && !localPermissions.includes('execute')
                ? words.executionNeedsLocal
                : words.executionNeedsSend}
          </p>
        </div>
      )}
      <AnimatePresence>
        {confirmedBots && canGrant && !hasExecution && (
          <ConfirmDialog
            title={title}
            body={words.executionNotice(
              phone,
              localPermissions ? words.tailscale : words.localGrant,
              confirmedBots.length,
            )}
            confirmLabel={words.confirmExecution}
            onConfirm={() => onGrantExecution(confirmedBots)}
            onClose={() => setConfirmedBots(null)}
          />
        )}
      </AnimatePresence>
      {onRemoveBot && <p className="text-xs text-soft">{words.remoteRestrict}</p>}
      {permissions.length > 0 && (
        <fieldset className="min-w-0">
          <legend className="font-medium">{words.access}</legend>
          {!onRemoveBot && <p className="mt-1 mb-2 text-xs text-soft">{words.restrictHint}</p>}
          {permissions.map((permission) => (
            <label key={permission} className="flex items-start gap-2.5 py-1">
              <input
                type="checkbox"
                className="mt-1 shrink-0 accent-accent focus-visible:ring-2 focus-visible:ring-accent"
                checked
                onChange={() =>
                  onRestrict(
                    permission === 'read'
                      ? []
                      : permissions.filter(
                          (item) => item !== permission && !(permission === 'send' && item === 'execute'),
                        ),
                  )
                }
              />
              {permission === 'send' && hasExecution ? words.sendWithExecution : words[permission]}
            </label>
          ))}
        </fieldset>
      )}
      <div>
        <h4 className="mb-2 font-medium">{words.sharedBots}</h4>
        {bots.length ? (
          <ul className="grid max-h-40 grid-cols-2 gap-x-4 gap-y-1 overflow-y-auto text-soft">
            {bots.map((bot) => (
              <li key={bot.id} className="wrap-anywhere">
                {onRemoveBot ? (
                  <label className="flex min-w-0 items-start gap-2.5">
                    <input
                      type="checkbox"
                      className="mt-1 shrink-0 accent-accent disabled:opacity-40"
                      checked
                      disabled={bots.length === 1}
                      onChange={() => onRemoveBot(bot.id)}
                    />
                    <bdi>{bot.name}</bdi>
                  </label>
                ) : (
                  <bdi>{bot.name}</bdi>
                )}
              </li>
            ))}
          </ul>
        ) : (
          <p className="text-soft">{words.noBots}</p>
        )}
      </div>
    </div>
  )
}
