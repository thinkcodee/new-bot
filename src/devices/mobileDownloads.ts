import { z } from 'zod'

const DownloadPage = z
  .url({ protocol: /^https$/, hostname: z.regexes.domain, normalize: true })
  .max(512)
  .transform((value) => {
    const url = new URL(value)
    return url.username || url.password ? undefined : url.href
  })
  .optional()

export function mobileDownloads() {
  return {
    ios: DownloadPage.safeParse(import.meta.env.VITE_NEWBOT_IOS_DOWNLOAD_URL).data,
    android: DownloadPage.safeParse(import.meta.env.VITE_NEWBOT_ANDROID_DOWNLOAD_URL).data,
  }
}

export type MobilePlatform = keyof ReturnType<typeof mobileDownloads>
