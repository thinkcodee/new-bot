import { cleanup, render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, expect, it, vi } from 'vitest'
import type { MobileView } from '../../shared/mobile'
import { MobileSettings } from './MobileSettings'

afterEach(cleanup)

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
  const send = screen.getByRole('checkbox', { name: '发送文字给电脑主模型' })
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
  expect(screen.getByRole('checkbox', { name: '发送文字给电脑主模型' })).not.toBeChecked()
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
    permissions: [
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
    ],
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
  await user.click(phone.getByRole('checkbox', { name: '发送文字给电脑主模型' }))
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
