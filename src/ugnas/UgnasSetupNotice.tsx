import { strings } from '../../shared/strings'

/** 手机端首次打开且尚未完成初始化时的引导：模型服务与助手团队需在 PC 端完成一次配置。 */
export function UgnasSetupNotice({ onRetry }: { onRetry: () => void }) {
  const words = strings().ugnas.setupNotice
  return (
    <main className="flex h-dvh flex-col items-center justify-center gap-4 px-9 text-center">
      <h1 className="text-xl font-semibold">{words.title}</h1>
      <p className="text-md text-soft">{words.body}</p>
      <button type="button" onClick={onRetry} className="h-11 rounded-full bg-ink px-6 text-md text-canvas">
        {words.retry}
      </button>
    </main>
  )
}
