# 快捷键悬浮窗（`dsh-hotkey-popout`）

**[English](README.en.md)** | 简体中文

在 Mac 上用**一个全局快捷键**，从任何 App 里唤出 DeepSeek Harness 的悬浮窗：窗口浮在当前应用之上，渲染的就是 Harness 本体，再按一次即隐藏。

![悬浮窗浮在正在使用的应用之上，按 ⌥Space 唤起](assets/popout-over-app.svg)

下面是真实的悬浮窗（渲染的就是完整 Harness 应用）：

![悬浮窗宽态：渲染完整 Harness 应用](assets/popout-wide.png)

![平台](https://img.shields.io/badge/platform-macOS%2013%2B-555)
![类型](https://img.shields.io/badge/DSH-bundle-blue)
![构建](https://img.shields.io/badge/build-%E6%97%A0%E6%9E%84%E5%BB%B6%E6%AD%A5%EF%BC%8C%E9%A6%96%E8%BF%90%E8%A1%8C%E6%8C%89%E9%9C%80%E7%BC%96%E8%AF%91-success)
![权限](https://img.shields.io/badge/%E6%9D%83%E9%99%90-%E6%97%A0%E9%9C%80%E8%BE%85%E5%8A%A9%E5%8A%9F%E8%83%BD-informational)

## 目录

- [它能做什么](#它能做什么)
- [安装](#安装)
- [使用指南](#使用指南)
- [配置](#配置)
- [工作原理](#工作原理)
- [限制](#限制)
- [故障排查](#故障排查)
- [文件](#文件)
- [二次开发](#二次开发)
- [License](#license)

## 它能做什么

- 在任意 App 前台按 `⌥Space`（默认），在**鼠标所在屏幕**唤出悬浮窗，可覆盖全屏应用、跨所有 Space。
- 窗口渲染完整的 Harness Web 应用：Markdown、工具卡片、审批、附件、斜杠命令、模型/权限选择器全部原生可用。
- 失焦自动隐藏；可**固定（pin）**后与主窗口并排使用。
- 闲置一段时间后再次唤出自动开新会话，旧会话保留在侧边栏；**固定期间暂停闲置计时**。
- 配套插件 [`dsh-selection-toolbar-macos`](https://github.com/Godsing/dsh-selection-toolbar) 可把划词处理结果直接弹进本悬浮窗。
- 窗口位置按显示器记忆、尺寸全局记忆。

## 安装

**前置条件**：

- macOS 13 或更高版本。npm 包同时附带 Apple Silicon（arm64）与 Intel（x64）的预编译 helper，并做了 ad-hoc 签名；通常**不需要安装 Xcode**。
- 需要 **DeepSeek Harness 0.2.2+**；0.3 系列需 **0.3.0-rc.2+**。当前版本在 0.3.0-rc.2 上验证。0.2.2 之前的认证 API 与本插件不兼容。
- 只有修改 Swift 源码后重新编译、或预编译二进制不可用时才需要 Xcode 命令行工具（**无需完整 Xcode**）。用 `xcrun --find swiftc` 验证，缺失则运行 `xcode-select --install`。

本插件为纯 ESM、无 install 脚本。优先使用包内预编译 helper；源码更新后会尝试重新编译到 `~/Library/Caches/dsh-hotkey-popout/`，没有编译工具链或编译失败时回退到包内二进制。

三种安装方式任选其一：

1. **图形界面（推荐）**：DeepSeek Harness → **插件** → **添加插件**，输入 `dsh-hotkey-popout`，安装后选择立即启用。
2. **命令行**：

   ```sh
   dsh plugin add dsh-hotkey-popout
   # 使用命名 profile 时：
   dsh plugin --profile <profile> add dsh-hotkey-popout
   ```

3. **本地开发**：克隆本仓库后，在 **插件 → 添加插件** 中选择仓库目录；或让 Agent 用 `plugin_manager` 安装该目录的绝对路径。

若已打开的窗口没有出现设置行，按 `⌘R` 刷新；Host 半区未加载时重启 App。

**验证安装**：在 **设置 → 通用** 看到「闲置后新会话」一行即说明 Client 已加载；在别的 App 前台按 `⌥Space`，悬浮窗出现即成功。若 helper 异常，该行会显示红字原因与手动编译命令。

## 使用指南

### 唤起、隐藏与窗口操作

| 操作 | 效果 |
| --- | --- |
| `⌥Space`（系统全局） | 在鼠标所在屏幕唤出悬浮窗 |
| 再按 `⌥Space` / 点击其他 App（失焦） | 隐藏 |
| 窗口聚焦时 `⌘N` | 新建会话 |
| 窗口聚焦时 `⌘W` | 隐藏悬浮窗 |
| `⌘⇧P` 或会话标题栏的固定图标 | 固定 / 取消固定 |
| 拖动顶部条 | 移动窗口（位置按显示器分别记忆） |
| 拖动边或角 | 缩放（最小 360×320，尺寸所有屏幕共用） |

### 点击链接

悬浮窗里点聊天中的链接，默认交给**系统默认浏览器**打开（`linkHandling: system`）。

原因是侧边栏的「内置浏览器」在 Electron 主窗口里用 `<webview>`，而在悬浮窗的 WKWebView 里只能降级成 `<iframe>`——凡是禁止被嵌入的站点（`X-Frame-Options`、CSP `frame-ancestors`，多数门户与厂商站点都这么做）在内置浏览器里只会显示空白。想要内置浏览器，把 `linkHandling` 改成 `in-app` 即可，但这类站点仍会是空白。

### 闲置与自动新会话

- 计时从窗口**隐藏**开始，而不是从最后一条消息开始。隐藏时长达到 `idleMinutes`（默认 10 分钟，`0` 关闭）后，下次唤出会新建会话；未超时则恢复原会话。
- 实际计时取「隐藏时间」与「最后活动时间」中较新的一个，系统休眠或页面被挂起后仍能正确计时。
- **固定（pin）期间暂停闲置计时**：固定的窗口不会因失焦隐藏，也不会推进闲置时钟；取消固定时会重置时钟，避免一取消就因旧时间戳立刻新建会话。

### 项目记忆

悬浮窗记住自己打开过的项目与会话，由 Host 持久化在 `~/.dsh/hotkey-popout.json`，App 重启、端口变化、helper 重编译都不丢失。项目取值顺序为：

1. 上次记住的项目；
2. `fallbackWorkspace`（按 id / 标题 / 路径 / 路径末段匹配，默认 `dsh-default`）；
3. 会话数最多的项目；
4. 第一个项目。

## 配置

在本包 `cordis.patch.yml` 或 profile 补丁 `~/.dsh/profiles/<profile>/cordis.patch.yml` 的 `config` 下覆盖；非法或缺失值回退默认。本地 link 插件直接改包内 `cordis.patch.yml` 最简单；profile 补丁适合不想改动插件目录的场景（桌面端的 `<profile>` 通常是 `desktop`）。

| 配置键 | 默认值 | 说明 |
| --- | --- | --- |
| `hotkey` | `Option+Space` | 全局快捷键，修饰键 + 单键；功能键支持 `F1`–`F12`，至少需要一个修饰键 |
| `idleMinutes` | `10` | 闲置多少分钟后下次唤出新会话；`0` 关闭，范围 0–1440 |
| `focusOnHotkey` | `true` | 触发时把 Harness App 置前 |
| `fallbackWorkspace` | `dsh-default` | 无记忆项目时的回退项目（id / title / path） |
| `windowSize` | `464x656` | 初始窗口尺寸（pt），格式 `宽x高` |
| `globalHotkey` | `true` | 高级：`false` 时不启动 helper、不显示悬浮窗，仅保留设置行 |
| `nativeWindow` | `true` | 高级：`false` 或非 macOS 时不建原生悬浮窗 |
| `helperPath` | `''` | 高级：显式指定 helper 二进制；留空则按需编译 |
| `linkHandling` | `system` | 悬浮窗里点链接的去向：`system` 用默认浏览器（推荐，始终可用）；`in-app` 用侧边栏内置浏览器 |

```yaml
- id: hotkey-popout
  name: 'dsh-hotkey-popout'
  config:
    hotkey: Option+Space        # 例如 Cmd+Shift+K、Ctrl+Alt+J、F12
    idleMinutes: 10             # 0 表示关闭「闲置自动新会话」
    fallbackWorkspace: dsh-default
    linkHandling: system       # 悬浮窗内链接：system（默认浏览器）或 in-app（侧边栏浏览器）
```

> **注意：**`idleMinutes` 也可在 **设置 → 通用 → 闲置后新会话** 运行时修改，写入 `~/.dsh/hotkey-popout.json`，优先级高于补丁且立即生效。通过 npm 安装时，其他配置请在 profile 的 `cordis.patch.yml` 中覆盖；本地 link 开发时可直接改包内的 `cordis.patch.yml`。

## 工作原理

插件由三部分组成，完整的路由、事件协议与调试方法见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

- **`native/hotkey-helper.swift`（原生 helper）**：一个 AppKit 进程。用 Carbon `RegisterEventHotKey` 注册全局热键（**无需辅助功能/输入监控权限**，其他 App 前台也能触发）；用 `NSPanel` + `WKWebView` 承载无边框悬浮窗，窗口隐藏时预热、加入所有 Space、跟随鼠标屏幕、失焦自动隐藏。窗口模式靠文档加载前注入 `window.__DSHP_WINDOW__ = true` 标识。
- **`index.js`（Host）**：管理 helper 生命周期与 JSON-line 协议，注册 7 条本地 HTTP 路由（状态、记忆、长轮询事件、ping、触发、设置、探针日志），并负责悬浮窗认证 URL 的获取与冷启动重试。
- **`client.js`（Client）**：在悬浮窗页面驱动真实 App 的会话导航（`connectWorkspace` / `openSession`）、闲置与固定逻辑、固定按钮与窗口快捷键；在主窗口注册设置行与 helper 异常红字。

### 为什么需要原生 helper

DSH Host 以纯 Node 方式（`ELECTRON_RUN_AS_NODE=1`）运行在 Electron 主进程下，插件拿不到 `globalShortcut` 和 `BrowserWindow`。独立的 AppKit 进程是用最小代价同时获得**真正的系统级热键**和**可漂浮于任意 Space 的真实窗口**的方式。

## 限制

- 仅支持 macOS。helper 不可用（非 macOS、未装 Xcode 命令行工具、编译失败）时插件不渲染悬浮窗，仅在设置行显示红字与编译命令。
- 悬浮窗是第二份 WebKit 页面，会多占一份内存；预热后首次唤出仍需等待页面首次加载。
- helper 聚焦时会以 accessory 应用出现在菜单栏，名称形如 `dsh-hotkey-helper-arm64`。
- 窗口外观跟随 Harness App 的深浅色设置，而非系统外观。

## 故障排查

| 现象 | 原因 / 排查 | 处理 |
| --- | --- | --- |
| 按快捷键完全无反应 | helper 未运行或编译失败；看设置行红字或 `state.helper.error` | 安装 Xcode CLT，按红字命令手动 `xcrun swiftc -O -o bin/dsh-hotkey-helper-arm64 native/hotkey-helper.swift` |
| 提示热键被占用 | `RegisterEventHotKey` 返回非 noErr，helper 启动失败 | 修改 `hotkey` 换一组组合键 |
| helper 在跑但窗口白屏/撞登录墙 | 认证 URL 未取到；见 `state.helper.windowError` | 用 `reload-window` 触发恢复；冷启动会自动重试，详见架构文档 |
| 闲置后没有按预期新建/恢复 | 固定会暂停计时；`idleMinutes=0` 会关闭规则 | 取消固定或检查设置值 |
| 改了代码不生效 | Client 与 Host 生效方式不同 | 改 `client.js` 后按 `⌘R` 刷新；改 `index.js` 后重启 App；改 Swift 后自动重编译 |

## 文件

```text
index.js                     Host 插件：helper 生命周期、HTTP 路由、目录数据
client.js                    Client 插件：设置行、会话唤起、固定、窗口快捷键
cordis.patch.yml             Bundle 补丁与默认配置
native/hotkey-helper.swift   macOS 全局热键 + 悬浮窗（源码，唯一事实来源）
bin/                         预编译 arm64/x64 helper（npm 包内含；本地被 gitignore，可由源码构建）
docs/ARCHITECTURE.md         深入架构、路由与协议参考
locale/{en,zh}.json          插件名称与描述
icon.svg                     插件图标
assets/                      README 配图（真实截图 + 示意图）
```

## 二次开发

纯 ESM、无构建步骤，改动闭环很短：

- 改 `client.js`（窗口内 UI/行为）→ 窗口 `⌘R` 刷新即可。
- 改 `index.js`（Host 路由、helper 管理）→ 重启 App。
- 改 `native/hotkey-helper.swift` → 按文件 mtime 自动重新编译，缓存目录 `~/Library/Caches/dsh-hotkey-popout/`。
- 路由清单、长轮询事件、helper 双向协议、持久化 schema、常见扩展任务（加热键动作、加广播事件、加窗口命令）见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## License

[MIT](LICENSE)
