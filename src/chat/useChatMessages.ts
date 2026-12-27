import { useMemo } from 'react'
import type { Bot } from '../../shared/bot'
import type { Thread } from '../harnessState'
import { chatMessages, type Message } from './chatMessages'

export function useChatMessages(thread: Thread, bot: Bot, bots: Bot[], now: number) {
  const { entries, isStreaming, queued, taskNotice, error } = thread
  return useMemo(() => {
    const messages = chatMessages({ entries, isStreaming, queued, taskNotice, error }, bot, bots, now)
    const carded = new Set(messages.flatMap((message) => (message.kind === 'task' ? [message.taskId] : [])))
    return { messages, carded, history: sentTexts(messages) }
  }, [entries, isStreaming, queued, taskNotice, error, bot, bots, now])
}

/** What the user wrote in this chat, oldest first, for Up in the message box to bring back; a repeat in a row counts once. */
function sentTexts(messages: Message[]): string[] {
  return messages
    .flatMap((message) =>
      ((message.kind === 'user' && !message.sentBy) || message.kind === 'queued') && message.text.trim()
        ? [message.text]
        : [],
    )
    .filter((text, index, texts) => text !== texts[index - 1])
}
