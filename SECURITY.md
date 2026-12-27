# Security Policy

Because `dsh-prelude` connects AI agents to a live Chromium instance via the
Chrome DevTools Protocol (CDP), please treat the setup as sensitive local
infrastructure.

## Core Security Boundaries

1. **Bind CDP to loopback only (`127.0.0.1`)**: Never bind `--remote-debugging-address`
   to `0.0.0.0` or expose ports `9225`/`9226` to a LAN or the public internet.
   Anyone who can reach a CDP port can read cookies, execute JavaScript, and
   control the browser.
2. **Never commit browser profiles**: Directories like `browser-profile*/` and
   `~/.local/share/dsh-browser-desktop-profile/` contain active session cookies
   and saved credentials.
3. **Separate Personal and Testing profiles**: Use the `Testing` profile
   (`:9226`) for untrusted sites and automated experiments. Use **Protect** on
   logged-in tabs in the `Personal` profile (`:9225`).
4. **Sandbox trade-offs (`--no-sandbox`)**:
   - Headless container Chromium uses `--no-sandbox` inside the isolated
     container environment.
   - The host desktop launcher prefers system `google-chrome` / `chromium`
     (which keep OS sandboxing enabled via AppArmor) and only adds
     `--no-sandbox` as an explicit fallback for Playwright-cached binaries on
     Ubuntu 23.10+.
5. **Workspace confinement**: Agent file outputs (`save_path` screenshots and
   downloads) are confined to `/workspace` by default.
6. **Keep this repo outside the agent workspace**: Place this repository
   outside the directory mounted as `/workspace` so agents cannot edit the
   scripts, systemd units, or browser sandbox flags controlling their own
   session.

## Reporting a Vulnerability

Please do not open a public issue with live session tokens, cookies, or
working exploit chains against private endpoints. Open a GitHub Security
Advisory (private vulnerability report) on the repository instead.
