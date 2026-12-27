import { strings } from '../../shared/strings'

/** Draws an element as it shows on the page into a PNG `scale` times its size, for sharing it as an image. */
export async function elementToPng(element: HTMLElement, scale: number): Promise<Blob> {
  const width = element.offsetWidth
  const height = element.offsetHeight
  if (isPngTooLarge(width, height, scale)) throw new Error(strings().ui.drawImageFailed)
  const copy = element.cloneNode(true)
  if (!(copy instanceof Element)) throw new Error(strings().ui.drawImageFailed)
  // CSSOM lists every supported longhand followed by custom properties, whose values the longhands already resolve.
  const properties = Array.from(getComputedStyle(element)).filter((name) => !name.startsWith('--'))
  const styles = new Map<string, number>()
  inlineStyles(element, copy, properties, styles)
  const sheet = document.createElement('style')
  sheet.textContent = Array.from(styles, ([rules, id]) => `[data-png="${id}"]{${rules}}`).join('')
  copy.append(sheet)
  const markup = new XMLSerializer().serializeToString(copy)
  // the viewBox scales the drawing, not a bitmap: text and outlines stay sharp at `scale`
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width * scale}" height="${height * scale}" viewBox="0 0 ${width} ${height}"><foreignObject width="${width}" height="${height}">${markup}</foreignObject></svg>`
  const image = new Image()
  await new Promise((resolve, reject) => {
    image.onload = resolve
    image.onerror = () => reject(new Error(strings().ui.drawImageFailed))
    image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`
  })
  const canvas = document.createElement('canvas')
  canvas.width = width * scale
  canvas.height = height * scale
  const context = canvas.getContext('2d')
  if (!context) throw new Error(strings().ui.drawImageFailed)
  try {
    context.drawImage(image, 0, 0)
    return await new Promise<Blob>((resolve, reject) =>
      canvas.toBlob((blob) => (blob ? resolve(blob) : reject(new Error(strings().ui.drawImageFailed))), 'image/png'),
    )
  } finally {
    canvas.width = 0
    canvas.height = 0
  }
}

// Chromium rejects 2D canvas sides above 65,535 pixels even at a width of one pixel.
const MAX_CANVAS_SIDE_PX = 65_535
const MAX_BITMAP_BYTES = 512 * 1024 * 1024

export function isPngTooLarge(width: number, height: number, scale: number) {
  return Math.max(width, height) * scale > MAX_CANVAS_SIDE_PX || width * height * scale ** 2 * 4 > MAX_BITMAP_BYTES
}

// an SVG drawn as an image loads no stylesheet, so every element carries its computed style along
function inlineStyles(source: Element, target: Element, properties: string[], styles: Map<string, number>) {
  const style = getComputedStyle(source)
  let rules = ''
  for (const name of properties) rules += `${name}:${style.getPropertyValue(name)};`
  const id = styles.get(rules) ?? styles.size
  styles.set(rules, id)
  target.removeAttribute('style')
  target.setAttribute('data-png', String(id))
  Array.from(source.children).forEach((child, index) => {
    const twin = target.children[index]
    if (twin) inlineStyles(child, twin, properties, styles)
  })
}
