/** UGOS 应用的升级由绿联应用中心统一管理，禁用 Electron 自动更新器。 */
class UgnasAutoUpdater {
  autoDownload = false
  on() {
    return this
  }
  async checkForUpdates() {
    return null
  }
  async downloadUpdate() {
    return []
  }
  quitAndInstall() {}
}

export const autoUpdater = new UgnasAutoUpdater()
