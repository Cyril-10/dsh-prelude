# Contributing

Contributions that improve portability, reliability, documentation, or test
coverage are welcome.

## Guidelines

1. **No personal data or binaries**: Do not commit browser profiles, cookies,
   LAN IPs, internal/university SSO URLs, local usernames, absolute `/home/<user>`
   paths, or large Chromium/font archives.
2. **Use environment variables**: Any new script or unit file should accept
   overrides via env vars (matching `.env.example`) with generic defaults.
3. **Keep diffs clean**: When updating `deploy/container/plugin/*.patch`, use
   standard `a/` and `b/` headers against the pinned upstream version of
   `@linxin666/dsh-client-ui-browser-view`, and note the version bump in
   `README.md` and `NOTICE`.
4. **Match local checks before opening a PR**:
   - Syntax-check shell scripts: `bash -n deploy/**/*.sh scripts/*.sh`
   - Run `shellcheck` if installed
   - Verify no stray personal paths or secrets appear in `git diff`
   - If you update `deploy/container/plugin/home.html`, update the matching
     embedded `HOME_HTML` string in `deploy/container/plugin/index.js.patch`
   - If you add screenshots, place them under `docs/assets/` (which is
     allow-listed in `.gitignore`)

## Reporting Issues

Include:
- Host OS and container runtime (`podman` / `docker` version)
- Upstream `@linxin666/dsh-client-ui-browser-view` version
- Whether you are running headless container mode or the host desktop launcher
- Relevant log excerpts from `journalctl --user -u dsh-cdp-browser.service`
  (scrubbed of cookies, tokens, and personal URLs)
