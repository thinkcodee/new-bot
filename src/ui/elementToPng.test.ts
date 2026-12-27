import { afterEach, expect, it, vi } from 'vitest'
import { elementToPng } from './elementToPng'

afterEach(() => {
  vi.restoreAllMocks()
  document.body.replaceChildren()
})

it('rejects an oversized rendering before cloning or allocating an image', async () => {
  const card = document.createElement('div')
  Object.defineProperties(card, { offsetWidth: { value: 420 }, offsetHeight: { value: 21_846 } })
  const clone = vi.spyOn(card, 'cloneNode').mockImplementation(() => {
    throw new Error('Cloned')
  })
  await expect(elementToPng(card, 3)).rejects.toThrow()
  expect(clone).not.toHaveBeenCalled()
})

it('writes repeated styles once without changing the size, contents or appearance of the original', async () => {
  const card = document.createElement('div')
  card.style.letterSpacing = '0px'
  Object.defineProperties(card, { offsetWidth: { value: 300 }, offsetHeight: { value: 900 } })
  for (let index = 0; index < 20; index++) {
    const row = document.createElement('p')
    row.style.letterSpacing = index === 19 ? '4px' : '2px'
    row.textContent = 'item ' + index
    card.append(row)
  }
  document.body.append(card)
  const before = card.outerHTML
  let svg = ''
  vi.spyOn(HTMLImageElement.prototype, 'src', 'set').mockImplementation(function (this: HTMLImageElement, url) {
    svg = decodeURIComponent(url.slice(url.indexOf(',') + 1))
    this.dispatchEvent(new Event('error'))
  })
  await expect(elementToPng(card, 3)).rejects.toThrow()
  expect(card.outerHTML).toBe(before)
  const tree = new DOMParser().parseFromString(svg, 'image/svg+xml')
  expect(tree.documentElement.getAttribute('width')).toBe('900')
  expect(tree.documentElement.getAttribute('height')).toBe('2700')
  expect(Array.from(tree.querySelectorAll('p'), (row) => row.textContent)).toEqual(
    Array.from(card.children, (row) => row.textContent),
  )
  expect(svg.match(/letter-spacing:2px/g)).toHaveLength(1)
  expect(svg.match(/letter-spacing:4px/g)).toHaveLength(1)
})
