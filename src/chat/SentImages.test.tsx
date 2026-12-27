import { cleanup, fireEvent, render, screen } from '@testing-library/react'
import { afterEach, expect, it } from 'vitest'
import { SentImages } from './SentImages'

afterEach(cleanup)

it.each([1, 3])('keeps the preview trigger expanded for %i images while the dialog owns focus', (count) => {
  const images = Array.from({ length: count }, (_, index) => ({ src: 'attachment:' + index, name: String(index) }))
  render(<SentImages images={images} />)
  const trigger = screen.getByRole('button', { expanded: false })
  fireEvent.click(trigger)
  expect(screen.getByRole('dialog')).toBeInTheDocument()
  expect(trigger).toHaveAttribute('aria-expanded', 'true')
})

it('defers the single photo until it approaches the viewport', () => {
  render(<SentImages images={[{ src: 'attachment:photo.png', name: 'Photo' }]} />)
  const image = screen.getByRole('img', { name: 'Photo' })
  expect(image).toHaveAttribute('loading', 'lazy')
  expect(image).toHaveAttribute('decoding', 'async')
})

it('defers the three thumbnails of a stack while retaining the full item count', () => {
  const images = Array.from({ length: 10 }, (_, index) => ({ src: 'attachment:' + index, name: String(index) }))
  render(<SentImages images={images} />)
  expect(screen.getByRole('button')).toHaveAccessibleName(/10/)
  const thumbnails = screen.getAllByRole('presentation')
  expect(thumbnails).toHaveLength(3)
  for (const thumbnail of thumbnails) {
    expect(thumbnail).toHaveAttribute('loading', 'lazy')
    expect(thumbnail).toHaveAttribute('decoding', 'async')
  }
})
