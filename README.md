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

将 `NoUnlockedNC` 目录作为一个 GitHub 仓库的根目录上传后，`.github/workflows/build.yml` 会在每次 push 或手动运行时使用 macOS runner 构建 rootless `.deb`。构建完成后，在仓库的 `Actions` → `Build NoUnlockedNC` → 对应运行记录 → `Artifacts` 下载 `NoUnlockedNC-rootless`。

该 workflow 只构建 rootless 版本，适用于 iOS 15+ 的 rootless 越狱环境；如果设备是 rootful 越狱，需要另行调整 `Architecture` 和 Theos 构建方案。

## 行为说明

- 已解锁：屏幕顶部下拉不会打开通知中心。
- 已锁定：保留锁屏下拉通知的系统行为。
- 不会关闭通知横幅，也不会删除通知记录。
- 现代系统优先拦截 `SBCoverSheetSystemGesturesDelegate`，旧系统提供 `SBNotificationCenterController` 和 `SBSystemGestureManager` 兼容路径。

这是基于 SpringBoard 私有类的 tweak。安装前建议保留 SSH/安全模式入口；如果目标 iOS 版本的私有类发生变化，需要根据 SpringBoard 日志调整 hook。
