import { APP_NAME } from '../../appIdentity'
import type { Strings } from '../../strings'

export const ugnas: Strings['ugnas'] = {
  login: {
    hint: 'Enter the access password to continue',
    password: 'Access password',
    wrongPassword: 'Incorrect password',
    tooManyAttempts: 'Too many attempts, please try again later',
    unreachable: 'Unable to reach the server',
    submit: 'Unlock',
    submitting: 'Signing in…',
    settingsHint: `Password can be changed in App Center → Settings for ${APP_NAME}`,
  },
  setupNotice: {
    title: `Welcome to ${APP_NAME} for UGOS`,
    body: 'Open this app once from a desktop browser to connect a model service and finish setup, then return here to start chatting.',
    retry: 'Done, reload',
  },
}
