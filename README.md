# QuotaLens（额度透镜）

**QuotaLens** 是一个面向 **Linux 桌面 + Android** 的 AI 余额 / 套餐用量查看工具：优先使用厂商**官方公开 API**，凭证只保存在本机系统安全存储中。项目由 AI Quota Monitor 改名而来，基于上游 [TokenBar](https://github.com/lwh0630/TokenBar)（MIT）裁剪改造；暖橙 + 深墨主题，配一枚暖橙色透镜 / 光圈 logo。

> 支持 7 家：DeepSeek、Kimi/Moonshot、OpenRouter、MiniMax M Plan（API Key）；火山方舟 Agent Plan、阿里云百炼 Token Plan（本机官方 CLI，仅桌面）；LongCat（粘贴 Cookie，非官方接口）。Claude / Codex / Cursor / Copilot / GLM 等 provider 的实现文件仍在仓库中（未注册、不会出现在 UI 或刷新路径中），后续按需重新接入。

## 下载与发布

- GitHub Releases：<https://github.com/flykhan/ai-quota-monitor/releases>
- **v0.2.1** 产物（文件名仍沿用上游 `tokenbar-` 前缀，应用本身已改名 QuotaLens）：
  - `tokenbar-v0.2.1-linux-x64.tar.gz`（解压后运行 `./token_bar`）
  - `tokenbar-v0.2.1-android-arm64-v8a.apk`（绝大多数现代手机）
  - `tokenbar-v0.2.1-android-armeabi-v7a.apk`（32 位老设备）
  - `tokenbar-v0.2.1-android-x86_64.apk`（模拟器）
  - `SHA256SUMS.txt`（SHA-256 校验和）
- Android release APK 使用本项目自建签名；后续升级必须使用同一 keystore。签名材料不提交到仓库。
- 当前发布未签名/未公证 Windows、macOS、iOS 包；如需这些平台请自行构建。

## 已支持服务

| 服务 | 查询内容 | 凭证 | 数据来源 | 平台 |
| --- | --- | --- | --- | --- |
| **DeepSeek** | 账户余额（多币种；总额 / 充值 / 赠送） | API Key | `GET https://api.deepseek.com/user/balance` | Linux + Android |
| **Kimi / Moonshot 开放平台** | 可用余额 / 现金余额 / 代金券余额（中国站 / 国际站） | API Key | `GET https://api.moonshot.cn/v1/users/me/balance` / `https://api.moonshot.ai/v1/users/me/balance` | Linux + Android |
| **OpenRouter** | Credits 余额（需 Management Key）+ 当前 Key 限额/用量 | Management Key / API Key | `GET https://openrouter.ai/api/v1/credits`、`GET https://openrouter.ai/api/v1/key` | Linux + Android |
| **MiniMax M Plan** | 5 小时 / 周额度（百分比 + 重置时间） | M Plan 订阅 Key | `GET https://api.minimax.cn/backend/account/token_plan/remains_percent` | Linux + Android |
| **火山方舟 Agent Plan** | 5 小时 / 周 / 月额度（个人版 / 团队版 / 共享池） | 本机 `arkcli` 登录态 | `arkcli usage plan --format json` | 仅 Linux 桌面 |
| **阿里云百炼 Token Plan** | 5 小时 / 7 天 / 月额度（个人版） | 本机 `bl` + AK/SK 或控制台登录态 | `bl usage token-plan --output json` | 仅 Linux 桌面 |
| **LongCat** | 资源包 / 加油包 token 额度 | 粘贴 `longcat.chat` Cookie | 控制台接口（非官方） | Linux + Android |

- OpenRouter 普通推理 Key 只能拿到 **Key 级限额/用量**，不是账户 Credits 余额；账户余额需要 Management Key 或管理员创建的个人 Key。
- DeepSeek 没有官方 token 用量 API，本工具只显示官方余额；DeepSeek 平台 `userToken` 路径已移除。
- Kimi 中国站与国际站 Key 不互通，添加账户时需选对区域。
- MiniMax 的 M Plan 订阅 Key 与按量 API Key 不通用；按量余额需要 Admin Key（本工具不展示）。
- 火山 / 阿里两家是**本机官方 CLI 适配器**：需要先安装 `arkcli` / `bl`，目前仅桌面端开放；Android 端已内置 proot + Alpine 运行环境（内测，见下），但这两家尚未在手机上开放添加账户。
- 阿里云的 `bl` 支持两种认证：在账户里填 **Access Key ID / Secret**（无人值守，推荐），或先用 `bl auth login --oauth` 登录控制台。AK/SK 通过 `BAILIAN_ACCESS_KEY_ID` / `BAILIAN_ACCESS_KEY_SECRET` 注入子进程，不落盘、不进日志；也可以直接在「设置 → 环境变量」里配置。
- LongCat 没有官方 API Key 余额接口，只能粘贴登录后的 Cookie（非官方接口，可能失效）；API Key 仅用于推理。

## 相对上游的改动

- **品牌**：应用显示名改为 **QuotaLens（额度透镜）**，统一常量在 `lib/app_info.dart` 的 `kAppName`；新 logo 为暖橙色透镜 / 光圈，主题换成「暖橙 + 深墨」（accent、玻璃色板与图表调色板）。
- **裁剪 provider**：`ProviderRegistry` 只注册上述 7 家；UI 服务列表、provider 图标与链接同步维护。
- **新增 CLI 适配器**：`volc-ark-plan`（arkcli）与 `aliyun-token-plan`（bl）通过 `Process.run` 调用本机官方 CLI，解析 JSON；CLI 缺失/未登录时给出可操作提示。CLI 执行器用条件导入（`cli_executor_io.dart` / `cli_executor_stub.dart`），Web/Android 不会引用 `dart:io`。
- **新增 LongCat Cookie 适配器**：手动粘贴 Cookie，不读浏览器；错误映射为「会话已失效」。
- **安全加固**：
  - 移除安全存储失败时的明文 `fallback.<key>` 写入；密钥只进系统密钥库（Linux libsecret / Android Keystore）。安全存储不可用时密钥**仅本次会话保存在内存**，重启后需重新输入。
  - 应用不再读取浏览器 Cookie、不执行 CLI 回退、不刷新 Claude OAuth token；设置页移除了数据源开关并将默认值改为关闭。
  - DeepSeek 只保留官方 API Key 字段，移除平台 `userToken` 选项。
  - 自动更新检查默认关闭（`autoCheckUpdates = false`）。
- **DeepSeek 解析**：保留 `balance_infos` 中所有币种，缺失/空余额返回错误而不是静默显示 0；单币种时保持原有 credit id，多币种按币种生成独立行。
- **Linux 构建**：`linux/CMakeLists.txt` 的编译选项增加 `-Wno-deprecated-declarations`，修复新 clang/libayatana 下 `tray_manager 0.5.0` 因弃用警告失败的问题（无需再手动设置 `CXXFLAGS`）。
- **文档**：上游 README 归档为 `README.upstream.md` / `README.upstream.zh-CN.md`。

## 构建与测试

要求：Flutter **3.47.9**（Dart 3.13.7）。当前版本在 Linux x64 上已验证：`flutter analyze` 0 问题，549 个测试通过（app 211 + core 334 + server 4），Linux release 与 Android release/debug 构建通过。

```bash
flutter pub get
flutter analyze
flutter test
(cd packages/tokenbar_core && dart test)
(cd packages/tokenbar_server && dart test)
```

### Linux（x64）

系统依赖（Debian/Ubuntu 名称）：`clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libsecret-1-dev libayatana-appindicator3-dev`。

```bash
flutter build linux --release
# 产物：build/linux/x64/release/bundle/（约 30 MB）
```

- 运行需要 GTK 3、`libsecret`（需有已解锁的 keyring，如 GNOME Keyring / KWallet）和 `libayatana-appindicator3`。
- Linux 托盘只提供菜单（无左键弹面板）；GNOME 需要安装 AppIndicator 扩展。
- 托盘不可用或没有 keyring 时会降级（窗口模式 / 本次会话输入），但 Linux 构建目前仍未在真机完整验证。

### Android

需要 JDK 17 + Android SDK（platform 36、build-tools 36.0.0；首次构建会自动安装 NDK 28.2 与 CMake 3.22.1）。

```bash
flutter build apk --debug
# 产物：build/app/outputs/flutter-apk/app-debug.apk（约 170 MB，含 arm64-v8a / armeabi-v7a / x86_64）
```

- 当前包名仍是 `dev.tokenbar.app`，minSdk 24 / targetSdk 36；release 构建需配置 `android/key.properties` 或对应环境变量。
- 桌面小组件使用原生 `TokenBarWidgetProvider`；通知在 Android 13+ 需要 `POST_NOTIFICATIONS` 运行时权限。

### Android proot 环境（内测）

Android 端内置 **proot + Alpine rootfs**，可以在手机上跑 `bl` / `arkcli` 等 CLI：

- `proot` 与 `proot-loader` 以 `lib*.so` 形式随 APK 打包（SELinux 只允许 `nativeLibraryDir` 执行），Alpine rootfs 是 `assets/alpine-rootfs.tar.gz`，首次使用时解压到应用数据目录。
- 首次运行会安装 Node/npm 与 `bailian-cli` / `@volcengine/ark-cli` / `mmx-cli`（幂等，标记文件 `.bootstrap-v1`），**约 2–5 分钟**，需要网络。
- 「设置 → Linux 环境（Android）」可选择 apk 镜像源（默认中科大，另有清华 / 阿里 / 腾讯 / 官方），并提供「测试 Linux 环境」自检按钮。
- 目前仍是内测：CLI 服务（火山 / 阿里）在手机上尚未开放添加账户，桌面端走的是本机 `ProcessCliExecutor`。

### Android 签名（release）

- **keystore（构建）**：`~/.config/ai-quota-monitor/android-release.jks`
- **keystore（权威备份）**：`~/Documents/AndroidKeystores/ai-quota-monitor/android-release.jks`
- **alias**：`ai-quota-monitor`
- **口令**：`signing.env` 的 `ANDROID_STORE_PASSWORD` / `ANDROID_KEY_PASSWORD`（文件权限 600）
- **证书 SHA-256**：`F7:99:05:7F:0A:9D:AC:8D:BF:94:83:BD:9D:67:4F:54:7B:2E:2A:CD:1A:AD:F4:DC:41:06:E6:61:99:42:F5:46`
- **构建**：
  ```bash
  set -a; . ~/.config/ai-quota-monitor/signing.env; set +a
  flutter build apk --release --split-per-abi
  ```
- **备份**：keystore 与 `signing.env` 必须一起备份；云端是 AES-256 加密的 `android-keystores-<日期>.7z`（见 `~/Documents/AndroidKeystores/BACKUP.md`）。
- **警告**：丢失 release keystore = 已安装 APK 无法再升级；泄露 = 可被冒充发布更新。不要提交到 Git，不要发到聊天/截图。

## 环境变量

设置 → **环境变量** 可以添加 key/value（例如 `BAILIAN_ACCESS_KEY_ID` / `BAILIAN_ACCESS_KEY_SECRET`、`ARKCLI_AGENT_PLAN_API_KEY`）。

- 值只保存在系统安全存储（Android Keystore / Linux libsecret），不写 shared_preferences、不进日志。
- CLI 子进程会收到这些变量；错误信息里的变量值会自动替换成 `***`。
- 适合给 `bl` / `arkcli` 等 CLI 注入 AK/SK，避免在 shell 里导出。

## 界面预览

以下截图来自 demo 模式（虚构数据），应用名为 **QuotaLens**，主题是新的「暖橙 + 深墨」配色。

![QuotaLens 仪表盘（浅色）](docs/screenshots/windows-dashboard.png)
![QuotaLens 仪表盘（深色）](docs/screenshots/windows-dashboard-dark.png)
![QuotaLens 设置（浅色）](docs/screenshots/windows-settings.png)
![QuotaLens 设置（深色）](docs/screenshots/windows-settings-dark.png)
![QuotaLens 托盘面板](docs/screenshots/windows-tray-panel.png)
![QuotaLens 托盘面板（深色）](docs/screenshots/windows-tray-panel-dark.png)
![QuotaLens Android 仪表盘](docs/screenshots/android-dashboard.png)
![QuotaLens Android 设置](docs/screenshots/android-settings.png)

## 安全与隐私

- API Key / Cookie 只通过 `flutter_secure_storage` 存取（Android Keystore / Linux libsecret）；`AccountConfig.toJson()` 不包含密钥；同步 server 只收快照，不收凭证。
- 不读取浏览器 Cookie（LongCat 需要用户**手动粘贴** Cookie）、不读取本机 CLI 登录、不刷新第三方 token；余额查询只向厂商官方主机发起请求（`api.deepseek.com`、`api.moonshot.cn` / `api.moonshot.ai`、`openrouter.ai`、`api.minimax.cn` / `api.minimax.io`、`longcat.chat`），火山/阿里两家由本机官方 CLI（`arkcli` / `bl`）代查。
- LongCat 是非官方控制台接口，会话会过期；`user-current` 响应含 token/phone，绝不写日志。
- 可选自托管同步仍保留（仅快照）；可选的手动更新检查会访问 GitHub 上本仓库的 Releases；自动更新检查默认关闭。
- 旧版（上游 TokenBar 时期）遗留的 Claude/Codex/Cursor 等账户不会触发任何本地凭据读取或非官方请求，可在账户页直接删除。

## 已知限制 / 后续

- 只覆盖 3 家官方余额接口；MiniMax M Plan / GLM Coding Plan 等套餐额度留待后续按官方文档接入。
- 应用显示名已改为 **QuotaLens**（`lib/app_info.dart` 的 `kAppName`），包名仍为 `dev.tokenbar.app`，更新检查指向本仓库 `flykhan/ai-quota-monitor`。
- 未在真实设备上验证 Linux 托盘/Flatpak、Android 小组件/Doze 与 Android proot 环境；首次使用请先在目标机器上跑通。
- 上游的 `.github/release` 工作流仍按原 TokenBar 名称/流水线编写，产物文件名沿用 `tokenbar-` 前缀；后续可再改写 CI。

## 上游与许可证

- 基于 [lwh0630/TokenBar](https://github.com/lwh0630/TokenBar) 提交 `ac17a9c`，MIT License；保留 `LICENSE` 与 `NOTICE.md`（其中包含 CodexBar 的 MIT 归属）。
- Provider 头像来自 CodexBar（MIT），为各自厂商商标；品牌化发布前请确认使用方式。
- 本项目与 DeepSeek、月之暗面、OpenRouter、TokenBar 官方均无关联。
