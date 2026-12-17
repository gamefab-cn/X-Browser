# X Browser

基于 Flutter + Android 原生 CameraX 前台服务的轻量级浏览器伪装私密拍摄与后台/息屏录像应用。

## 核心特性

1. **X Browser 伪装入口**
   - 默认以轻量化移动浏览器界面启动，内置搜索与快捷书签并支持真实网页浏览。
   - **双重解锁方式**：
     - 在浏览器地址栏/搜索框直接输入 4~6 位口令（或 `#口令`）后提交，无痕进入私密空间。
     - 长按浏览器顶栏或首页的 `X` 图标，调出安全口令 / 生物识别验证面板。

2. **息屏 / 后台持续录像**
   - 基于 Android 原生 `LifecycleService` + CameraX `VideoCapture` 实现，不依赖 Activity 窗口生命周期。
   - 开始录像后，按电源键息屏、切回桌面、使用其他应用或伪装返回 X Browser 均会持续写入，配合 `PARTIAL_WAKE_LOCK` 与低打扰前台服务通知栏。
   - 支持录像过程中开启 **纯黑暗屏省电模式**（双击或长按退出），以及录像中同步抓拍照片。

3. **私有沙盒隔离与防窥保护**
   - 所有照片、视频及缩略图均保存在应用私有沙盒目录（`filesDir/private_vault` + `.nomedia`），无需存储权限且不被系统相册扫描。
   - 拍照自动剥离 GPS 经纬度与设备/时间 EXIF 元数据（保留画面方向）。
   - 支持仅在用户主动确认时导出到系统相册 `DCIM/XBrowser`。
   - 私密空间默认启用 Android `FLAG_SECURE`，防止截屏/录屏及多任务卡片泄露内容。
   - 支持设置切后台自动锁定回 X Browser、生物识别解锁与电池优化白名单引导。

## Android 系统限制说明

- Android 12+ 系统调用相机/麦克风时，状态栏右上角会由系统强制展示绿色隐私指示灯，应用无法隐藏。
- Android 14+ 要求后台/息屏录像必须通过带通知的 `ForegroundService`（声明 `camera` / `microphone` 类型）运行。

## 自动构建 APK

仓库已配置 `.github/workflows/android-build.yml`，每次推送到 `main` 分支或推送 `v*` 标签都会在 GitHub Actions 中自动执行 `flutter analyze`、`flutter test` 并产出通用与分 ABI 的 Android Release APK。
