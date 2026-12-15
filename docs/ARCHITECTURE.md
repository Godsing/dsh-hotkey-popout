# 架构与二次开发参考（dsh-hotkey-popout）

本文面向需要读懂、调试、修改本插件的工程师，讲清三个部件的职责、通信协议、持久化与扩展点。用户向内容见 [../README.md](../README.md)。所有行为细节以源码为唯一事实来源。

## 1. 三个部件与数据流

| 部件 | 运行位置 | 职责 |
| --- | --- | --- |
| `native/hotkey-helper.swift` | 独立 AppKit 进程（accessory） | Carbon 全局热键、`NSPanel` + `WKWebView` 悬浮窗、窗口几何与外链接管 |
| `index.js` | DSH Host（Node） | helper 生命周期、按需编译、HTTP 路由、事件广播、状态持久化 |
| `client.js` | Web Client（主窗口与悬浮窗两条路径） | 会话导航、闲置/固定决策、设置行、固定按钮与窗口快捷键 |

一次唤出的数据流：

```text
Carbon 热键触发
  → helper stdout 输出 {"type":"hotkey"} 或直接本地 toggle 窗口
  → Host 收到后 broadcast({type:"toggle"|"shown"...})
  → 悬浮窗页面的 /hotkey-popout/wait 长轮询拿到事件
  → client.js summon() 决策：恢复记忆会话或新建会话
```

窗口模式判定：helper 在文档加载前注入 `window.__DSHP_WINDOW__ = true`（`WKUserScript`，document-start）。不用 URL 参数，是因为页面会改写 URL、丢掉 token query。`client.js` 据此区分悬浮窗路径与主窗口路径。

## 2. 启动时序与冷启动自愈

1. Host 插件 `apply` 注入 `webServer`，注册 7 条路由。
2. `buildWindowUrl()` 等 webServer 就绪后，用 `webServer.getOrigin()` 取 origin，再通过 `ctx.emit(webServer, 'webserver/entry-url', origin, entries)` 向认证提供者索取带 `token` 的签名 URL，并追加 `dshp=window`。
3. 拿到 URL 后 `spawn` helper，参数带 `--window-url` 与 `--window-size`，窗口在隐藏中预热。
4. webServer 未就绪时每 250ms 重试，最多约 60 秒；仍失败则以「无窗口」方式启动 helper（热键退化为只激活主窗口），之后每 2 秒探测一次、最多 30 次，URL 可用时自动停掉旧 helper 并换成带窗口的实例。

> **DSH 升级注意：** DSH 0.2.2（connection-page-peer 迁移）移除了 `connection.authenticatedUrl`，签名 URL 改为由 Token 插件经 `webserver/entry-url` 事件贡献。本插件当前实现已迁移；若 `entry-url` 无贡献，会回退到裸 origin 并告警「可能撞登录墙」。

## 3. HTTP 路由（7 条，均为 `kind: 'exact'`，默认需要认证）

| 方法 | 路径 | 用途 |
| --- | --- | --- |
| GET | `/hotkey-popout/state` | 配置、helper 状态、workspace、preset、记忆、diagnostics、推送序号 |
| GET/POST | `/hotkey-popout/memory` | 读写持久化记忆（项目/会话/闲置时钟） |
| GET | `/hotkey-popout/wait?since=N` | 长轮询：返回 `seq>N` 的事件，无事件则挂起 25 秒 |
| GET | `/hotkey-popout/ping` | 当前序号、等待者数量、15 秒内的 display 请求 |
| POST | `/hotkey-popout/trigger` | 合成触发与窗口命令（见下） |
| GET/POST | `/hotkey-popout/settings` | 读写运行时 `idleMinutes` |
| GET/POST | `/hotkey-popout/client-log` | 页面上报的环形探针日志（40 条），用于无控制台核验渲染 |

### 长轮询机制

- 服务端维护单调递增 `seq` 与最近 32 帧的 `eventLog`；`wait` 带 `since` 游标，挂起的请求在新事件到来时立即返回。
- 不用 SSE/流式，是因为 gzip 中间件会缓冲流式响应，延迟不可控。
- 客户端对 `wait` 设置 30 秒硬超时（服务端 25 秒释放 + 5 秒余量）、对 `ping` 设置 8 秒超时，避免 WKWebView 挂起时 fetch 永久冻结事件循环；失败按线性退避重试（`300ms × 失败次数`，封顶 2500ms）。

### 广播事件类型

`toggle`、`shown`、`hidden`、`pinned`、`pin-click`、`idle`、`workspace`、`remember-session`、`navigate`、`open`、`close`。

### `/trigger` 的 `type` 取值

- 窗口控制：`show-window`、`hide-window`、`toggle-window`、`reload-window`、`window-state`、`set-frame`
- 固定：`pin-click`、`toggle-pin`
- 会话/项目：`remember-session`、`set-workspace`、`open-session`、`open`、`close`
- 缺省或其他值：合成一次 `toggle`（等价按热键）

## 4. helper 双向协议（JSON-line，stdout/stdin）

### helper → Host（stdout）

`ready`、`error`、`hotkey`、`window-ready`、`window-preload`、`window`（含 visible/reason）、`window-state`、`pinned`、`menu`、`external-open`。

### Host → helper（stdin）

`set`（改热键）、`show-window`、`hide-window`、`toggle-window`、`window-state`、`set-frame`、`pin`、`toggle-pin`、`reload-window`、`trigger`、`quit`。

### 启动参数

`--key <key> --modifiers <opt+...> [--window-url <url>] [--window-size WxH]`。

## 5. 原生 helper：编译、缓存与权限

- 解析顺序：显式 `helperPath` → 包内 `bin/dsh-hotkey-helper-<arch>`（mtime 新于源码才复用）→ 缓存 `~/Library/Caches/dsh-hotkey-popout/dsh-hotkey-helper-<arch>-<sha12>`，缺失则用 `xcrun swiftc -O` 编译（超时 180 秒），缓存失败再回退 `bin/`。
- Swift 源码是唯一事实来源；编辑 Swift 后因 mtime 变化会自动重编译。
- **权限模型**：Carbon `RegisterEventHotKey` 无需辅助功能/输入监控权限；注册失败进程 `exit(2)`。helper 自带 Edit 菜单（⌘C/V/X/A/Z），保证裸 AppKit 进程里的 WKWebView 能收到粘贴等菜单命令。
- 外链（异 host/port、`mailto:` 等）由 `WKUIDelegate`/`WKNavigationDelegate` 转交系统浏览器，并上报 `external-open`，subframe（应用内浏览器 iframe）不受影响。
- 窗口几何存在固定 suite `com.local.dsh-hotkey-popout`：`dshp.window.frames` 按显示器 id 存原点，`dshp.window.size` 全局存尺寸，最小 360×320。
  - 不能用 `UserDefaults.standard`：它是按进程名分域的，而编译产物名为 `dsh-hotkey-helper-<arch>-<源码 hash>`，每改一次 Swift 源码域就变，用户调好的尺寸与位置会被静默丢弃（回落到 `windowSize` 默认值）。
  - 首次运行会把旧域（`dsh-hotkey-helper-arm64`）的几何迁移进 suite；数值读取走 `NSNumber`，手工用 `defaults write` 写入的整数也能识别。
- 按钮交互：`ItemView` 在 mouseDown 只做按下高亮，mouseUp 且仍在按钮内才触发动作，并保持 120ms 高亮后才收起面板，避免「鼠标还没松开面板就弹出」。

## 5.5 悬浮窗内的链接路由

侧边栏「内置浏览器」在 Electron 主窗口用 `<webview>`；悬浮窗是 WKWebView，没有该标签，`dsh-client-ui-sidebar-browser` 会降级为 sandbox iframe（`IframePresentation`），因此受目标站点的 `X-Frame-Options` 与 CSP `frame-ancestors` 约束，被拒时只会渲染空白。

helper 在文档加载前注入引导脚本（`PopoutWindow.bootstrapScript`）：

- 始终设置 `window.__DSHP_WINDOW__ = true`（窗口模式标识，页面会改写 URL 丢掉 token query，所以不用 URL 参数）。
- `linkHandling: system`（默认）时再安装一个捕获阶段的 click 监听：命中外部 `http(s)` 链接就 `preventDefault` + `stopImmediatePropagation`，改走 `window.open`，由 `WKUIDelegate.createWebViewWith` 收到并 `openExternally` 交给系统浏览器。同源链接不拦截，应用内导航照常。
- `linkHandling: in-app` 时不注入该监听，保留应用自己的「在侧边栏打开」行为。

`WKWebViewConfiguration.preferences.javaScriptCanOpenWindowsAutomatically` 置为 `true`，保证脚本 `window.open` 一定进入 `WKUIDelegate`。回归验证：`tools/link-router-test.swift`（`xcrun swiftc -O -o /tmp/t tools/link-router-test.swift && /tmp/t`）。

## 5.6 供其他插件调用的进程内桥接

`ctx.provide('hotkeyPopout', bridge)` 暴露一个方法：

- `showSession(sessionId)`：把某个会话显示在悬浮窗里。内部先 `broadcast({type:'navigate'})`，再向 helper 发 `{"cmd":"show-window","sticky":true}`，700ms 后检查 client-log 是否收到该会话的 `navigate`，没有就补发一次。

为什么不用 HTTP：`/hotkey-popout/*` 路由默认要求浏览器认证，Host 侧的 `fetch` 没有凭据，会得到 401（`popoutError: "hotkey-popout answered 401"`）。同进程服务调用没有这个问题。

`sticky: true` 是给程序化唤起的：helper 是 accessory 进程，没有用户意图时 `NSApp.activate` 可能拿不到激活，窗口会在 `windowDidResignKey` 里被立刻隐藏。粘滞模式在 `windowDidResignKey` / `didResignActive` 时跳过自动隐藏，直到用户用热键、`⌘W`、`Esc` 或点击面板外收起它。

## 6. 状态与持久化

文件 `$DSH_HOME/hotkey-popout.json`（默认 `~/.dsh/`），写入失败静默、不影响面板：

- `idleMinutes`：运行时设置值。
- `memory`：`workspaceId`、`sessionId`、`presetId`、`hiddenAt`、`lastActivityAt`、`summonBaseline`（用于区分新建会话与既有会话，最多 500 条）。

项目解析优先级：记忆 → `fallbackWorkspace`（id/title/path/路径末段，大小写不敏感）→ 会话数最多且最新 → 第一个。

`localStorage` 键 `dsh.hotkey-popout.v1` 仅用于旧版本一次性迁移，不再是事实源。

## 7. 闲置与固定的判定（client.js）

- `summon()` 在每次唤起时先强制重新拉取 `/state`，对账可能因 WebView 挂起而错过的 pin/记忆事件，再做决策。
- `isStale = 未固定 && idle>0 && since>0 && 无近期 display 请求 && 现在-since > idle 分钟`，其中 `since = max(hiddenAt, lastActivityAt)`。
- `noteHidden()` 在固定时忽略 blur，不写 `hiddenAt`；收到取消固定事件时把 `hiddenAt` 清零并刷新 `lastActivityAt`，重置时钟。
- 外部 `open-session` 有 5 秒宽限；判定 stale 后会再等 260ms 复检，`createSession` 前还会检查一次，避免晚到的导航被覆盖。

## 8. 本地调试

- 看状态：`GET /state`（`helper.running`、`windowReady`、`windowError`、`diagnostics`、`push`）。
- 无热键验证：`POST /trigger` 发 `show-window`/`hide-window`/`reload-window`/`window-state`。
- 看页面探针：`GET /client-log`，关注 `build`（client.js 内 `BUILD` 标记）、`summon`、`new-session`、`unpin-reset-clock` 等事件。
- helper 侧：它的 stderr 会经 Host 的 `logger.debug` 输出注册与窗口信息。

## 9. 常见扩展任务

- **改默认热键/别名规则**：`index.js` 的 `parseHotkey` / `normalizeModifiers`，与 Swift 的 `keyCodes`/`modifierMask` 同步。
- **加一个 Host 广播事件**：`index.js` 的 `broadcast` 发事件 + `client.js` 的 `applyEvent` 加分支，两处配对。
- **加一个窗口控制命令**：`index.js` 的 `triggerHandler` 加 `type` + 经 stdin 下发 + Swift `StdinReader` 加 `case`，三处同步。
- **注入点**：Client 用 `slots.inject('settings.general.item', ...)`（order 31）与 `slots.inject('conversation.session.header.utilities', ...)`；Client inject 的服务见 `client.js` 末尾返回值。

## 10. 依赖的 DSH 表面（升级检查清单）

- Host：`webServer.register/getOrigin`、`webserver/entry-url` 事件、`workspaceRegistry`、`agentPresets`、`permissionPresets`、`workingDirectory`。
- Client：`__ModuleLoader__`、`uiWorkspace.connectWorkspace/openSession`、`workspaces`/`sessions` store 的 ready 状态、`remote.session.list`、slot 名。
- 历史破坏：0.2.2 移除 `connection.authenticatedUrl`（已迁移到 entry-url）。升级 DSH 后若悬浮窗撞登录墙或热键只激活主窗口，优先检查认证 URL 与 helper 启动参数。
