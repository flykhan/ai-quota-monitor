# Changelog

## v0.3.0（未发布）

项目正式改名为 **QuotaLens（额度透镜）**，并换上暖橙 + 深墨的全新视觉。

### Changed
- **改名 QuotaLens**：应用显示名统一为 `QuotaLens`，常量集中在 `lib/app_info.dart` 的 `kAppName`，Android / iOS / Windows / Web 清单同步更新；上游 `lwh0630/TokenBar` 的署名保留在 README 与 `NOTICE.md`。
- **新 logo**：暖橙色透镜 / 光圈标识，由 `tool/gen_icons.py` 统一重绘全平台图标（桌面、托盘、Android、iOS、Web、Windows 安装包）。
- **主题**：整体换为「暖橙 + 深墨」——accent 色、`GlassColors` 玻璃色板、环境光晕与图表 `seriesPalette` 全部重调。
- **应用内环境变量**（设置 → 环境变量）：key/value 只存系统安全存储，注入 CLI 子进程，错误信息自动脱敏为 `***`（v0.2.1 引入，本版随改名一并发布）。
- **阿里云 AK/SK**：`bl` 适配器支持填 Access Key ID / Secret，或复用 `BAILIAN_ACCESS_KEY_ID` / `BAILIAN_ACCESS_KEY_SECRET`，无需先跑 `bl auth login`（v0.2.1 引入）。

### Added
- **Android proot 环境（内测）**：APK 内置 `proot` / `proot-loader` 与 Alpine rootfs，首次使用自动安装 Node/npm 与 `bailian-cli` / `@volcengine/ark-cli` / `mmx-cli`；「设置 → Linux 环境（Android）」可选 apk 镜像源（默认中科大）并自检。火山 / 阿里两家在手机上暂未开放添加账户。

## v0.2.1 (2026-12-22)

### Added
- **应用内环境变量配置**：设置 → 环境变量，可添加/编辑/删除 key/value；值只存系统安全存储（Android Keystore / Linux libsecret），CLI 子进程会收到这些变量，错误信息里的值自动替换为 `***`。
- 阿里云 `bl` 适配器支持 **AK/SK**：可填 Access Key ID / Secret，或复用应用级环境变量（`BAILIAN_ACCESS_KEY_ID` / `BAILIAN_ACCESS_KEY_SECRET`），无需先跑 `bl auth login`。
- `CliExecutor` 增加 `environment` 参数；`FetchContext.environment` 注入应用级变量。

### Changed
- 火山 `arkcli` 适配器也会收到应用级环境变量（如 `ARKCLI_AGENT_PLAN_API_KEY`）。

## v0.2.0 (2026-12-22)

新增 4 家套餐/余额 provider，覆盖 dsh-tui 已配置的四个渠道。

### Added
- **MiniMax M Plan**（`minimax-plan`）：官方 `GET /backend/account/token_plan/remains_percent`，解析 5 小时 / 周额度、百分比字符串、`status=3` 隐藏、`used/total` 归一化；旧端点仅在网络/5xx 时降级。
- **火山方舟 Agent Plan**（`volc-ark-plan`）：通过本机官方 `arkcli usage plan --format json` 读取 5 小时 / 周 / 月额度；支持个人版 / 团队版 / 共享池，CLI 缺失或未登录时给出可操作提示；仅桌面端。
- **阿里云百炼 Token Plan**（`aliyun-token-plan`）：通过本机官方 `bl usage token-plan --output json` 读取个人版 5 小时 / 7 天 / 月额度；同时检查退出码与 JSON `error`；仅桌面端。
- **LongCat**（`longcat`）：粘贴 `longcat.chat` Cookie，读取资源包 / 加油包额度；会话失效映射为明确错误；非官方接口。
- 新增 `CliExecutor` 抽象与 `ProcessCliExecutor`（条件导入，Web/Android 不引用 `dart:io`）；`FetchContext.cli` 与 `UsageProvider.isCliAvailable()`。
- 新增 4 个 provider 图标（`aliyun-token-plan`、`longcat`、`minimax-plan`；火山用首字母回退）。

### Changed
- Provider 注册表扩展到 7 家；`addDetectedAccounts` 会检测本机 `arkcli` / `bl` 并自动添加 CLI 账户。
- 更新 README、图标说明与测试。

### Known limitations
- 火山 / 阿里两家仅 Linux 桌面可用（依赖本机 CLI 登录）；Android 不显示。
- LongCat 为非官方 Cookie 接口，会话会过期，需要重新粘贴。
- MiniMax 按量余额需要 Admin Key，本版本不展示。

## v0.1.0 (2026-12-22)

首个公开版本：基于 [TokenBar](https://github.com/lwh0630/TokenBar) `ac17a9c` 的官方 API 优先最小 fork。

### Added
- 仅通过官方公开 API 查看余额：
  - DeepSeek `GET https://api.deepseek.com/user/balance`（多币种，总额/充值/赠送）
  - Kimi / Moonshot `GET /v1/users/me/balance`（中国站 / 国际站）
  - OpenRouter `GET /api/v1/credits`、`GET /api/v1/key`
- Linux 桌面 + Android 客户端（Flutter 一套代码）：托盘、Android 原生桌面小组件、历史快照、通知、可选自托管快照同步、CLI/server 包。
- 自定义更新源指向 `flykhan/ai-quota-monitor`（自动检查默认关闭）。

### Security
- 移除安全存储失败时的明文 `fallback.<key>` 降级；密钥仅保存在系统安全存储，失败时只保留于本次会话内存。
- 启动时清理历史遗留的 `fallback.*` 明文副本；旧账户 JSON 中的 `secret` 字段不再被采信。
- 应用不再读取浏览器 Cookie、不再传 CLI fallback / Claude token refresh；移除数据源开关；默认关闭相关设置。
- 移除 Codex 重置券本地 OAuth 读取/刷新链路；旧版 Claude/Codex/Cursor 等账户不会触发本地凭据读取，可在账户页删除。
- DeepSeek 移除平台 `userToken` 路径；错误信息中的密钥（含 JSON 凭据包）在缓存/显示/同步前脱敏。

### Changed
- Provider 注册表裁剪为 DeepSeek / Moonshot / OpenRouter；同步裁剪图标、演示数据、provider 链接与测试。
- DeepSeek 严格解析：保留全部币种，缺失/畸形/重复币种直接报错，不再静默显示 0。
- Linux CMake 增加 `-Wno-deprecated-declarations`，修复新 clang/libayatana 下 `tray_manager 0.5.0` 构建失败。
- 更新中文/英文界面文案，不再引导用户使用 Cookie / 本机登录。
- 归档上游 README 为 `README.upstream.md` / `README.upstream.zh-CN.md`。

### Fixed
- 旧版被移除 provider 的账户编辑不再崩溃（编辑项隐藏，显示“不支持的服务”）。
- 桌面端环境变量导入不再重复添加同 provider 账户。
- 自动更新检查默认关闭，避免旧配置在启动时访问网络。

### Known limitations
- 暂只支持上述 3 家；MiniMax M Plan / GLM Coding Plan 等留待后续按官方文档接入。
- 应用显示名与包名仍为 TokenBar / `dev.tokenbar.app`。
- Linux 托盘仅菜单（GNOME 需 AppIndicator 扩展）；未在真机完整验证 Linux 托盘/Flatpak 与 Android 小组件/Doze。
- 未构建 Windows / macOS / iOS 发布包。
