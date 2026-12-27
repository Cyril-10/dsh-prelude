# DSH Browser View — Architecture & Operator Manual

This guide explains how the enhanced DSH live browser setup works from first principles — how your regular browser, container, `systemd --user` units, Chrome DevTools Protocol (CDP), WebSocket streaming, and the 20 agent tools fit together.

---

## 1. Big-Picture Architecture

```mermaid
flowchart TB
    subgraph HUMAN["Linux Desktop Host"]
        WEB["Your Browser<br/>http://127.0.0.1:3080/ (or your LAN host)"]
        DESK["Optional: DSH Browser desktop app<br/>~/.local/bin/dsh-browser-desktop.sh<br/>Replaces :9225 while open"]
    end

    subgraph HOST["Host systemd --user services"]
        SVC1["dsh-cdp-browser.service<br/>(Personal · always on)"]
        SVC2["dsh-cdp-browser-testing.service<br/>(Testing · always on)"]
    end

    subgraph PODMAN["DSH Container (network=host)"]
        PROXY["DSH Proxy :3080<br/>(forwards to :3079)"]
        DSH["DSH Web + Agent :3079<br/>(enhanced browser-view plugin)"]
        C1["Headless Chromium :9225<br/>Personal profile<br/>/root/.dsh/browser-profile"]
        C2["Headless Chromium :9226<br/>Testing profile<br/>/root/.dsh/browser-profile-testing"]
        WS["/workspace/.dsh-downloads<br/>+ screenshots"]
    end

    SITES["Websites<br/>en.wikipedia.org, github.com,<br/>news.ycombinator.com, sso.example.org"]

    WEB -->|"HTTP + WebSocket<br/>(frames, Take control,<br/>Zoom, Protect, ×)"| PROXY
    PROXY --> DSH
    DSH -->|"CDP pipe :9225<br/>(API, NOT a webpage)"| C1
    DSH -->|"CDP pipe :9226<br/>(API, NOT a webpage)"| C2
    SVC1 -.->|"keeps running"| C1
    SVC2 -.->|"keeps running"| C2
    DESK -.->|"stops SVC1 while open;<br/>restarts SVC1 on close"| DSH
    C1 --> SITES
    C2 --> SITES
    DESK --> SITES
    DSH -->|"writes files"| WS
```

### Core mental model: Two Chromium installs, one shared port
When the DSH container uses **`--network=host`**, the container and the Linux host share the same `127.0.0.1` loopback interface:
1. **Inside the container** (`${DSH_CHROMIUM_ROOT:-/root/.dsh/chromium-bin}`): minimal portable `chrome-headless-shell`, extracted Debian runtime libraries (`debs/libroot`), and fonts (`DejaVu`, `Liberation`, `Noto Sans CJK`).
2. **On the Linux host** (prefers system `google-chrome` / `chromium`, falling back to the newest `~/.cache/ms-playwright/chromium-*/chrome-linux*/chrome`): a full visible desktop window with normal GPU/WebGL and native PipeWire/PulseAudio sound.

Whichever process listens on **`127.0.0.1:9225`** is the **Personal** browser DSH attaches to. Launching `dsh-browser-desktop.sh` stops `dsh-cdp-browser.service` while open, lets you sign in to strict anti-bot / SSO sites (for example `sso.example.org`), and hands that exact live session straight to DSH.

---

## 2. Port & Endpoint Map

| Address | Role | Open in your regular browser? |
|---|---|---|
| `http://127.0.0.1:3080/` | DSH Web proxy (set `DSH_WEB_URL` if accessed over LAN/VPN) | **Yes** — main interface |
| `http://127.0.0.1:3079/` | Internal DSH Web origin behind `:3080` | Usually no |
| `http://127.0.0.1:3079/api/dsh-browser-view/state` | Loopback JSON state probe | Debug only |
| `http://127.0.0.1:3079/api/dsh-browser-view/home` | Loopback start page | Debug only |
| `http://127.0.0.1:3079/api/dsh-browser-view/screenshot` | Loopback PNG download (`?full=1&tabId=...`) | Button clicks this |
| `ws://127.0.0.1:3079/api/dsh-browser-view/socket` | Live bidirectional panel WebSocket (v1) | Internal |
| `http://127.0.0.1:9225` | **CDP API** for **Personal** browser | **No** — API pipe, blank page |
| `http://127.0.0.1:9226` | **CDP API** for **Testing** browser | **No** — API pipe, blank page |

> Keep ports `9225` and `9226` bound strictly to `127.0.0.1`. See [SECURITY.md](../SECURITY.md).

---

## 3. How CDP & Screencasting Work

**Chrome DevTools Protocol (CDP)** is the JSON-RPC over WebSocket protocol Chromium speaks for automation and debugging:
- `GET http://127.0.0.1:9225/json/version` returns the browser-level `webSocketDebuggerUrl`.
- `GET http://127.0.0.1:9225/json/list` returns every open tab (`targetInfo`) and its page-level debugger URL.
- DSH attaches once to the browser socket using flattened sessions (`Target.attachToTarget` with `flatten: true`), tagging each command with `sessionId`.

### Combining `Page.startScreencast` and `Page.captureScreenshot`
- **`Page.startScreencast`** is push-based: Chromium sends a base64 JPEG frame **only when the compositor repaints**. Low latency for animation and scrolling, but static pages emit zero frames until something moves.
- **`Page.captureScreenshot`** (`refreshFrame`) is pull-based: forces an immediate snapshot of the current viewport.
- **Together:** we enable `Page.startScreencast` for live motion **and** call a non-fatal `refreshFrame()` on attach, tab switch, tab close, and shortly after navigation — so static pages do not stall on `"No frames yet"`, and slow sites do not surface a sticky screenshot timeout error.

### Coordinate fidelity under resize and zoom
- Both `startScreencast` and `refreshFrame` report `frame.width` / `frame.height` in **CSS viewport pixels** (matching CDP `Input.dispatchMouseEvent` and `element.getBoundingClientRect()`).
- Agent cursor overlays use percentages: `left: (x / frame.width) * 100%`, `top: (y / frame.height) * 100%`.
- Human mouse forwarding reverses it: `x = ((clientX - rect.left) / rect.width) * frame.width`.
- The frame container uses CSS **`container-type: size`** with `max-width: 100cqw; max-height: 100cqh`, so images scale cleanly inside any pane size without vertical overflow or misaligned cursor overlays.

---

## 4. WebSocket Protocol (v1)

Every frame is JSON with `{ "v": 1, "kind": "..." }`.

### Host → Panel events
- `hello` / `state` — `{ tabs, activeTabId, running, mode, activeProfile, profiles, humanControl, activeDialog, viewportPreset, colorScheme, pageZoom, downloadDir, downloadsCount, cdpEndpoint, message? }`
- `frame` — `{ tabId, seq, width, height, data }` (base64 JPEG)
- `cursor` — `{ tabId, x, y, actionKind, label?, deltaX?, deltaY?, at }` (emitted before the click fires so the pointer animation aligns with the action)
- `action` — `{ trace: { tool, summary, at, tabId?, x?, y?, actionKind? } }`
- `error` — `{ code, message }`

### Panel → Host commands
- `attach`, `select-tab`, `close-tab`, `request-frame`
- `take-control` (`active: boolean`), `human-input` (`mouseMoved`, `mousePressed`, `mouseReleased`, `mouseWheel`, `keyDown`, `keyUp`, `insertText`)
- `navigate-url` (`url`), `history-back`, `history-forward`, `reload`, `new-tab` (`url?`)
- `set-viewport` (`preset?`, `width?`, `height?`, `colorScheme?`), `set-zoom` (`zoom`)
- `dialog-action` (`accept`, `promptText?`)
- `switch-profile` (`"personal" | "testing"`), `protect-tab` (`tabId`, `protected`)

---

## 5. Audio Behavior by Mode

| Mode | Audio? | Why |
|---|---|---|
| **DSH Browser desktop app** (`dsh-browser-desktop.sh`) | **Yes** (native) | Runs on host with PipeWire (`$XDG_RUNTIME_DIR/pipewire-0`) / PulseAudio (`$XDG_RUNTIME_DIR/pulse/native`) |
| **Headless container Chromium** (`:9225` / `:9226`) | No | Container does not mount the host audio socket or audio libraries |
| **Remote DSH Web tab** (from another device) | No | CDP `Page.startScreencast` carries JPEG frames only (would require a separate WebRTC/Opus stream) |

---

## 6. File Locations & Repo Mapping

All container paths below reflect defaults in [`.env.example`](../.env.example) and can be overridden via `~/.config/dsh-browser.env`.

| Component | Default Live Location | Repo File |
|---|---|---|
| Enhanced plugin source | `container:/root/.dsh/packages/dsh-browser-view/` | `deploy/container/plugin/` (diffs + metadata) |
| Installed plugin copy | `container:/root/.dsh/profiles/web/node_modules/@linxin666/dsh-client-ui-browser-view/` | Synced via `relink.sh` (real dir, NOT symlink) |
| Original unpatched backup | `container:/root/.dsh/backups/dsh-client-ui-browser-view-orig/` | Created automatically by `relink.sh` |
| Portable Chromium launchers | `container:/root/.dsh/chromium-bin/launch-cdp-*.sh` | `deploy/container/chromium-bin/` |
| Container fonts config | `container:/root/.dsh/chromium-bin/fonts/fonts.conf` | `deploy/container/chromium-bin/fonts.conf` |
| Personal profile | `container:/root/.dsh/browser-profile/` | *(never commit cookies/logins)* |
| Testing profile | `container:/root/.dsh/browser-profile-testing/` | *(never commit)* |
| Downloads folder | `<host-workspace>/.dsh-downloads/` (mounted as `/workspace/.dsh-downloads`) | — |
| Host systemd units | `~/.config/systemd/user/dsh-cdp-browser{,-testing}.service` | `deploy/systemd/` |
| Desktop launcher | `~/.local/bin/dsh-browser-desktop.sh` | `deploy/desktop/dsh-browser-desktop.sh` |
| App launcher entry & icon | `~/.local/share/applications/dsh-browser.desktop` + `icons/.../dsh-browser.svg` | `deploy/desktop/dsh-browser.desktop.in` + `.svg` |
| Host desktop start page | `~/.local/share/dsh-browser-home.html` | `deploy/desktop/dsh-browser-home.html` |
| Host desktop profile | `~/.local/share/dsh-browser-desktop-profile/` | *(never commit cookies/logins)* |
| Optional conflicting plugin disable | `container:/root/.dsh/profiles/web/cordis.patch.yml` | If you also had `dsh-ego-browser` enabled, disable it there |

---

## 7. Operator Runbook

### Check health
```bash
systemctl --user status dsh-cdp-browser.service dsh-cdp-browser-testing.service
curl -sf http://127.0.0.1:9225/json/version
curl -sf http://127.0.0.1:9226/json/version
bash scripts/check-drift.sh
```

### After upgrading `@linxin666/dsh-web-all` via `pnpm`
`pnpm` overwrites `node_modules/@linxin666/dsh-client-ui-browser-view`. Check that your unified diffs still apply cleanly against the new upstream version, then re-sync:
```bash
podman exec "${DSH_CONTAINER:-dsh}" "${DSH_PLUGIN_SRC:-/root/.dsh/packages/dsh-browser-view}/relink.sh"
podman restart "${DSH_CONTAINER:-dsh}"
```

### Inspect Chromium logs
```bash
journalctl --user -u dsh-cdp-browser.service -n 50 --no-pager
journalctl --user -u dsh-cdp-browser-testing.service -n 50 --no-pager
```

### Sign in to strict anti-bot / SSO sites
Launch **DSH Browser** from your app drawer (or run `~/.local/bin/dsh-browser-desktop.sh --url https://sso.example.org/login`), complete login in the visible window, and leave it open. DSH reconnects over `127.0.0.1:9225`. Closing the window automatically restarts the headless container service.

### Roll back the plugin
Restore your saved unpatched backup from `${DSH_BACKUP_DIR:-/root/.dsh/backups/dsh-client-ui-browser-view-orig}` into `${DSH_PLUGIN_TARGET}` and restart the container.
