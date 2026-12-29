import { afterEach, expect, it, vi } from 'vitest'
import { mobileDownloads } from './mobileDownloads'

afterEach(() => {
  vi.unstubAllEnvs()
})

it('keeps the two public installation pages separate', () => {
  const ios = 'https://example.org/m/ios/'
  const android = 'https://example.org/m/android/'
  vi.stubEnv('VITE_NEWBOT_IOS_DOWNLOAD_URL', ios)
  vi.stubEnv('VITE_NEWBOT_ANDROID_DOWNLOAD_URL', android)
  expect(mobileDownloads()).toEqual({ ios, android })
})

it.each(['', 'NB1 invitation', 'http://example.org/', 'https://user:test@example.org/', 'https://'])(
  'hides the download code for an invalid installation page (%s)',
  (invalid) => {
    vi.stubEnv('VITE_NEWBOT_IOS_DOWNLOAD_URL', invalid)
    expect(mobileDownloads().ios).toBeUndefined()
  },
)
