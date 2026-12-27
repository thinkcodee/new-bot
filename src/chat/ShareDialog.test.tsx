import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { AnimatePresence } from 'motion/react'
import { afterEach, expect, it, vi } from 'vitest'
import { MAIN_BOT } from '../../shared/bot'
import { ShareDialog } from './ShareDialog'

vi.mock('./ShareCard', async (load) => ({
  ...(await load<typeof import('./ShareCard')>()),
  ShareCard: ({ ref }: { ref: React.Ref<HTMLDivElement> }) => <div ref={ref}>Preview</div>,
}))

afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

function open(count: number) {
  const close = vi.fn()
  const messages = Array.from({ length: count }, (_, seq) => ({ kind: 'bot' as const, seq, text: 'Hello', at: 1 }))
  render(
    <AnimatePresence>
      <ShareDialog bot={MAIN_BOT} messages={messages} onClose={close} />
    </AnimatePresence>,
  )
  return close
}

it('does not build a preview for 30,000 selected messages and returns to the selection on close', () => {
  const close = open(30_000)
  expect(screen.queryByText('Preview')).toBeNull()
  expect(screen.getByRole('alert')).toHaveTextContent('少选几条')
  fireEvent.click(screen.getByRole('button', { name: '关闭' }))
  expect(close).toHaveBeenCalledOnce()
})

it('blocks both export actions when a single measured card is too tall at full resolution', () => {
  vi.spyOn(HTMLElement.prototype, 'offsetHeight', 'get').mockReturnValue(21_846)
  open(1)
  expect(screen.getByRole('alert')).toHaveTextContent('少选几条')
  expect(screen.getByRole('button', { name: '复制图片' })).toBeDisabled()
  expect(screen.getByRole('button', { name: '保存图片' })).toBeDisabled()
})

it('permits a card at the maximum supported height', () => {
  vi.spyOn(HTMLElement.prototype, 'offsetHeight', 'get').mockReturnValue(21_845)
  open(1)
  expect(screen.getByRole('button', { name: '复制图片' })).toBeEnabled()
  expect(screen.getByRole('button', { name: '保存图片' })).toBeEnabled()
})
