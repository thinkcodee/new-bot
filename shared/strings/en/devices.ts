import { APP_NAME } from '../../appIdentity'
import { plural } from '../../language'
import type { Strings } from '../../strings'

export const devices: Strings['devices'] = {
  mobile: {
    title: 'Mobile app',
    intro:
      'Pair on the same Wi-Fi network. To use this Mac away from home, set up Tailscale access for each paired phone.',
    hint: 'Turning this off disconnects phones immediately. Paired phones can reconnect when you turn it back on.',

    localGrant: 'Local',
    tailscale: 'Tailscale remote access',
    tailscaleUnavailable:
      'Check that Tailscale is connected on this Mac, has an IPv4 address and port 4318 is available.',
    setupRemote: 'Set up remote access',
    remoteIntro: 'Away from Wi-Fi, this phone can only access the bots you approve separately.',
    remoteSetup:
      'Keep this phone and Mac on the same Wi-Fi network. Install Tailscale on both and sign in to the same private network.',
    downloadTailscale: 'Download Tailscale',
    remoteLimit:
      'Remote access shares names only by default. It cannot exceed local permissions. Revoking local permissions also revokes the matching remote permissions.',
    remotePrivacy: `Traffic is encrypted between devices. Tailscale can process device details and IP addresses. Relays only forward encrypted data. Keep this Mac awake and ${APP_NAME} running.`,
    remoteReplace: 'Approval will replace the existing remote grant for this phone.',
    generateRemote: 'Create invitation',
    checking: 'Checking Tailscale on this Mac…',
    remoteScan:
      'Open Connect computer on this phone and scan. Check that the address and full fingerprint match before requesting Tailscale access. Keep the invitation private.',
    remoteAddress: 'Tailscale address',
    fingerprint: 'Mac public key fingerprint',
    approveRemote: 'Allow remote access',
    remoteScope:
      'Only the names of selected bots are shared by default. Update the phone app before choosing from its local permissions. Messages and delegated tasks may share content with model providers and incur fees.',
    remoteNames: 'Local access covers names only. Pair locally again to enable reading or sending.',
    remoteNoModel:
      'No approved main model is available. Check the main model and pair locally again to enable messages or tasks.',
    remoteTest:
      'Keep this Mac awake and Tailscale connected on both devices. Switch the phone to cellular data to check access to your approved bots.',
    remoteConnected: 'Online remotely',
    remoteReady: 'Enabled',
    remoteDisconnected: 'Tailscale disconnected',
    retryRemote: 'Retry connection',
    remotePaused: 'Paused',
    remoteOff: 'Mobile access off',
    remoteManage: 'Manage remote access',
    grantRemote: 'Use all local permissions',
    grantNotice: (phone, count, permissions) =>
      `“${phone}” will get ${plural(permissions, 'permission')} currently granted locally for the ${plural(count, 'bot')} already shared remotely. Mac execution requires separate approval. Other permissions may include reading history and library content, delegating tasks or controlling routines on this Mac. Charges may apply. Future permissions won’t be added automatically. Update the phone app first.`,
    confirmGrant: 'Grant access',
    remoteReissue: 'Pair again',
    remoteRestrict:
      'Uncheck to remove remote access immediately. Local access stays unchanged. Pair again to add bots. To remove the last bot, revoke remote access.',
    pauseRemote: 'Pause remote access',
    remotePausing: 'Pause remote access for this phone?',
    pauseNotice: (phone) =>
      `“${phone}” will disconnect remotely. Local access stays unchanged. Resume without pairing again.`,
    resumeRemote: 'Resume remote access',
    revokeRemote: 'Revoke remote access',
    revokingRemote: 'Revoke remote access for this phone?',
    remoteNotice: (phone) =>
      `“${phone}” will lose remote access immediately. Local access and ongoing tasks stay unchanged. Pair again for remote access.`,
    revokeBoth: (phone) => `“${phone}” will lose both local and remote access. Pair again to reconnect.`,
    inviteHint: 'Choose bots and permissions when pairing. Only names are shared by default.',
    paired: (count) => `Paired phones · ${count}`,
    online: 'Online',
    offline: 'Offline',
    manage: 'Manage',
    grant: (count, permissions) =>
      `${plural(count, 'bot')} · ${permissions ? plural(permissions, 'permission') : 'Names only'}`,
    sharedBots: 'Shared bots',
    noBots: 'No shared bots are available.',
    invite: 'Invite phone',
    cancel: 'Cancel invitation',
    qr: 'One-time mobile app invitation',
    copy: 'Copy invitation',
    instructions: 'Scan with the app or enter the invitation below. It expires in 2 minutes and works once.',
    requestAccess: 'wants to connect',
    scope:
      'Names only by default. Permissions apply to all selected bots. Messages and recent chat go to the main model and may incur fees. After pairing, choose Manage to enable Mac execution separately.',
    selectedBots: (count, total) => `${count} of ${plural(total, 'bot')} selected`,
    legacyLimit: (limit) => `This mobile app supports up to ${plural(limit, 'bot')} with permissions.`,
    selection: (count, permissions) =>
      `${plural(count, 'bot')} selected · ${permissions ? plural(permissions, 'permission') : 'Names only'}`,
    selectAll: 'Select all bots and permissions',
    clearAll: 'Deselect all',
    selectBots: 'Select all bots',
    clearBots: 'Deselect all bots',
    selectPermissions: 'Select all permissions',
    clearPermissions: 'Clear all permissions',
    chooseBot: 'Select at least one bot.',
    enterCode: 'Enter the 6-digit code on the phone.',
    tooManyBots: (count, limit) =>
      `${plural(count, 'bot')} selected. This app version supports up to ${limit} with permissions. Deselect ${count - limit} or update the mobile app and pair again.`,
    read: 'Read recent chat, tasks and questions',
    send: 'Chat with the main model (text only, no tasks or tools)',
    sendWithExecution: 'Send messages (removing this also disables execution)',
    execute: 'Mac execution (use desktop models, tools and tasks)',
    executionOn: 'Mac execution enabled',
    grantExecution: 'Enable Mac execution',
    grantRemoteExecution: 'Enable remote Mac execution',
    executionHint: 'Messages and answers to shared bots will work as if sent on this Mac. Update the mobile app first.',
    executionNeedsLocal: 'Enable Mac execution locally first, then grant it separately for remote access.',
    executionNeedsSend: 'Allow this phone to send messages before enabling Mac execution.',
    executionNotice: (phone, connection, count) =>
      `“${phone}” (${connection}) can send messages and answers to ${plural(count, 'shared bot')} as if you sent them on this Mac. Bots can run commands, read and write files, go online, delegate to other bots and use the models configured here. Charges may apply. Accepted tasks may continue after revocation. Only grant this to a trusted phone.`,
    confirmExecution: 'Enable',
    executionChanged:
      'Mac execution is off. Check the shared bots, send access and previously approved main model, then confirm again.',
    stopReply: 'Stop replies',
    stopTask: 'Stop tasks',
    noModel: 'Select a main model before enabling messages or tasks. Pair again after changing providers.',
    history: 'Read history, questions, full task results, pins and groups',
    core: 'Read duties, flows and skills and use duties in chat',
    materials: 'Read library text, earlier versions and static mini app data',
    amend: 'Amend tasks submitted by this phone',
    routines: 'Read, pause or resume routines including desktop tools',
    web: 'Send confirmed queries to the search service',
    team: 'Delegate and share results between approved bots',
    access: 'Reduce access',
    restrictHint:
      'Uncheck to revoke immediately. Removing access to recent chat revokes all permissions. Pair again to add permissions other than Mac execution.',
    reports: 'Create reports with handoff and core access',
    handoff: 'Accept text-only tasks from this phone',
    decide: 'Handle questions (answers also require send access)',
    approve: 'Allow selected actions',
    request: 'wants to see bot names',
    code: '6-digit code on the phone',
    allow: 'Allow access',
    deny: 'Deny',
    choose: 'Select the bots this phone may see. Messages, chat and tasks stay private.',
    revoke: 'Revoke access',
    revoking: 'Revoke access for this phone?',
    notice: (phone) => `“${phone}” will disconnect immediately and need a new invitation to reconnect.`,
    unavailable: 'Check your network, Keychain and port availability.',
    expired: 'Invite the phone again. This invitation expired.',
    mismatch: 'The code or selected bots did not match. Connection denied.',
  },
}
