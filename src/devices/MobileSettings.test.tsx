import { cleanup, render, screen } from '@testing-library/react'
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
