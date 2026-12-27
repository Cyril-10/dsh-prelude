# dsh-prelude

[![Release: v1.4](https://img.shields.io/badge/release-v1.4-A84F32.svg)](https://github.com/Cyril-10/dsh-prelude/releases/tag/v1.4)
[![License: BSD-3-Clause](https://img.shields.io/badge/license-BSD--3--Clause-A84F32.svg)](LICENSE)
[![Upstream: browser-view 0.4.15](https://img.shields.io/badge/upstream-browser--view%200.4.15-5C5954.svg)](NOTICE)
[![CDP: Loopback](https://img.shields.io/badge/CDP-127.0.0.1%3A9225%20%7C%209226-33312E.svg)](#architecture)
[![Agent Tools: 20](https://img.shields.io/badge/agent%20tools-20-7D3620.svg)](#what-it-adds)

An enhanced, resilient live browser setup for **DSH Web** — packaging unified diffs, dual persistent Chromium profiles, host systemd units, an optional desktop handoff launcher, and engineering notes built on top of [`@linxin666/dsh-client-ui-browser-view`](NOTICE) (`v0.4.15`, BSD-3-Clause).

> Keep this repository **outside** the directory mounted as `/workspace` so autonomous agents inside the container cannot modify the scripts, systemd units, or sandbox flags controlling their own browser.

---

## Preview

Here is what the right-hand **Browser** sidebar looks like once fully set up:

```text
┌──────────────────────────────────────────────────────────────────────┐
│ [🔒 Wikipedia ×]  [GitHub Trending ×]  [+]              [Take control]│
│ ←  →  ↻   [ dsh://home                                      ]  [Shot]│
│ [Personal|Testing]  [Desktop|Tablet|Mobile]  [Light|Dark]  [- 100% +]│
├──────────────────────────────────────────────────────────────────────┤
│                                                                      │
│    ╭────────────────────────────────────────────────────────────╮    │
│    │  DSH Prelude                                               │    │
│    │  Always-active persistent browser shared with DSH agents.  │    │
│    │                                                            │    │
│    │  ┌──────────────────────┐   ┌──────────────────────┐       │    │
│    │  │ Wikipedia            │   │ GitHub Trending      │       │    │
│    │  │ en.wikipedia.org     │   │ github.com/trending  │       │    │
│    │  └──────────────────────┘   └──────────────────────┘       │    │
│    │                                                            │    │
│    │          ◎  ◀── agent cursor + click ripple                │    │
│    │             [click · "Wikipedia"]                          │    │
│    │                                                            │    │
│    │  ┌──────────────────────┐   ┌──────────────────────┐       │    │
│    │  │ Hacker News          │   │ The Internet         │       │    │
│    │  │ news.ycombinator.com │   │ ...herokuapp.com     │       │    │
│    │  └──────────────────────┘   └──────────────────────┘       │    │
│    ╰────────────────────────────────────────────────────────────╯    │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```

### Screenshots

| Dark Mode (Wikipedia) | Light Mode (Wikipedia) |
|---|---|
| ![DSH Browser sidebar in dark mode viewing The Starry Night on Wikipedia](docs/assets/preview-dark.png) | ![DSH Browser sidebar in light mode viewing The Starry Night on Wikipedia](docs/assets/preview-light.png) |

| Human Takeover & Tab Protection (GitHub Trending) | Built-in Start Page (`dsh://home`) |
|---|---|
| ![Take control and Protect active on GitHub Trending](docs/assets/preview-cursor.png) | ![DSH Prelude start page](docs/assets/preview-home.png) |

*(Captured using the isolated **Testing** profile with no personal data, cookies, or chat history visible.)*

---

## What It Adds

- **Always-active loopback CDP attachment** — connects directly to your configured Chromium endpoints (`127.0.0.1:9225` and `127.0.0.1:9226`) with automatic session cleanup on disconnect and no silent fallback to an empty isolated browser.
- **Dual persistent profiles** — switch cleanly between **Personal** (saved logins) and **Testing** (clean profile) from the subbar.
- **Live agent cursor & human takeover** — shows pointer movement, action badges, and click ripples (respecting `prefers-reduced-motion`). Click **Take control** to interact directly and pause mutating agent tools until you click **Release**.
- **Tab protection & safe closing** — lock logged-in tabs (`Protect`) so agents cannot overwrite or close them; close unprotected tabs with `×` (including adopted CDP tabs).
- **Full toolbar & containment** — Back/Forward/Reload, single-submit editable address bar (`dsh://home`), viewport presets (Desktop/Tablet/Mobile), Light/Dark color-scheme toggle, persisted page zoom (`50%`–`200%`), dialog banner, and PNG screenshot download.
- **20 agent tools** — keeps the original 11 tools, upgrades `browser_screenshot` (`full_page`, `ref`/`selector` crop, Set-of-Marks `annotate`, `/workspace`-confined `save_path`), and adds 9 more: `browser_wait`, `browser_eval`, `browser_dialog`, `browser_hover`, `browser_select`, `browser_history`, `browser_resize`, `browser_storage`, and `browser_downloads`.
- **Host desktop handoff** — `dsh-browser-desktop.sh` temporarily stops the headless Personal service and launches a visible host Chrome/Chromium window on port `9225` so you can sign in to strict SSO / anti-bot sites and hand the live session straight back to DSH.
- **Subtle styling overlay** — includes a clean local start page (`home.html`) and an optional lightweight CSS overlay (`deploy/container/plugin/warm-editorial-overlay.css`) with high-contrast focus states and dark/light support.

---

## Architecture

```mermaid
flowchart LR
    UI["Your Browser<br/>DSH Web UI (:3080)"] --> DSH["DSH Web + Agent (:3079)<br/>in Container (network=host)"]
    DSH -->|"CDP :9225"| P["Personal Chromium<br/>headless or desktop handoff"]
    DSH -->|"CDP :9226"| T["Testing Chromium<br/>headless (clean profile)"]
    SVC["systemd --user<br/>dsh-cdp-browser{,-testing}.service"] -.-> P
    SVC -.-> T
```

For the full protocol walkthrough, port map, audio mode comparison, and operator runbook, see **[docs/BROWSER_VIEW.md](docs/BROWSER_VIEW.md)**.

---

## Quickstart

### Prerequisites
- Linux host with `systemd --user` and `podman` (or `docker`) running the DSH container with `--network=host`
- Upstream `@linxin666/dsh-client-ui-browser-view` **`v0.4.15`** installed inside the container
- `chrome-headless-shell` (plus minimal fonts and `libsqlite3.so.0` if your container lacks them — see [docs/LESSONS_LEARNED.md](docs/LESSONS_LEARNED.md))
- Optional for desktop handoff: system `google-chrome` or `chromium` (recommended over Playwright-cached binaries for OS AppArmor sandboxing) and `python3`

### 1. Clone and configure overrides (optional)
```bash
git clone https://github.com/Cyril-10/dsh-prelude.git
cd dsh-prelude
cp .env.example ~/.config/dsh-browser.env
# Edit ~/.config/dsh-browser.env if your container name or paths differ from the defaults.
```

### 2. Apply the plugin diffs inside the container
Copy your installed upstream `v0.4.15` package to `DSH_PLUGIN_SRC` (default `/root/.dsh/packages/dsh-browser-view`), then apply the patches:

```bash
cd /root/.dsh/packages/dsh-browser-view
patch -p1 < /path/to/dsh-prelude/deploy/container/plugin/index.js.patch
patch -p1 < /path/to/dsh-prelude/deploy/container/plugin/client.js.patch
# client.js.patch already bundles the CSS overlay (standalone copy in deploy/container/plugin/warm-editorial-overlay.css).
```

Copy `deploy/container/plugin/relink.sh` and `home.html` into `DSH_PLUGIN_SRC`, then sync into `node_modules` as a **real directory** (not a symlink — see [Lessons Learned #1](docs/LESSONS_LEARNED.md#1-symlinks-break-loader-module-resolution-hooks-deepseek-aicordis)):

```bash
podman exec dsh /root/.dsh/packages/dsh-browser-view/relink.sh
podman restart dsh
```

### 3. Install container Chromium launchers & systemd units
```bash
# Inside the container under $DSH_CHROMIUM_ROOT (default /root/.dsh/chromium-bin):
# Copy launch-cdp-persistent.sh, launch-cdp-profile.sh, and fonts/fonts.conf.

# On the host:
mkdir -p ~/.config/systemd/user
cp deploy/systemd/dsh-cdp-browser.service deploy/systemd/dsh-cdp-browser-testing.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now dsh-cdp-browser.service dsh-cdp-browser-testing.service
```

### 4. Install the optional desktop handoff launcher
```bash
install -Dm755 deploy/desktop/dsh-browser-desktop.sh ~/.local/bin/dsh-browser-desktop.sh
install -Dm644 deploy/desktop/dsh-browser-home.html ~/.local/share/dsh-browser-home.html
install -Dm644 deploy/desktop/dsh-browser.svg ~/.local/share/icons/hicolor/scalable/apps/dsh-browser.svg
sed "s|@HOME@|$HOME|g" deploy/desktop/dsh-browser.desktop.in > ~/.local/share/applications/dsh-browser.desktop
```

### 5. Verify health & drift
```bash
curl -sf http://127.0.0.1:9225/json/version
curl -sf http://127.0.0.1:9226/json/version
bash scripts/check-drift.sh
```

---

## Configuration (Environment Variables)

All scripts and systemd units read optional overrides from `~/.config/dsh-browser.env` (see [`.env.example`](.env.example)):

| Variable | Default | Purpose |
|---|---|---|
| `CONTAINER_CLI` | `podman` | Container runtime (`podman` or `docker`) |
| `DSH_CONTAINER` | `dsh` | Name of the running DSH container |
| `DSH_WEB_URL` | `http://127.0.0.1:3080/` | DSH Web UI URL printed by the desktop launcher |
| `DSH_CDP_HOST` | `127.0.0.1` | Loopback bind address for CDP (keep local) |
| `DSH_CDP_PORT` | `9225` | Personal profile CDP port |
| `DSH_CDP_TESTING_PORT` | `9226` | Testing profile CDP port |
| `DSH_CDP_SERVICE` | `dsh-cdp-browser.service` | `systemd --user` unit paused during desktop handoff |
| `DSH_PLUGIN_SRC` | `/root/.dsh/packages/dsh-browser-view` | Enhanced plugin source directory in container |
| `DSH_PLUGIN_TARGET` | `/root/.dsh/profiles/web/node_modules/@linxin666/dsh-client-ui-browser-view` | Installed plugin copy in container |
| `DSH_BACKUP_DIR` | `/root/.dsh/backups/dsh-client-ui-browser-view-orig` | One-time backup of unpatched plugin |
| `DSH_CHROMIUM_ROOT` | `/root/.dsh/chromium-bin` | Portable Chromium + libs + fonts root in container |
| `DSH_PROFILE_DIR` | `/root/.dsh/browser-profile` | Personal persistent profile dir in container |
| `DSH_TESTING_PROFILE_DIR` | `/root/.dsh/browser-profile-testing` | Testing persistent profile dir in container |

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---|---|---|
| `ERR_MODULE_NOT_FOUND: @deepseek-ai/cordis` | Plugin symlinked outside `node_modules` | Run `relink.sh` to copy as a real directory |
| Headless Chromium exits `133` on text or `<select>` | Missing Fontconfig / fonts in container | Provide `fonts.conf` + DejaVu/Liberation/Noto CJK fonts |
| Headless Chromium exits `133` on every `https://` page | Missing `libsqlite3.so.0` for NSS | Add `libsqlite3.so.0*` to `libroot` (`ldd libsoftokn3.so`) |
| Panel stuck on `"No frames yet"` after switching profiles | Stale `lastSeqByTab` sequence counter | Apply updated `client.js.patch` (resets seq map on source change) |
| Strict SSO login page renders blank in headless mode | Anti-bot / WebGL check on `chrome-headless-shell` | Launch `dsh-browser-desktop.sh` and sign in via visible Chromium |
| `No usable sandbox!` on Ubuntu 23.10+ | AppArmor blocks Playwright Chromium userns | Install system `google-chrome` or `chromium` |

See **[docs/LESSONS_LEARNED.md](docs/LESSONS_LEARNED.md)** for full root-cause notes on all 10 issues.

---

## Documentation & Layout

```text
dsh-prelude/
├── docs/
│   ├── BROWSER_VIEW.md          # Architecture manual, CDP/WS protocol & runbook
│   ├── LESSONS_LEARNED.md       # Root-cause debugging notes (10 real bugs)
│   └── assets/                  # Drop README preview screenshots here
├── deploy/
│   ├── systemd/                 # dsh-cdp-browser{,-testing}.service (env-configurable)
│   ├── desktop/                 # dsh-browser-desktop.sh, .desktop.in, .svg, home HTML
│   └── container/
│       ├── chromium-bin/        # launch-cdp-*.sh, fonts.conf
│       └── plugin/              # relink.sh, home.html, CSS overlay, unified diffs
├── scripts/
│   └── check-drift.sh           # Read-only drift check vs live host/container files
├── .env.example                 # Environment override template
├── LICENSE                      # BSD-3-Clause
├── NOTICE                       # Upstream @linxin666/dsh-client-ui-browser-view credit
├── CONTRIBUTING.md
└── SECURITY.md
```

## License

Licensed under the **[BSD-3-Clause License](LICENSE)**. Upstream metadata and unified diffs target `@linxin666/dsh-client-ui-browser-view` (`v0.4.15`, BSD-3-Clause); see **[NOTICE](NOTICE)** for attribution.
