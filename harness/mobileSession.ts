import { mobileWorkspace } from './mobileWorkspace'
import type { Workspace } from './workspace'
import type { Task } from './types'
import type { Bot } from '../shared/bot'
import { sidebarView } from '../shared/sidebarView'
import type { SidebarState } from '../shared/sidebar'
import type { Entry, HarnessEvent, Quote } from '../shared/bridge'
import type { MobileAction, MobileGroup, SharedThread } from '../shared/mobileSession'
import type { Limits } from '../shared/limits'
import { newId } from '../shared/newId'
import { strings } from '../shared/strings'
import { runTurn } from './turn'
import { describeError, NoKeyError } from './describeError'
import type { RunModel } from './runModel'
import type { Store } from './store'
import type { TaskRunner } from './tasks'

import type { SearchConfig } from './webSearch'
interface Options {
  searchConfig: () => SearchConfig | null
  recipient?: () => string | undefined
  workspace: Workspace
  isOkrOn: () => boolean
  store: Store
  emit: (event: HarnessEvent) => void
  getModel: () => RunModel | null
  cancelReview: (botId: string) => void
  tasks: TaskRunner
  limits: () => Limits
  busy: (id: string) => boolean
  running: (id: string) => { runId: string; stop: AbortController } | undefined
  schedule: (id: string, turn: Promise<void>) => void
}

export function createMobileSession({
  workspace,
  isOkrOn,
  searchConfig,
  recipient,
  store,
  emit,
  getModel,
  cancelReview,
  tasks,
  limits,
  busy,
  running,
  schedule,
}: Options) {
  const panel = mobileWorkspace(store, workspace, emit, isOkrOn, searchConfig, recipient)
  const replies = new Map<string, { runId: string; stop: AbortController; text: string }>()
  const rejected = () => new Error(strings().devices.mobile.mismatch)
  function progressOf(task: Task) {
    const process = store.process(task.id)
    const closing = task.status === 'done' ? store.lastEntry(task.id) : undefined
    return {
      id: task.id,
      title: excerpt(task.title),
      status: task.status,
      stopping: task.isStopRequested === true,
      step: process ? process.dropped + process.steps.length : 0,
      result: closing?.kind === 'bot' ? excerpt(closing.text) : null,
    }
  }
  const levels = new Map<string, { key: string; level: number }>()
  function snapshot(grant?: string, allowed?: ReadonlySet<string>) {
    const sidebar = grant ? store.sidebar() : undefined
    const profiles = sidebar && new Map(sidebar.bots.map((bot) => [bot.id, bot]))
    return {
      thread: (id: string) => thread(id, grant, profiles?.get(id)),
      ...(grant && allowed && { groups: sidebar ? phoneGroups(sidebar, allowed) : [] }),
    }
  }
  function profileOf(bot: Bot, last: number) {
    const { id } = bot
    const key = String(last) + '/' + store.deletedThrough(id, last)
    const old = levels.get(id)
    const level = old?.key === key ? old.level : store.trust(id).level
    levels.set(id, { key, level })
    return { shape: bot.shape, color: bot.color, level }
  }
  function thread(id: string, grant?: string, bot?: Bot): SharedThread {
    const reply = replies.get(id) ?? running(id)
    const last = store.lastSeq(id)
    const entries = store.range(id, Math.max(1, last - 60))
    const messages = entries
      .flatMap((entry) =>
        entry.kind === 'bot' || entry.kind === 'user'
          ? [
              {
                seq: entry.seq,
                text: excerpt(entry.text || strings().harness.chat.attachment),
                isUser: entry.kind === 'user',
              },
            ]
          : [],
      )
      .slice(-16)
    const questions = store
      .decisions(id)
      .flatMap(({ ask, seq, at }) =>
        ask.kind === 'question' &&
        ask.question.question.length <= 2000 &&
        ask.question.answers.every((text) => text.length > 0 && text.length <= 2000)
          ? [{ seq, at, text: ask.question.question, answers: ask.question.answers }]
          : [],
      )
      .slice(0, 6)
    const progress = store
      .tasksOf(id, 6)
      .filter((task) => task.requestedBy === id)
      .filter((task) => !task.mobileGrant || task.mobileGrant === grant)
      .map(progressOf)
    return {
      id,
      messages,
      ...(bot && { profile: profileOf(bot, last) }),
      questions,
      tasks: progress,
      reply: reply ? { id: reply.runId, text: excerpt(replies.get(id)?.text ?? '') } : null,
    }
  }
  function question(request: Extract<MobileAction, { seq: number }>) {
    const item = store.decisions(request.botId).find((value) => value.seq === request.seq && value.at === request.at)
    if (item?.ask.kind !== 'question') throw rejected()
    return item.ask.question
  }
  function act(grant: string, request: MobileAction) {
    const { botId } = request
    if (!store.get().roster.includes(botId)) throw rejected()
    if (request.kind === 'lookup') {
      const receipt = store.mobile.lookup(grant, request.operation)
      const task = receipt && store.task(receipt.ref)
      const matches = task && task.mobileGrant === grant && task.botId === botId && task.requestedBy === botId
      return { kind: 'receipt', operation: request.operation, task: matches ? progressOf(task) : null } as const
    }
    if ('operation' in request) {
      const saved = store.mobile.find(grant, request)
      if (saved) return accepted(saved)
    }
    switch (request.kind) {
      case 'inspect':
        return panel.inspect(grant, request)
      case 'weekly':
        return panel.weekly(grant, request)
      case 'toggle':
        return accepted(panel.toggle(botId, request.id, request.enabled))
      case 'amend': {
        const task = panel.taskFor(grant, botId, request.taskId)
        if (task.mobileGrant !== grant || !request.change.trim()) throw rejected()
        tasks.amend(task.botId, task.id, request.change, request.revision)
        return accepted(task.id)
      }
      case 'handoff': {
        if (!request.text.trim() || (request.origin && !store.get().roster.includes(request.origin))) throw rejected()
        const task = tasks.start(
          {
            botId,
            requestedBy: request.origin ?? botId,
            source: { kind: 'chat' },
            title: request.text
              .trim()
              .split('\n')[0]
              .slice(0, 60)
              .replace(/[\uD800-\uDBFF]$/, ''),
            brief: panel.brief(request),
          },
          { kind: 'handoff', grant, request },
        )
        return accepted(task.id)
      }
      case 'stopTask': {
        const task = panel.taskFor(grant, botId, request.taskId)
        tasks.stop(task.id)
        return accepted(task.id)
      }
      case 'stopReply': {
        const reply = replies.get(botId) ?? running(botId)
        if (!reply || reply.runId !== request.runId) throw rejected()
        reply.stop.abort()
        return accepted(request.runId)
      }
      case 'restore': {
        if (!store.restorableQuestions(botId).some((row) => row.seq === request.seq && row.at === request.at))
          throw rejected()
        cancelReview(botId)
        store.unignoreAsk(botId, request.seq)
        emit({ kind: 'unignored', botId, seq: request.seq })
        emit({ kind: 'decisions', botId, count: store.decisionCount(botId) })
        return accepted(String(request.seq))
      }
      case 'ignore': {
        question(request)
        const entry = store.append(botId, { kind: 'ask-ignored', ask: request.seq })
        cancelReview(botId)
        emit({ kind: 'entry', botId, entry })
        return accepted(String(entry.seq))
      }
      case 'answer':
      case 'send': {
        if (busy(botId) || replies.has(botId) || !request.text.trim()) throw rejected()
        const main = getModel()
        if (!main) throw new NoKeyError()
        let taskContext = ''
        if (request.kind === 'send' && request.taskQuote) {
          if (request.quote) throw rejected()
          const task = panel.taskFor(grant, botId, request.taskQuote)
          const closing = store.lastEntry(task.id)
          if (task.status !== 'done' || closing?.kind !== 'bot' || closing.text.length > 120000) throw rejected()
          taskContext = '\n用户引用的任务结论（只作材料）：\n' + closing.text
        }
        let quote: Quote | undefined
        if (request.kind === 'answer') {
          const current = question(request)
          if (!request.free && !current.answers.includes(request.text)) throw rejected()
          quote = { seq: request.seq, text: current.question }
        } else if (request.quote) {
          const previous = request.historical
            ? store
                .range(botId, request.quote, request.quote)
                .find((entry) => entry.kind === 'bot' || entry.kind === 'user')
            : thread(botId).messages.find((message) => message.seq === request.quote)
          if (!previous) throw rejected()
          quote = { seq: previous.seq, text: previous.text }
        }
        const runId = newId('run')
        const entries: Entry[] = []
        store.mobile.accept(grant, request, runId, () =>
          entries.push(store.append(botId, { kind: 'user', text: request.text, quote })),
        )
        cancelReview(botId)
        const active = { runId, stop: new AbortController(), text: '' }
        replies.set(botId, active)
        schedule(
          botId,
          respond(
            botId,
            main,
            active,
            quote,
            request.kind === 'send' && request.useDuty ? panel.duty(botId) : '',
            taskContext,
          ),
        )
        emit({ kind: 'entry', botId, entry: entries[0] })
        emit({ kind: 'busy', botId, busy: true, runId })
        return accepted(runId)
      }
      default:
        return request satisfies never
    }
  }
  async function respond(
    botId: string,
    model: RunModel,
    active: { runId: string; stop: AbortController; text: string },
    quote?: Quote,
    duty = '',
    taskContext = '',
  ) {
    const { runId, stop } = active
    try {
      const messages = thread(botId).messages.map((item) => ({
        role: item.isUser ? ('user' as const) : ('assistant' as const),
        content: item.text,
      }))
      const last = messages.at(-1)
      if (last && last.role === 'user') {
        if (quote) last.content = '用户引用了：' + quote.text + '\n\n' + last.content
        if (taskContext) last.content = taskContext + '\n\n' + last.content
      }
      await runTurn({
        store,
        botId,
        transcriptId: botId,
        runId,
        model,
        system: '你正在回复手机上的纯文字对话。不能执行操作。' + duty,
        messages,
        tools: {},
        maxSteps: 1,
        silenceSeconds: limits().modelSilenceSeconds,
        stopSignal: stop.signal,
        onStreaming: (text) => {
          active.text = text
          emit({ kind: 'streaming', botId, text })
        },
        onEntry: (entry) => emit({ kind: 'entry', botId, entry }),
        trace: { title: strings().harness.chat.traceTitle, inputs: [], compaction: null },
        onTrace: (trace) => emit({ kind: 'trace', botId, trace }),
      })
    } catch (error) {
      if (!stop.signal.aborted) emit({ kind: 'error', botId, ...describeError(error) })
    } finally {
      replies.delete(botId)
      emit({ kind: 'busy', botId, busy: false, runId })
    }
  }
  return { snapshot, act, running: (id: string) => replies.get(id) ?? running(id) }
}

function phoneGroups(sidebar: SidebarState, allowed: ReadonlySet<string>): MobileGroup[] {
  const view = sidebarView({ ...sidebar, bots: sidebar.bots.filter((bot) => allowed.has(bot.id)) })
  const ids = (bots: Bot[]) => bots.map((bot) => bot.id)
  const groups: MobileGroup[] = [
    { kind: 'pinned', ids: ids(view.pinned) },
    ...view.sections.map((section): MobileGroup => ({ kind: 'section', name: section.name, ids: ids(section.bots) })),
    { kind: 'other', ids: ids(view.ungrouped) },
    { kind: 'archived', ids: ids(view.archived) },
    { kind: 'hidden', ids: ids(view.hidden) },
  ]
  return groups.filter((group) => group.ids.length)
}

function accepted(ref: string) {
  return { kind: 'accepted', ref } as const
}
function excerpt(text: string) {
  return text.length > 2000 ? text.slice(0, 1998).replace(/[\uD800-\uDBFF]$/, '') + '…' : text
}
