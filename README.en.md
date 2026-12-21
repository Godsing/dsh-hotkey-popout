# Hotkey Popout (`dsh-hotkey-popout`)

English | **[简体中文](README.md)**

Summon a DeepSeek Harness floating panel from any app on your Mac with one global hotkey. The panel floats above your current application, renders the real Harness app, and hides again on the second press.

![The floating panel above the app you are using, summoned with ⌥Space](assets/popout-over-app.svg)

Here is the real panel (it renders the full Harness app):

![The floating panel rendering the full Harness app](assets/popout-wide.png)

![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-555)
![Type](https://img.shields.io/badge/DSH-bundle-blue)
![Build](https://img.shields.io/badge/build-no%20build%20step%2C%20compiled%20on%20demand-success)
![Permissions](https://img.shields.io/badge/permissions-no%20Accessibility%20needed-informational)

## Table of contents

- [What it does](#what-it-does)
- [Install](#install)
- [Usage](#usage)
- [Configuration](#configuration)
- [How it works](#how-it-works)
- [Limits](#limits)
- [Troubleshooting](#troubleshooting)
- [Files](#files)
- [Developing](#developing)
- [License](#license)

## What it does

- Press `⌥Space` (default) while any app is frontmost to summon the panel on the **screen under your mouse**, covering full-screen apps and spanning every Space.
- The panel renders the full Harness web app: Markdown, tool cards, approvals, attachments, slash commands, and the model/permission pickers are all native.
- It hides automatically on focus loss, or can be **pinned** to sit side by side with the main window.
- Re-summoning after an idle period starts a fresh session while the old one stays in the sidebar; **the idle clock is suspended while pinned**.
- The companion plugin [`dsh-selection-toolbar-macos`](https://github.com/Godsing/dsh-selection-toolbar) can send text-selection results straight into this panel.
- Window position is remembered per display and size is shared across displays.

## Install

**Requirements:**

- macOS 13 or newer. The npm package includes prebuilt helpers for both Apple Silicon (arm64) and Intel (x64), ad-hoc signed, so **Xcode is normally not required**.
- **DeepSeek Harness 0.2.2+**; on the 0.3 line, **0.3.0-rc.2+** is required. Verified on 0.3.0-rc.2. The authentication API before 0.2.2 is incompatible.
- Xcode command line tools are needed only to rebuild after changing the Swift source or when the prebuilt binary is unusable (**the full Xcode app is not required**). Verify with `xcrun --find swiftc`; if missing, run `xcode-select --install`.

The plugin is plain ESM with no install scripts. It uses the bundled prebuilt helper first; after a source change it tries to rebuild into `~/Library/Caches/dsh-hotkey-popout/`, falling back to the bundled binary when no toolchain is available or compilation fails.

Pick any of these install paths:

1. **UI (recommended):** DeepSeek Harness → **Plugins** → **Add plugin**, enter `dsh-hotkey-popout`, then choose to enable it immediately.
2. **CLI:**

   ```sh
   dsh plugin add dsh-hotkey-popout
   # For a named profile:
   dsh plugin --profile <profile> add dsh-hotkey-popout
   ```

3. **Local development:** clone this repository, then select its folder under **Plugins → Add plugin**, or ask an agent to install that absolute directory through `plugin_manager`.

If the settings row does not appear in an already-open window, press `⌘R`; restart the app if the Host half did not load.

**Verify:** a “New session after idling” row appears under **Settings → General**, meaning the Client loaded; pressing `⌥Space` from another app shows the panel. If the helper fails, that row shows a red error and the manual compile command.

## Usage

### Summon, hide, and window actions

| Action | Effect |
| --- | --- |
| `⌥Space` (global) | Summon the panel on the screen under the mouse |
| `⌥Space` again / clicking another app (focus loss) | Hide |
| `⌘N` while the panel is focused | New session |
| `⌘W` while focused | Hide the panel |
| `⌘⇧P` or the pin icon in the session header | Pin / unpin |
| Drag the top strip | Move the window (position remembered per display) |
| Drag an edge or corner | Resize (minimum 360×320; size shared across displays) |

### Opening links

Links in a chat message open in the **system default browser** by default (`linkHandling: system`).

The Sidebar's in-app browser uses `<webview>` in the Electron main window, but inside this panel's WKWebView it can only fall back to a sandboxed `<iframe>`. Sites that forbid embedding (`X-Frame-Options`, CSP `frame-ancestors` — most portals and vendor sites do) render blank there. Set `linkHandling` to `in-app` to keep the Sidebar browser, though those sites will still be blank.

### Idle and auto-new-session

- The clock starts when the window is **hidden**, not from the last message. After it stays hidden for `idleMinutes` (default 10 minutes; `0` disables it), the next summon starts a new session; otherwise the previous session is restored.
- The clock uses the newer of “hidden time” and “last activity time”, so it stays correct after system sleep or a suspended page.
- **The idle clock is suspended while pinned:** a pinned panel neither hides on focus loss nor advances the clock; unpinning resets the clock so an old timestamp cannot trigger a new session immediately.

### Remembered project

The panel remembers the project and session it opened, persisted by the Host in `~/.dsh/hotkey-popout.json`, so it survives restarts, port changes, and helper recompiles. The project resolves in this order:

1. the previously remembered project;
2. `fallbackWorkspace` (matched by id / title / path / path basename, default `dsh-default`);
3. the project with the most sessions;
4. the first project.

## Configuration

Override under `config` in this package’s `cordis.patch.yml` or the profile patch `~/.dsh/profiles/<profile>/cordis.patch.yml`; invalid or missing values fall back to defaults. For a local link plugin, editing the package’s own `cordis.patch.yml` is simplest; the profile patch suits anyone who would rather not touch the plugin folder (on desktop, `<profile>` is usually `desktop`).

| Key | Default | Description |
| --- | --- | --- |
| `hotkey` | `Option+Space` | Global hotkey: modifiers plus one key; function keys `F1`–`F12`, at least one modifier required |
| `idleMinutes` | `10` | Minutes hidden before the next summon starts a new session; `0` disables, range 0–1440 |
| `focusOnHotkey` | `true` | Bring the Harness app to the front when the hotkey fires |
| `fallbackWorkspace` | `dsh-default` | Fallback project when nothing is remembered (id / title / path) |
| `windowSize` | `464x656` | Initial window size in points, `widthxheight` |
| `globalHotkey` | `true` | Advanced: `false` skips the helper and shows no floating panel, keeping only the settings row |
| `nativeWindow` | `true` | Advanced: `false` or non-macOS skips the native floating panel |
| `helperPath` | `''` | Advanced: explicit helper binary; empty compiles on demand |
| `linkHandling` | `system` | Where links open inside the panel: `system` uses the default browser (recommended, always works); `in-app` keeps the Sidebar browser |

```yaml
- id: hotkey-popout
  name: 'dsh-hotkey-popout'
  config:
    hotkey: Option+Space        # e.g. Cmd+Shift+K, Ctrl+Alt+J, F12
    idleMinutes: 10             # 0 disables "new session after idling"
    fallbackWorkspace: dsh-default
    linkHandling: system       # panel links: system (default browser) or in-app (Sidebar browser)
```

> **Note:** `idleMinutes` can also be changed at runtime under **Settings → General → New session after idling**; it is written to `~/.dsh/hotkey-popout.json`, takes precedence over the patch, and applies immediately.

## How it works

The plugin has three parts. The full route table, event protocol, and debugging guide live in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) (Chinese only for now).

- **`native/hotkey-helper.swift` (native helper):** an AppKit process. It registers the global hotkey through Carbon `RegisterEventHotKey` (**no Accessibility or Input Monitoring permission**, fires while another app is frontmost) and hosts the borderless floating window with `NSPanel` + `WKWebView`, preloaded while hidden, joined to every Space, following the mouse screen, and auto-hiding on focus loss. Window mode is flagged by injecting `window.__DSHP_WINDOW__ = true` before the document loads.
- **`index.js` (Host):** manages the helper lifecycle and its JSON-line protocol, registers seven local HTTP routes (state, memory, long-poll events, ping, trigger, settings, probe logs), obtains the panel’s authenticated URL, and retries during cold boot.
- **`client.js` (Client):** drives real app session navigation inside the panel (`connectWorkspace` / `openSession`), the idle and pin logic, the pin button and window shortcuts, and registers the settings row plus the red helper-error hint in the main window.

### Why a native helper

The DSH Host runs as plain Node (`ELECTRON_RUN_AS_NODE=1`) under the Electron main process, where a plugin cannot reach `globalShortcut` or `BrowserWindow`. A separate AppKit process is the smallest way to get both a **true system-wide hotkey** and a **real window that floats across every Space**.

## Limits

- macOS only. When the helper is unavailable (non-macOS, missing Xcode CLT, compile failure) the plugin renders no panel and only shows a red hint with the compile command in the settings row.
- The panel is a second WebKit page and costs extra memory; even preloaded, the first summon waits for the page’s initial load.
- While focused, the helper appears in the menu bar as an accessory app named like `dsh-hotkey-helper-arm64`.
- The panel follows the Harness app’s light/dark setting, not the system appearance.

## Troubleshooting

| Symptom | Cause / check | Fix |
| --- | --- | --- |
| Hotkey does nothing | Helper not running or compile failed; see the red settings row or `state.helper.error` | Install Xcode CLT, then run the printed `xcrun swiftc -O -o bin/dsh-hotkey-helper-arm64 native/hotkey-helper.swift` |
| Hotkey reported as taken | `RegisterEventHotKey` returns non-noErr and the helper exits | Change `hotkey` to another combination |
| Helper runs but the panel is blank or hits the login wall | Authenticated URL unavailable; see `state.helper.windowError` | Send `reload-window`; cold boot retries automatically, see the architecture doc |
| Idle new/restore does not behave as expected | Pinning suspends the clock; `idleMinutes=0` disables the rule | Unpin or check the setting |
| Code changes do not apply | Client and Host reload differently | `⌘R` after editing `client.js`; restart after `index.js`; Swift edits recompile automatically |

## Files

```text
index.js                     Host plugin: helper lifecycle, HTTP routes, catalog data
client.js                    Client plugin: settings row, summon, pin, window shortcuts
cordis.patch.yml             Bundle patch and default configuration
native/hotkey-helper.swift   macOS global hotkey + floating panel (source of truth)
bin/                         Prebuilt arm64/x64 helpers (included in the npm package; gitignored locally, buildable from source)
docs/ARCHITECTURE.md         In-depth architecture, routes, and protocol reference
locale/{en,zh}.json          Plugin name and description
icon.svg                     Plugin icon
assets/                      README images (screenshots and diagrams)
```

## Developing

Plain ESM with no build step keeps the feedback loop short:

- Edit `client.js` (in-window UI/behavior) → refresh the window with `⌘R`.
- Edit `index.js` (Host routes, helper management) → restart the app.
- Edit `native/hotkey-helper.swift` → recompiles automatically by file mtime into `~/Library/Caches/dsh-hotkey-popout/`.
- The route table, long-poll events, helper bidirectional protocol, persistence schema, and common extension tasks (add a hotkey action, broadcast event, or window command) are documented in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## License

[MIT](LICENSE)
