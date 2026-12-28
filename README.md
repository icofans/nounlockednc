# NoUnlockedNC

在设备已解锁时，阻止从屏幕顶部下拉打开 Notification Center；设备锁定时保持系统原有行为。

## 工程结构

- `Tweak.xm`：SpringBoard hook 实现。
- `NoUnlockedNC.plist`：仅注入 `com.apple.springboard`。
- `Makefile`：默认按 rootless 方式构建，适合现代 Sileo 越狱环境。

## 构建

需要先安装并配置 Theos。当前机器未检测到 Theos，因此本目录已生成源码工程，但尚未在本机完成 `.deb` 编译。

```sh
cd NoUnlockedNC
make package FINALPACKAGE=1
```

如果设备是 rootful 越狱：

```sh
make package THEOS_PACKAGE_SCHEME= FINALPACKAGE=1
```

如果设备使用 RootHide Theos：

```sh
make package THEOS_PACKAGE_SCHEME=roothide FINALPACKAGE=1
```

编译出的 `.deb` 在 `packages/` 目录中，用 Sileo 打开并安装，然后 respring SpringBoard。

## GitHub Actions 构建

`.github/workflows/build.yml` 会在 `main` 分支 push 或手动运行时构建 rootless `.deb`，并同时上传 Actions Artifact、生成 APT 索引和部署到 GitHub Pages。在线仓库使用递增版本号 `0.1.<GitHub Actions 运行号>`。

### 首次启用在线源

1. 在 GitHub 仓库 `Settings` → `Pages` → `Build and deployment` → `Source` 中选择 `GitHub Actions`。
2. 推送到 `main` 或在 `Actions` 页面手动运行 `Build NoUnlockedNC`，等待 `publish-apt-repository` 成功。
3. 在 Sileo 的软件源页面添加：

   ```text
   https://icofans.github.io/nounlockednc/
   ```

仓库是未签名的个人 APT 源；Sileo 若显示来源未签名提示，需要确认信任后继续。也可以从 Actions 运行记录的 `Artifacts` 下载 `NoUnlockedNC-rootless`。

该 workflow 只构建 rootless 版本，适用于 iOS 15+ 的 rootless 越狱环境；如果设备是 rootful 越狱，需要另行调整 `Architecture` 和 Theos 构建方案。

### iDroid 安装后不生效

1. 在 Android 桌面长按 iDroid 图标，打开 iDroid 的设置。在「Sileo 与 rootless 环境」开启后，还要单独打开「启用插件注入」。
2. 在 Sileo 的「已安装」中确认有兼容的注入器（例如 ElleKit）。Sileo 显示 No Unlocked NC 已安装，并不代表插件已加载到 SpringBoard。
3. 停止并重新启动 iDroid 内的 iOS 系统，不要只退出 Sileo。解锁后从 iOS 画面顶部左侧或中间下拉测试；顶部右侧打开的是控制中心，不在拦截范围内。

如果重启后仍无效，在客体终端（如已装的 NewTerm）运行 `cat /var/mobile/Library/NoUnlockedNC.log`。也可以在可用的 iOS 系统日志中搜索 `[NoUnlockedNC]`；iDroid 一般诊断包不一定包含这些行。日志不记录通知内容，SpringBoard 每次启动时会清空上一轮的插件日志。

- `loaded in SpringBoard`：若时间对应本次启动，说明插件已加载，随后会列出启动时找到的手势入口和锁屏接口。若本地文件和系统日志都没有本次启动的记录，先核对注入器或日志是否可用。
- `lock=... decision=...`：现有入口被调用。`unknown` 表示读不到锁屏状态；`block` 表示插件拒绝了该入口；`original` 表示交回系统处理。同一入口的相同锁屏状态和决策只记录一次。

反馈时请附上这些日志行，以及 iDroid 应用版本、iOS 版本和注入器版本。

## 行为说明

- 已解锁：屏幕顶部下拉不会打开通知中心。
- 已锁定：保留锁屏下拉通知的系统行为。
- 不会关闭通知横幅，也不会删除通知记录。
- 现代系统优先拦截 `SBCoverSheetSystemGesturesDelegate`，旧系统提供 `SBNotificationCenterController` 和 `SBSystemGestureManager` 兼容路径。

这是基于 SpringBoard 私有类的 tweak。安装前建议保留 SSH/安全模式入口；如果目标 iOS 版本的私有类发生变化，需要根据 SpringBoard 日志调整 hook。
