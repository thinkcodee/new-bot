import fs from 'node:fs'
import { relative } from 'node:path'
import { z } from 'zod'
import { TASK_EVIDENCE_MAX_ITEMS, TaskEvidence } from '../shared/taskEvidence'
import { claimsExternalAction, claimsTaskSuccess } from './claimsTaskSuccess'
import { githubAction } from './githubAction'
import { githubEvidence } from './githubEvidence'
import type { Task } from './types'
import type { Workspace } from './workspace'

export function taskEvidence(
  task: Pick<Task, 'createdAt' | 'startedAt' | 'title' | 'evidence'>,
  brief: string,
  workspace: Workspace,
) {
  const { files, tools, github: declared } = task.evidence ?? {}
  const inferred = expectedOutputs(brief)
  const github = declared ?? inferred.github
  const startedAt = task.startedAt ?? task.createdAt
  const required = new Set([...(files ?? []), ...inferred.files])
  let targets = [...required].map((file) => fileCheck(file, workspace, startedAt))
  const pending = new Set(tools)
  const remote = github && githubEvidence(github, startedAt)
  let isRemoteChanged = false
  const failures = new Map<string, string>()
  let hasOperation = false

  function amend(text: string | undefined) {
    if (!text) return
    const change = text.trim().replace(/[。.!！]+$/u, '')
    const revised = expectedOutputs(change.replace(/^(?:改为|改成|换成|改要求[:：])\s*/u, ''))
    if (revised.files.length) targets = revised.files.map((file) => fileCheck(file, workspace, Date.now()))
    if (withdrawsFiles(change)) {
      targets = []
      pending.delete('write_file')
      pending.delete('edit_file')
    }
    if (revised.commands.size) inferred.commands = revised.commands
    if (
      revised.pull ||
      revised.workflow ||
      revised.tag ||
      (github && /(?:#\d+|\.ya?ml\b|分支|仓库|版本号|发布|合并|触发|branch|workflow|release|merge)/iu.test(change))
    )
      isRemoteChanged = true
  }

  function record(name: string, input: unknown, output: unknown) {
    if (name === 'set_status') return
    const operation = operationKey(name, input, workspace)
    if (!isSuccess(name, output)) {
      failures.set(operation ?? name, name)
      return
    }
    failures.delete(operation ?? name)
    if (operation) hasOperation = true
    if (name === 'run_command' && inferred.commands.size) {
      const command = z.object({ command: z.string() }).safeParse(input).data?.command.trim()
      if (command) inferred.commands.delete(command)
    }
    pending.delete(name)
    remote?.record(name, input, output)
    if (targets.length) {
      const path = fileReceipt(name, input, output)
      for (const target of targets) target.record(name, path && workspace.locate(path))
    }
  }

  function missing(conclusion = ''): string | undefined {
    if (isRemoteChanged) return task.title
    if (inferred.repository && inferred.repository.toLowerCase() !== github?.repository.toLowerCase())
      return inferred.repository
    if (inferred.pull && inferred.pull !== github?.pullNumber) return '#' + inferred.pull
    if (inferred.workflow && inferred.workflow !== github?.workflow) return inferred.workflow
    if (inferred.tag && inferred.tag !== github?.tag) return inferred.tag
    if (inferred.commands.size) return 'run_command'
    const outstanding =
      remote?.missing(conclusion) ??
      targets.find((target) => !target.isDelivered())?.file ??
      pending.values().next().value
    if (outstanding) return outstanding
    if (failures.size && claimsTaskSuccess(conclusion)) {
      for (const [key, name] of failures) {
        if (remote && key.startsWith('github:')) continue
        if ((!hasOperation && !remote) || key !== name) return name
      }
    }
    if (!hasOperation && !remote && claimsExternalAction(conclusion)) return task.title
  }

  const conditions = github ? { ...task.evidence, github } : task.evidence
  return {
    amend,
    record,
    missing,
    github,
    checkWrite: remote?.checkWrite,
    note: conditions ? verificationNote(conditions, remote?.note) : '',
  }
}

export function taskTargets(brief: string, evidence: TaskEvidence | undefined) {
  if (evidence?.github) return evidence
  const { github } = expectedOutputs(brief)
  return github ? { ...evidence, github } : evidence
}

function operationKey(name: string, input: unknown, workspace: Workspace) {
  if (name === 'write_file' || name === 'edit_file') {
    const path = z.object({ path: z.string() }).safeParse(input).data?.path
    if (path) return 'file:' + workspace.locate(path)
  }
  if (name === 'run_command') {
    const command = z.object({ command: z.string() }).safeParse(input).data?.command.trim()
    if (!command) return
    const github = githubAction(command)
    if (github) return 'github:' + github.key
    if (/^(?:git (?:status|diff|log|show)|gh (?:api|pr view|run view)|pwd|ls|echo)\b[^|;&\n]*$/.test(command)) return
    return 'command:' + command
  }
  if (name === 'run_coding_agent' || name.includes('__') || name === 'save_app' || name === 'update_app_data')
    return name + ':' + JSON.stringify(input)
}

function isSuccess(name: string, output: unknown) {
  if (output === null || output === undefined) return false
  if (name === 'fetch_url') return typeof output === 'string' && /^HTTP 2\d\d /u.test(output)
  if (typeof output !== 'object') return true
  return !(
    ('isError' in output && output.isError) ||
    ('error' in output && output.error) ||
    ('ok' in output && output.ok === false)
  )
}

function expectedOutputs(brief: string) {
  const files: string[] = []
  const commands = new Set<string>()
  let pull: number | undefined
  let workflow: string | undefined
  let tag: string | undefined
  let repository: string | undefined
  let branch: string | undefined
  for (const line of brief.split(/[。！；;\n]|(?<=[?？])/u)) {
    const action = line.trim().replace(/^(?:请帮我|请|帮我|please\s+)\s*/iu, '')
    if (
      /[?？]$|需要哪些|会发生什么|只要分析|不(?:要|实际)?执行|(?:仅|只)(?:做)?(?:分析|解释)|\b(?:do not execute|only as an example)\b/iu.test(
        action,
      )
    )
      continue
    const file = !withdrawsFiles(action) && outputPath(action)
    if (file && files.length < TASK_EVIDENCE_MAX_ITEMS) files.push(file)
    const command = /^(?:执行命令|运行命令|run (?:the )?command)[:：\s]+(?:\x60([^\x60]+)\x60|([^，,]+))$/iu.exec(
      action,
    )
    if (command) commands.add((command[1] ?? command[2]).trim())
    const location =
      /^(?:在\s*|in\s+|仓库[：:\s]+|repository:\s*)(?:https:\/\/github\.com\/)?([\w.-]+\/[\w.-]+)[，,:：\s]+/iu.exec(
        action,
      )
    const request = location ? action.slice(location[0].length) : action
    const merge = /^(?:合并|merge)\s*(?:PR\s*)?(?:([\w.-]+\/[\w.-]+)\s*)?#(\d+)/iu.exec(request)
    if (merge) pull = Number(merge[2])
    const next = merge ? request.slice(merge[0].length).replace(/^[\s，,]*(?:并|后|and)\s*/iu, '') : request
    const dispatch = /^(?:在\s*([\w/.-]+)\s*(?:分支)?\s*)?(?:触发|trigger)\s*[\x60"']?([\w.-]+\.ya?ml)\b/iu.exec(next)
    if (dispatch) {
      branch = dispatch[1]
      workflow = dispatch[2]
    }
    const release = /^(?:发布|publish)\s*(?:GitHub\s+)?Release\s+([\w.+-]+)/iu.exec(request)
    if (release) tag = release[1]
    if (merge || dispatch || release) repository = location?.[1] ?? merge?.[1] ?? repository
  }
  const github = repository
    ? TaskEvidence.shape.github.safeParse({ repository, pullNumber: pull, workflow, branch, tag }).data
    : undefined
  return { files, commands, pull, workflow, tag, repository, github }
}

function withdrawsFiles(action: string) {
  return /(?:^|[，,]\s*)(?:(?:请)?(?:先)?(?:不要|别|不许|无需)(?:再)?(?:写入|写文件|写入文件|生成文件|创建文件|修改文件|覆盖文件)了?|(?:please )?(?:do not|don't) write files?)$/iu.test(
    action,
  )
}

function outputPath(action: string) {
  const write =
    /^(?:(?:把|将)[^，]{1,40}?)?(?:写入|写到|保存到|保存为|存为|新建|修改|编辑|创建|生成)(?:文件)?\s*/u.exec(action) ??
    /^(?:write|save|edit|create|update)\s+(?:.{1,60}?\s+(?:to|as)\s+)?(?:file\s+)?/iu.exec(action)
  if (!write) return
  const rest = action.slice(write[0].length)
  const path = /^[\x60"'“]([^\x60"'“”]+)[\x60"'”]/u.exec(rest)?.[1] ?? rest.split(/[\s,，、]/u, 1)[0].replace(/\.$/, '')
  if (!path.includes('://') && /\.[A-Za-z][A-Za-z0-9]{0,11}$/.test(path)) return path
}

function fileReceipt(name: string, input: unknown, output: unknown) {
  if (name === 'read_file') return z.object({ path: z.string() }).safeParse(input).data?.path
  if (name === 'write_file') return z.object({ written: z.string() }).safeParse(output).data?.written
  if (name === 'edit_file') return z.object({ edited: z.string() }).safeParse(output).data?.edited
}

function fileCheck(file: string, workspace: Workspace, startedAt: number) {
  const target = workspace.locate(file)
  const before = libraryStamp()
  let isWritten = false
  let hasCommand = false
  let isReadBack = false

  function libraryStamp() {
    try {
      const stat = fs.statSync(workspace.resolve(target), { bigint: true, throwIfNoEntry: false })
      return stat?.isFile() ? stat.mtimeNs : undefined
    } catch {
      return undefined
    }
  }

  function record(name: string, path?: string) {
    if (name === 'run_command' || name === 'run_coding_agent' || name.includes('__')) hasCommand = true
    if (!path || relative(path, target)) return
    if (name === 'read_file') isReadBack = hasCommand
    else isWritten = true
  }

  function isDelivered() {
    if (!isWritten) {
      if (!hasCommand) return false
      const after = libraryStamp()
      if (after !== undefined) return after !== before
      if (!isReadBack) return false
    }
    try {
      const stat = fs.statSync(target, { throwIfNoEntry: false })
      return Boolean(
        stat?.isFile() && (isWritten || (stat.mtimeMs >= startedAt && Math.floor(stat.mtimeMs) <= Date.now())),
      )
    } catch {
      return false
    }
  }

  return { file, record, isDelivered }
}

function verificationNote(evidence: TaskEvidence, remote?: string) {
  return [
    '\n本次交付核对项（仅核实结果，不代表额外授权）' + JSON.stringify(evidence),
    evidence.files &&
      '文件要写到指定路径。用命令、编程 Agent 或 MCP 生成资料库外的文件后，在已有权限内用 read_file 读回目标文件核实。',
    remote,
    '只核实本次工作，已执行或结果不明的外部操作不要重做。核实不了请说明原因。',
  ]
    .filter(Boolean)
    .join('\n')
}
