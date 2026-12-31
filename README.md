# 星愿Link（XYLink）

面向 **吉利星愿（2025 款）** 车机的 iPhone 端 **CarLink 单模投屏**开源实现：由 iPhone 自己跑起本机 CarPlay 会话，再把 CarPlay 编码画面原帧经 CarLink（OpenXPlay-Stream `oxp-clink`）推送到星愿车机，并回传触控、音乐、导航语音、通话/Siri 语音与车机麦克风。

> 适用设备：iPhone（arm64）、iOS 16.0 及以上，未签名 IPA 通过 **TrollStore** 安装。
> 当前版本：**1.0.0（build 36）**。

---

## 界面截图

| App 界面 | 车机界面 |
| --- | --- |
| <img src="screenshots/app-home.png" width="280" alt="星愿Link App 界面"> | <img src="screenshots/carplay-screen.png" width="560" alt="星愿Link 车机 CarPlay 界面"> |

---

## 它解决什么

吉利星愿 2025 款车机自带 HiCar / CarLink，没有原生 CarPlay。星愿Link 不做协议模拟，而是：

1. 在 iPhone 上启动**本机 CarPlay 无线接收端**；
2. 复用原版无线 CarPlay iAP2 `0x5703` 配置通道完成**车机 Wi-Fi 无感组网**（不调用 `NEHotspotConfigurationManager.apply`），配合 6 位配对码完成首次配对；
3. 通过 CarLink 直连通道（`xylink_link` Rust 静态库）把 CarPlay 画面原帧送给车机出画，触控反向回传，音频分音乐 / 导航提示音 / 通话 Siri 多路送车机。


---

## 主要功能

- **一键连接**：点「启动 CarLink 连接」后自动搜索车机蓝牙并加入车机 Wi-Fi；首次连接在启动按钮上方输入车机屏幕显示的 6 位配对码，配对成功后自动记住并显示「已配对」，必要时可重新配对。
- **连接状态卡**：首页 CarLink 卡片显示 4 个节点——蓝牙配对 → WiFi 组网 → CarLink 连接 → 车机出画，失败时显示原因。
- **投屏与触控**：CarPlay 画面原帧直传车机；支持车机触控回传与关键帧请求；本机不渲染可见预览。
- **画中画保活**：退到后台时使用静态「星愿Link 保持中」画中画卡片保活，不持续渲染视频，降低发热。
- **音频链路**
  - 音乐：AAC 48 kHz 双声道送车机；
  - 导航 / 提示音（流 1）：PCM 16 kHz 单声道，带约 200 ms 起音预卷、60 ms 预缓冲与 20 ms 稳定送帧，避免导航语音开头被吞或起音卡顿；
  - 通话 / Siri（流 2）：实时 PCM，并支持车机麦克风上传；
  - 导航播报时自动压低媒体音量，播报结束后恢复。
- **断连守护**：检测到车机 Wi-Fi 或蓝牙断开时自动停止 CarLink 连接并释放保活/画中画；离开车机后不后台常驻。
- **车辆按钮图标**：CarPlay 车辆按钮默认使用吉利车标，可在设置中自定义照片或恢复默认。
- **诊断日志**：内置诊断日志查看、导出与清理，方便排查连接与音频问题。
- **关于页**：开源项目致谢；以及「支持作者」页面（赞赏码可保存到相册或直接打开微信扫一扫，完全自愿）。

---

## 安装与使用

1. 本仓库仅公开源代码，不随仓库分发预编译 IPA 或 MFi 身份材料。请使用自己按「从源码构建」编译出的未签名 IPA（或维护者另行发布的安装包），用 **TrollStore** 安装（无需 Apple 开发者账号）。
2. 车机端停留在 CarLink 连接页面，记下车机屏幕上显示的 6 位配对码。
3. 打开星愿Link，首次使用在启动按钮上方输入 6 位配对码，点击「启动 CarLink 连接」。
4. 手机自动搜索车机蓝牙、加入车机 Wi-Fi，进入认证、控制通道与设备会话，直到 4 个状态节点全部变绿、车机出画。
5. 后续连接无需再次输入配对码，点启动即可；如需更换/忘记车机，点首页「重新配对」。

**注意**：第一次组网时车机 Wi-Fi 热点刚开启，手机扫描热点可能需要几秒到十几秒，属正常现象。

---

## 从源码构建

仓库只包含源码与构建脚本，**不包含任何 Apple MFi 身份材料**（`Identity/certificate.p7b`、`Identity/leaf.cer`、`Identity/private.x963` 需要你自行准备并放入 `Identity/` 目录，这三个文件已在 `.gitignore` 中忽略，不会被提交）。

环境要求：

- macOS + Xcode（含 iOS 16+ SDK）
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- Rust（`rustup`，需 `aarch64-apple-ios` target，用于编译 CarLink Rust 静态库）
- `ldid`（`ci/package.sh` 会自动下载）

构建：

```bash
# 将你自己的 MFi 身份文件放入 Identity/：certificate.p7b、leaf.cer、private.x963
bash ci/build.sh
```

`ci/build.sh` 依次完成：编译 `oxp-clink` / `xylink_link` Rust 静态库 → XcodeGen 生成 `xylink.xcodeproj` → `xcodebuild`（Release，禁用签名）→ `ci/package.sh` 用 `ldid` 以 `ci/entitlements.plist` 伪签名并打包未签名 IPA（产物：`XYLink-iOS16.ipa`）。

主要目录：

| 目录 | 说明 |
| --- | --- |
| `App/` | 应用界面、CarLink 组网、CarPlay 接收端、音频与保活等 Swift 源码 |
| `Sources/` | CarPlay 协议核心（`TDSCarKitCore`）与加密桥接（`CTDSCarKitCrypto`） |
| `Native/CarLinkDirect/` | `xylink_link` Rust 桥接 crate |
| `Tools/build_carlink_direct.sh` | 拉取并修补 OpenXPlay-Stream 指定 commit，交叉编译 aarch64-apple-ios 静态库 |
| `ci/` | 构建、签名、打包脚本与 entitlements |

---

## 版本与更新记录

见 [CHANGELOG.md](CHANGELOG.md)。

当前 **1.0.0（build 36）**：修复流 1 定时送帧队列 `Data` 切片在第二次导航起音时触发 Swift 运行时崩溃的问题（改为固定容量环形字节缓冲），并统一流 1 语音登记/送包/释放的队列串行与 session 锁保护。

---

## 许可与开源致谢

本项目以 **AGPL-3.0** 为主许可发布（另见根目录 `LICENSE`、`AGPL-3.0.txt`），并保留上游 GPL-3.0 / MIT 许可声明。完整说明见 [NOTICE.md](NOTICE.md) 与 [THIRD_PARTY_NOTICES-XYLink.txt](THIRD_PARTY_NOTICES-XYLink.txt)。

| 上游项目 | 用途 | 许可 |
| --- | --- | --- |
| [xmz28/CarWithin](https://github.com/xmz28/CarWithin) | CarPlay 接收端核心与设置框架基础 | AGPL-3.0 |
| [youcci/playport](https://github.com/youcci/playport)、[shihabal3amri/DiPlay](https://github.com/shihabal3amri/DiPlay)、[shilapi/xcertplay](https://github.com/shilapi/xcertplay) | MFiSAP、Pair-Setup/Verify、控制加密、屏幕与音频流等 CarPlay 接收端协议 | GPL-3.0 / GPL-3.0-or-later |
| [OpenXPlay/OpenXPlay-Stream](https://github.com/OpenXPlay/OpenXPlay-Stream) | `oxp-core` / `oxp-media` / `oxp-clink`，CarLink 直连（Rust 静态库） | AGPL-3.0-only |
| [attaswift/BigInt](https://github.com/attaswift/BigInt) v5.4.0 | Pair-Setup 的 SRP-6a 大整数运算 | MIT |

---

## 声明

- 本项目仅供个人学习与技术交流，与吉利汽车、Apple 无任何关联，也未获其授权或认可。
- 「吉利」车标等商标权利归其权利人所有，App 内仅用于车辆品牌标识显示。
- 本仓库不包含任何 Apple MFi 认证身份文件或 Apple 私有密钥；使用自备 MFi 身份材料的用户请自行确认合规性。
- 车机互联功能依赖车机系统行为，可能随车机 OTA 变化；不同车型/年款未经验证。
