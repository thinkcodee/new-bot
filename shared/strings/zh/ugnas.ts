import { APP_NAME } from '../../appIdentity'

export const ugnas = {
  login: {
    hint: '请输入访问口令以继续',
    password: '访问口令',
    wrongPassword: '访问口令不正确',
    tooManyAttempts: '尝试次数过多，请稍后再试',
    unreachable: '无法连接应用服务',
    submit: '进入',
    submitting: '验证中…',
    settingsHint: `可在应用中心 → 应用设置中修改${APP_NAME}访问口令`,
  },
  setupNotice: {
    title: `欢迎使用 ${APP_NAME} for UGOS`,
    body: '请先在电脑浏览器打开同一个绿联 NAS 应用，完成模型服务配置与欢迎引导，然后回到手机端即可开始对话。',
    retry: '已完成，重新加载',
  },
}
