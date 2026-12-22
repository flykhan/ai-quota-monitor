# Changelog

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
