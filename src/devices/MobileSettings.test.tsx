import { cleanup, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, expect, it, vi } from 'vitest'
import { setLanguage } from '../../shared/language'
import type { MobileView } from '../../shared/mobile'
import type { Permissions } from '../../shared/mobileSession'
import { MobileSettings } from './MobileSettings'

afterEach(() => {
  cleanup()
  setLanguage('zh')
})

const allPermissions: Permissions = [
  'read',
  'send',
  'stopReply',
  'stopTask',
  'decide',
  'handoff',
  'history',
  'core',
  'materials',
  'amend',
  'routines',
  'reports',
  'web',
  'team',
]

const bots = Array.from({ length: 9 }, (_, index) => ({ id: 'bot' + index, name: 'Bot ' + index }))

async function requestAccess(options: Partial<NonNullable<MobileView['pending']>> = {}) {
  const user = userEvent.setup()
  const answer = vi.fn(async () => {})
  const bridge = {
    answer,
    read: async () => ({
      isOn: true,
      invitation: null,
      pending: {
        id: 'request',
        phone: 'Phone',
        canChoose: true,
        canHandoff: true,
        recipient: 'example.org',
        ...options,
      },
      phones: [],
      bots,
    }),
    setEnabled: vi.fn(),
    cancel: vi.fn(),
    invite: vi.fn(),
    inviteRemote: vi.fn(),
    grantRemotePermissions: vi.fn(),
    grantExecution: vi.fn(),
    setRemoteEnabled: vi.fn(),
    restrict: vi.fn(),
    revoke: vi.fn(),
    subscribe: () => () => {},
  }
  render(<MobileSettings bridge={bridge} />)
  const allow = await screen.findByRole('button', { name: '允许查看' })
  return { user, answer, allow }
}

it('requires a code and a deliberate per-bot choice on the computer', async () => {
  const { user, answer, allow } = await requestAccess()
  expect(allow).toBeDisabled()
  await user.type(screen.getByLabelText('手机上的 6 位核对码'), '123456')
  expect(allow).toBeDisabled()
  await user.click(screen.getByRole('checkbox', { name: 'Bot 0' }))
  const send = screen.getByRole('checkbox', { name: '发给电脑主模型（仅聊天，不启动任务或调用工具）' })
  const handoff = screen.getByRole('checkbox', { name: '接受手机委托的纯文字任务' })
  expect(handoff).toBeDisabled()
  expect(send).toBeDisabled()
  const read = screen.getByRole('checkbox', { name: '查看近期对话、任务与问题' })
  await user.click(read)
  await user.click(send)
  expect(handoff).not.toBeChecked()
  await user.click(handoff)
  await user.click(read)
  expect(send).not.toBeChecked()
  await user.click(allow)
  expect(answer).toHaveBeenCalledWith('request', { code: '123456', botIds: ['bot0'] })
})

it('explains the limit next to approval and enables it as soon as the extra bot is unchecked', async () => {
  const { user, answer, allow } = await requestAccess({ canWork: true })
  await user.type(screen.getByLabelText('手机上的 6 位核对码'), '123456')
  for (const bot of bots) await user.click(screen.getByRole('checkbox', { name: bot.name }))
  expect(allow).toBeEnabled()
  await user.click(screen.getByRole('checkbox', { name: '查看近期对话、任务与问题' }))
  expect(allow).toBeDisabled()
  expect(allow).toHaveAccessibleDescription(/已选 9 个 Bot.*最多.*8 个.*取消勾选 1 个/)
  await user.click(screen.getByRole('checkbox', { name: 'Bot 0' }))
  expect(allow).toBeEnabled()
  expect(screen.queryByText(/取消勾选 1 个/)).not.toBeInTheDocument()
  await user.click(allow)
  expect(answer).toHaveBeenCalledWith('request', {
    code: '123456',
    botIds: bots.slice(1).map((bot) => bot.id),
    permissions: ['read'],
  })
})

it('selects and clears all bot names without granting any actions', async () => {
  const { user, answer, allow } = await requestAccess({ canChoose: false, canHandoff: false })
  await user.click(screen.getByRole('button', { name: '全选 Bot' }))
  expect(screen.getAllByRole('checkbox', { checked: true })).toHaveLength(bots.length)
  expect(allow).toBeDisabled()
  await user.click(screen.getByRole('button', { name: '取消全选 Bot' }))
  expect(screen.queryAllByRole('checkbox', { checked: true })).toHaveLength(0)
  await user.type(screen.getByLabelText('手机上的 6 位核对码'), '123456')
  await user.click(screen.getByRole('button', { name: '全选 Bot' }))
  await user.click(allow)
  expect(answer).toHaveBeenCalledWith('request', { code: '123456', botIds: bots.map((bot) => bot.id) })
})

it('selects only actions available for this phone and model and allows individual changes', async () => {
  const { user, answer, allow } = await requestAccess({ recipient: null })
  await user.click(screen.getByRole('checkbox', { name: 'Bot 1' }))
  await user.click(screen.getByRole('button', { name: '全选权限' }))
  expect(screen.getByRole('checkbox', { name: '发给电脑主模型（仅聊天，不启动任务或调用工具）' })).not.toBeChecked()
  expect(screen.getByRole('checkbox', { name: '接受手机委托的纯文字任务' })).not.toBeChecked()
  await user.click(screen.getByRole('button', { name: '取消全选权限' }))
  expect(screen.getAllByRole('checkbox', { checked: true })).toHaveLength(1)
  await user.click(screen.getByRole('button', { name: '全选权限' }))
  await user.click(screen.getByRole('checkbox', { name: '停止回复' }))
  await user.type(screen.getByLabelText('手机上的 6 位核对码'), '123456')
  expect(answer).not.toHaveBeenCalled()
  await user.click(allow)
  expect(answer).toHaveBeenCalledWith('request', {
    code: '123456',
    botIds: ['bot1'],
    permissions: ['read', 'stopTask', 'decide'],
  })
})

it('selects every bot and supported permission in one click but still requires the code and confirmation', async () => {
  const { user, answer, allow } = await requestAccess({ canWork: true, canBatch: true })
  await user.click(screen.getByRole('button', { name: '全选 Bot 和权限' }))
  expect(screen.getAllByRole('checkbox', { checked: true })).toHaveLength(bots.length + 14)
  expect(allow).toBeDisabled()
  await user.type(screen.getByLabelText('手机上的 6 位核对码'), '123456')
  expect(allow).toBeEnabled()
  expect(answer).not.toHaveBeenCalled()
  await user.click(allow)
  expect(answer).toHaveBeenCalledWith('request', {
    code: '123456',
    botIds: bots.map((bot) => bot.id),
    permissions: allPermissions,
  })
})

function pairedPhone() {
  const user = userEvent.setup()
  const restrict = vi.fn(async () => {})
  const revoke = vi.fn(async () => {})
  const shared = Array.from({ length: 201 }, (_, index) => ({ id: 'id' + index, name: 'Shared assistant ' + index }))
  const view: MobileView = {
    isOn: true,
    pending: null,
    invitation: null,
    bots: shared,
    phones: [
      {
        id: 'first',
        phone: 'Android',
        isOnline: true,
        botIds: shared.map((bot) => bot.id),
        permissions: ['read', 'send'],
      },
      { id: 'second', phone: 'iPhone', isOnline: false, botIds: [shared[0].id] },
    ],
  }
  render(
    <MobileSettings
      bridge={{
        read: async () => view,
        subscribe: () => () => {},
        setEnabled: vi.fn(),
        invite: vi.fn(),
        inviteRemote: vi.fn(),
        grantRemotePermissions: vi.fn(),
        grantExecution: vi.fn(),
        setRemoteEnabled: vi.fn(),
        cancel: vi.fn(),
        answer: vi.fn(),
        restrict,
        revoke,
      }}
    />,
  )
  return { user, restrict, revoke }
}

it('summarizes large grants and reveals all shared names and permissions only for the chosen phone', async () => {
  const { user, restrict } = pairedPhone()
  const phone = within(await screen.findByRole('article', { name: 'Android' }))
  expect(phone.getByText('201 个 Bot · 2 项权限')).toBeInTheDocument()
  expect(phone.queryByText(/Shared assistant/)).not.toBeInTheDocument()
  const manage = phone.getByRole('button', { name: '管理', expanded: false })
  await user.click(manage)
  expect(phone.getAllByRole('listitem')).toHaveLength(201)
  await waitFor(() => expect(phone.getByText('Shared assistant 200')).toBeVisible())
  await user.click(phone.getByRole('checkbox', { name: '发给电脑主模型（仅聊天，不启动任务或调用工具）' }))
  expect(restrict).toHaveBeenCalledWith('first', ['read'])
  await user.click(manage)
  await waitFor(() => expect(phone.queryByRole('checkbox')).not.toBeInTheDocument())
})

it('clears the dependent permissions together when read access is removed', async () => {
  const { user, restrict } = pairedPhone()
  const phone = within(await screen.findByRole('article', { name: 'Android' }))
  await user.click(phone.getByRole('button', { name: '管理' }))
  await user.click(phone.getByRole('checkbox', { name: '查看近期对话、任务与问题' }))
  expect(restrict).toHaveBeenCalledWith('first', [])
})

it('shows names-only access offline and revokes just that phone after confirmation', async () => {
  const { user, revoke } = pairedPhone()
  const phone = within(await screen.findByRole('article', { name: 'iPhone' }))
  expect(phone.getByText('离线')).toBeVisible()
  await user.click(phone.getByRole('button', { name: '管理' }))
  await waitFor(() => expect(phone.getByText('Shared assistant 0')).toBeVisible())
  expect(phone.queryByRole('checkbox')).not.toBeInTheDocument()
  await user.click(phone.getByRole('button', { name: '撤销授权' }))
  expect(revoke).not.toHaveBeenCalled()
  const dialog = screen.getByRole('dialog')
  expect(dialog).toHaveTextContent('iPhone')
  await user.click(within(dialog).getByRole('button', { name: '撤销授权' }))
  expect(revoke).toHaveBeenCalledWith('second')
})

const phone: MobileView['phones'][number] = {
  id: 'paired',
  phone: 'iPhone',
  isOnline: true,
  botIds: ['bot0', 'bot2'],
  permissions: ['read', 'send', 'handoff', 'materials'],
}
const remote = {
  id: 'remote',
  botIds: ['bot0', 'bot2'],
  permissions: ['read', 'send'],
  isOnline: true,
  isEnabled: true,
  isAvailable: true,
} satisfies NonNullable<typeof phone.remote>
const tailscale = { phoneId: phone.id, host: '100.91.22.17', pin: 'Y'.repeat(43) }
const pending = {
  id: 'pair',
  phone: phone.phone,
  canBatch: true,
  canChoose: true,
  canHandoff: true,
  canWork: true,
  recipient: 'example.org',
}

function remoteSettings(options: Partial<MobileView> = {}) {
  const user = userEvent.setup()
  const view: MobileView = { isOn: true, invitation: null, pending: null, phones: [phone], bots, ...options }
  const bridge = {
    read: async () => view,
    subscribe: () => () => {},
    invite: vi.fn(),
    cancel: vi.fn(async () => {}),
    answer: vi.fn(async () => {}),
    inviteRemote: vi.fn(async (_id: string) => {}),
    grantRemotePermissions: vi.fn(async () => {}),
    grantExecution: vi.fn(async () => {}),
    setEnabled: vi.fn(),
    setRemoteEnabled: vi.fn(async () => {}),
    restrict: vi.fn(async () => {}),
    revoke: vi.fn(async () => {}),
  }
  render(<MobileSettings bridge={bridge} />)
  return { user, bridge }
}

it('requires a separate local confirmation for the named phone and its shared bots', async () => {
  const { user, bridge } = remoteSettings({ phones: [{ ...phone, remote }] })
  await user.click(await screen.findByRole('button', { name: '管理远程权限' }))
  expect(screen.getByText(/先在局域网开启电脑执行/)).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: '开启远程电脑执行' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: '管理' }))
  await user.click(screen.getByRole('button', { name: '开启电脑执行' }))
  const dialog = screen.getByRole('dialog')
  expect(dialog).toHaveTextContent(/iPhone.*局域网.*2 个 Bot/)
  expect(dialog).toHaveTextContent(/命令.*文件.*联网.*其他 Bot.*模型.*费用/)
  expect(bridge.grantExecution).not.toHaveBeenCalled()
  await user.click(within(dialog).getByRole('button', { name: '确认开启' }))
  expect(bridge.grantExecution).toHaveBeenCalledExactlyOnceWith(phone.id, phone.botIds)
})

it('keeps execution separate from remote permission copying and confirms the remote scope only', async () => {
  const { user, bridge } = remoteSettings({
    phones: [{ ...phone, permissions: [...allPermissions, 'execute'], remote: { ...remote, botIds: ['bot2'] } }],
  })
  await user.click(await screen.findByRole('button', { name: '管理远程权限' }))
  await user.click(screen.getByRole('button', { name: '使用全部局域网权限' }))
  const copy = screen.getByRole('dialog')
  expect(copy).toHaveTextContent(/14 项权限.*电脑执行/)
  await user.click(within(copy).getByRole('button', { name: '确认授权' }))
  expect(bridge.grantRemotePermissions).toHaveBeenCalledWith(remote.id, allPermissions)
  await waitFor(() => expect(screen.queryByRole('dialog')).not.toBeInTheDocument())
  await user.click(screen.getByRole('button', { name: '开启远程电脑执行' }))
  const grant = screen.getByRole('dialog')
  expect(grant).toHaveTextContent(/iPhone.*Tailscale.*1 个 Bot/)
  expect(bridge.grantExecution).not.toHaveBeenCalled()
  await user.click(within(grant).getByRole('button', { name: '确认开启' }))
  expect(bridge.grantExecution).toHaveBeenCalledExactlyOnceWith(remote.id, ['bot2'])
})

it('can withdraw execution on its own or together with send access', async () => {
  const { user, bridge } = remoteSettings({ phones: [{ ...phone, permissions: ['read', 'send', 'execute'] }] })
  await user.click(await screen.findByRole('button', { name: '管理' }))
  expect(screen.queryByRole('button', { name: '开启电脑执行' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('checkbox', { name: /电脑执行/ }))
  expect(bridge.restrict).toHaveBeenLastCalledWith(phone.id, ['read', 'send'])
  await user.click(screen.getByRole('checkbox', { name: /发送消息/ }))
  expect(bridge.restrict).toHaveBeenLastCalledWith(phone.id, ['read'])
})

it('starts remote pairing only from the selected phone and explains Tailscale setup errors', async () => {
  const { user, bridge } = remoteSettings({ phones: [{ ...phone, id: 'other', phone: 'Android' }, phone] })
  const target = within(await screen.findByRole('article', { name: 'iPhone' }))
  await user.click(target.getByRole('button', { name: '设置远程访问' }))
  const dialog = within(screen.getByRole('dialog'))
  await waitFor(() => expect(dialog.getByText(/同一 Wi-Fi/)).toBeVisible())
  expect(dialog.getByRole('link', { name: '下载 Tailscale' })).toHaveAttribute('href', 'https://tailscale.com/download')
  expect(bridge.inviteRemote).not.toHaveBeenCalled()
  bridge.inviteRemote.mockRejectedValueOnce(new Error('No Tailscale address'))
  await user.click(dialog.getByRole('button', { name: '生成配对邀请' }))
  expect(bridge.inviteRemote).toHaveBeenCalledWith('paired')
  expect(bridge.invite).not.toHaveBeenCalled()
  expect(await dialog.findByRole('alert')).toHaveTextContent('No Tailscale address')
})

it('shows the Tailscale destination and full fingerprint inside the one-time invitation', async () => {
  const { user, bridge } = remoteSettings({
    tailscale,
    invitation: ['NBT1', tailscale.host, tailscale.pin, 'a'.repeat(22)].join(' '),
  })
  const dialog = within(await screen.findByRole('dialog'))
  await waitFor(() => expect(dialog.getByText(tailscale.host)).toBeVisible())
  expect(dialog.getByText(tailscale.pin)).toBeVisible()
  expect(dialog.getByRole('img', { name: '手机 App 一次性邀请二维码' })).toBeVisible()
  await user.click(dialog.getByRole('button', { name: '取消邀请' }))
  expect(bridge.cancel).toHaveBeenCalledOnce()
})

it('starts with no remote access and offers only locally approved bots and permissions', async () => {
  const { user, bridge } = remoteSettings({ tailscale, pending })
  const dialog = within(await screen.findByRole('dialog'))
  expect(dialog.getAllByRole('checkbox')).toHaveLength(6)
  expect(dialog.getByRole('checkbox', { name: '接受手机委托的纯文字任务' })).toBeDisabled()
  expect(dialog.getByRole('checkbox', { name: /查看资料库/ })).toBeDisabled()
  expect(dialog.queryByRole('checkbox', { name: '停止任务' })).not.toBeInTheDocument()
  expect(dialog.queryAllByRole('checkbox', { checked: true })).toHaveLength(0)
  expect(dialog.queryByRole('checkbox', { name: 'Bot 1' })).not.toBeInTheDocument()
  const allow = dialog.getByRole('button', { name: '允许远程访问' })
  expect(allow).toBeDisabled()
  await user.click(dialog.getByRole('checkbox', { name: 'Bot 2' }))
  const send = dialog.getByRole('checkbox', { name: '发给电脑主模型（仅聊天，不启动任务或调用工具）' })
  expect(send).toBeDisabled()
  await user.click(dialog.getByRole('checkbox', { name: '查看近期对话、任务与问题' }))
  await user.click(send)
  expect(allow).toBeDisabled()
  await user.type(dialog.getByLabelText('手机上的 6 位核对码'), '123456')
  await user.click(allow)
  expect(bridge.answer).toHaveBeenCalledWith('pair', {
    code: '123456',
    botIds: ['bot2'],
    permissions: ['read', 'send'],
  })
})

it('allows only the fourteen ordinary permissions when selecting all during remote pairing', async () => {
  const { user, bridge } = remoteSettings({
    tailscale,
    pending,
    phones: [{ ...phone, permissions: [...allPermissions, 'execute'] }],
  })
  const dialog = within(await screen.findByRole('dialog'))
  await user.click(dialog.getByRole('button', { name: '全选 Bot 和权限' }))
  expect(dialog.getAllByRole('checkbox', { checked: true })).toHaveLength(16)
  expect(dialog.getByRole('checkbox', { name: /置顶和分组/ })).toBeChecked()
  const confirm = dialog.getByRole('button', { name: '允许远程访问' })
  expect(confirm).toBeDisabled()
  await user.type(dialog.getByLabelText('手机上的 6 位核对码'), '123456')
  expect(bridge.answer).not.toHaveBeenCalled()
  await user.click(confirm)
  expect(bridge.answer).toHaveBeenCalledWith('pair', {
    code: '123456',
    botIds: phone.botIds,
    permissions: allPermissions,
  })
})

it('keeps unsupported actions out of remote approvals for older phones', async () => {
  const { user, bridge } = remoteSettings({
    tailscale,
    pending: { ...pending, canHandoff: false, canWork: false },
  })
  const dialog = within(await screen.findByRole('dialog'))
  await user.click(dialog.getByRole('button', { name: '全选 Bot 和权限' }))
  await user.type(dialog.getByLabelText('手机上的 6 位核对码'), '123456')
  await user.click(dialog.getByRole('button', { name: '允许远程访问' }))
  expect(bridge.answer).toHaveBeenCalledWith('pair', {
    code: '123456',
    botIds: phone.botIds,
    permissions: ['read', 'send'],
  })
})

it('does not offer reading or sending for a names-only local grant', async () => {
  const { user, bridge } = remoteSettings({ tailscale, pending, phones: [{ ...phone, permissions: [] }] })
  const dialog = within(await screen.findByRole('dialog'))
  expect(dialog.getAllByRole('checkbox')).toHaveLength(2)
  expect(dialog.queryByRole('button', { name: '全选权限' })).not.toBeInTheDocument()
  expect(dialog.queryByRole('button', { name: '全选 Bot 和权限' })).not.toBeInTheDocument()
  await user.click(dialog.getByRole('checkbox', { name: 'Bot 0' }))
  await user.type(dialog.getByLabelText('手机上的 6 位核对码'), '123456')
  await user.click(dialog.getByRole('button', { name: '允许远程访问' }))
  expect(bridge.answer).toHaveBeenCalledWith('pair', { code: '123456', botIds: ['bot0'] })
})

it('keeps sending disabled when the locally approved model is unavailable', async () => {
  const { user, bridge } = remoteSettings({ tailscale, pending: { ...pending, recipient: null } })
  const dialog = within(await screen.findByRole('dialog'))
  await user.click(dialog.getByRole('checkbox', { name: '查看近期对话、任务与问题' }))
  expect(dialog.getByRole('checkbox', { name: '发给电脑主模型（仅聊天，不启动任务或调用工具）' })).toBeDisabled()
  expect(dialog.getByRole('checkbox', { name: '接受手机委托的纯文字任务' })).toBeDisabled()
  expect(dialog.getByText(/请先在局域网重新配对/)).toBeInTheDocument()
  await user.click(dialog.getByRole('button', { name: '全选 Bot' }))
  await user.type(dialog.getByLabelText('手机上的 6 位核对码'), '123456')
  await user.click(dialog.getByRole('button', { name: '允许远程访问' }))
  expect(bridge.answer).toHaveBeenCalledWith('pair', {
    code: '123456',
    botIds: ['bot0', 'bot2'],
    permissions: ['read'],
  })
})

it('keeps the active LAN invitation until it is explicitly cancelled', async () => {
  const { bridge } = remoteSettings({ invitation: 'NB1 192.168.1.2 local invitation' })
  expect(await screen.findByRole('button', { name: '设置远程访问' })).toBeDisabled()
  expect(screen.queryByRole('dialog')).not.toBeInTheDocument()
  expect(bridge.inviteRemote).not.toHaveBeenCalled()
  expect(bridge.cancel).not.toHaveBeenCalled()
})

it('pauses and resumes only the remote grant', async () => {
  const { user, bridge } = remoteSettings({
    phones: [
      { ...phone, remote },
      {
        ...phone,
        phone: 'Android',
        id: 'second',
        remote: { ...remote, id: 'other', isOnline: false, isEnabled: false, isAvailable: false },
      },
    ],
  })
  expect(await screen.findByText('已暂停')).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: '重试连接' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: '暂停远程访问' }))
  expect(bridge.setRemoteEnabled).not.toHaveBeenCalled()
  await user.click(within(screen.getByRole('dialog')).getByRole('button', { name: '暂停远程访问' }))
  expect(bridge.setRemoteEnabled).toHaveBeenCalledWith('remote', false)
  await user.click(screen.getByRole('button', { name: '恢复远程访问' }))
  expect(bridge.setRemoteEnabled).toHaveBeenCalledWith('other', true)
  expect(bridge.setEnabled).not.toHaveBeenCalled()
})

it('can retry or pause an enabled grant when Tailscale goes offline', async () => {
  const { user, bridge } = remoteSettings({
    phones: [{ ...phone, remote: { ...remote, isOnline: false, isAvailable: false } }],
  })
  expect(await screen.findByText('Tailscale 未连接')).toBeInTheDocument()
  expect(screen.queryByText('已暂停')).not.toBeInTheDocument()
  expect(screen.queryByText(/将手机切到蜂窝网络/)).not.toBeInTheDocument()
  expect(screen.queryByRole('button', { name: '恢复远程访问' })).not.toBeInTheDocument()
  await user.click(screen.getByRole('button', { name: '重试连接' }))
  expect(bridge.setRemoteEnabled).toHaveBeenCalledWith('remote', true)
  await user.click(screen.getByRole('button', { name: '暂停远程访问' }))
  expect(bridge.setRemoteEnabled).toHaveBeenCalledTimes(1)
  await user.click(within(screen.getByRole('dialog')).getByRole('button', { name: '暂停远程访问' }))
  expect(bridge.setRemoteEnabled).toHaveBeenLastCalledWith('remote', false)
  expect(bridge.setEnabled).not.toHaveBeenCalled()
})

it('offers a cellular test when Tailscale is ready and the phone is still on LAN', async () => {
  remoteSettings({ phones: [{ ...phone, remote: { ...remote, isOnline: false } }] })
  expect(await screen.findByText('已开启')).toBeInTheDocument()
  expect(screen.getByText(/将手机切到蜂窝网络/)).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: '重试连接' })).not.toBeInTheDocument()
})

it('copies local permissions only after confirming the phone and current remote scope', async () => {
  const { user, bridge } = remoteSettings({
    phones: [{ ...phone, permissions: allPermissions, remote: { ...remote, botIds: ['bot0'] } }],
  })
  await user.click(await screen.findByRole('button', { name: '管理远程权限' }))
  await user.click(screen.getByRole('button', { name: '使用全部局域网权限' }))
  const dialog = screen.getByRole('dialog')
  expect(dialog).toHaveTextContent('iPhone')
  expect(dialog).toHaveTextContent('1 个 Bot')
  expect(dialog).toHaveTextContent('14 项权限')
  expect(dialog).toHaveTextContent(/历史.*资料库.*任务/)
  expect(bridge.grantRemotePermissions).not.toHaveBeenCalled()
  await user.click(within(dialog).getByRole('button', { name: '确认授权' }))
  expect(bridge.grantRemotePermissions).toHaveBeenCalledWith(remote.id, allPermissions)
  expect(bridge.restrict).not.toHaveBeenCalled()
  expect(bridge.inviteRemote).not.toHaveBeenCalled()
})

it('can cancel copying permissions without changing a partial remote grant in English', async () => {
  setLanguage('en')
  const { user, bridge } = remoteSettings({ phones: [{ ...phone, remote }] })
  await user.click(await screen.findByRole('button', { name: 'Manage remote access' }))
  await user.click(screen.getByRole('button', { name: 'Use all local permissions' }))
  const dialog = screen.getByRole('dialog')
  expect(dialog).toHaveTextContent('4 permissions')
  await user.click(within(dialog).getByRole('button', { name: 'Cancel' }))
  expect(bridge.grantRemotePermissions).not.toHaveBeenCalled()
})

it.each([{ permissions: remote.permissions }, { permissions: [] }])(
  'hides the copy action when remote already has all local permissions %j',
  async ({ permissions }) => {
    const { user } = remoteSettings({ phones: [{ ...phone, permissions, remote: { ...remote, permissions } }] })
    await user.click(await screen.findByRole('button', { name: '管理远程权限' }))
    expect(screen.queryByRole('button', { name: '使用全部局域网权限' })).not.toBeInTheDocument()
  },
)

it('restricts remote bots and permissions without changing the LAN grant', async () => {
  const { user, bridge } = remoteSettings({ phones: [{ ...phone, remote }] })
  await user.click(await screen.findByRole('button', { name: '管理远程权限' }))
  await user.click(screen.getByRole('checkbox', { name: 'Bot 0' }))
  expect(bridge.restrict).toHaveBeenCalledWith('remote', ['read', 'send'], ['bot2'])
  await user.click(screen.getByRole('checkbox', { name: '查看近期对话、任务与问题' }))
  expect(bridge.restrict).toHaveBeenCalledWith('remote', [])
})

it('revokes remote access alone even with the master switch off', async () => {
  const { user, bridge } = remoteSettings({
    isOn: false,
    phones: [{ ...phone, remote: { ...remote, isOnline: false, isAvailable: false } }],
  })
  expect(await screen.findByText('手机连接已关闭')).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: '重试连接' })).not.toBeInTheDocument()
  await user.click(await screen.findByRole('button', { name: '管理远程权限' }))
  await user.click(screen.getByRole('button', { name: '撤销远程授权' }))
  expect(bridge.revoke).not.toHaveBeenCalled()
  const dialog = screen.getByRole('dialog')
  expect(dialog).toHaveTextContent(/局域网/)
  await user.click(within(dialog).getByRole('button', { name: '撤销远程授权' }))
  expect(bridge.revoke).toHaveBeenCalledWith('remote')
})

it('warns when removing local access also revokes remote access', async () => {
  const { user, bridge } = remoteSettings({ phones: [{ ...phone, remote }] })
  await user.click(await screen.findByRole('button', { name: '撤销授权' }))
  const dialog = screen.getByRole('dialog')
  expect(dialog).toHaveTextContent(/远程/)
  await user.click(within(dialog).getByRole('button', { name: '撤销授权' }))
  expect(bridge.revoke).toHaveBeenCalledWith('paired')
})
