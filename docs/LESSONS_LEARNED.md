# Lessons Learned & Debugging Notes

Real bugs hit while building and stabilizing this DSH live browser setup, **why** each happened at the systems level, and the takeaway behind the fix.

---

## 1. Symlinks break loader module-resolution hooks (`@deepseek-ai/cordis`)
- **Symptom:** `ERR_MODULE_NOT_FOUND: Cannot find package '@deepseek-ai/cordis' imported from .../packages/dsh-browser-view/lib/index.js`.
- **Why:** Node ESM resolves bare specifiers relative to a module's **realpath**. Symlinking `node_modules/@linxin666/dsh-client-ui-browser-view` outside `node_modules` bypassed DSH's `dsh-app-boot` resolution hook.
- **Fix:** Sync as a **real directory** via `relink.sh` instead of symlinking.
- **Lesson:** Whenever a plugin host uses path-based ESM hooks or peer singletons, test `import()` against the realpath before assuming symlinks work.

## 2. Minimal containers have no Fontconfig → Skia `SIGTRAP` (exit `133`)
- **Symptom:** `about:blank` worked, then opening any page with `<select>` or text crashed `chrome-headless-shell`:
  `Fontconfig error: Cannot load default config file` → `FATAL: SkFontMgr_FontConfigInterface.cpp:163 Not implemented.`
- **Why:** Skia delegates system font lookup to Fontconfig. With zero `/etc/fonts/fonts.conf` and zero `.ttf`/`.ttc` files, the font manager aborts with `SIGTRAP` (`128 + 5 = 133`).
- **Fix:** Bundled `DejaVu` + `Liberation` + `NotoSansCJK` fonts and a minimal `fonts.conf` under `${DSH_CHROMIUM_ROOT}/fonts/`, wired via `FONTCONFIG_FILE` and `FONTCONFIG_PATH`.
- **Lesson:** Always test headless browsers on real pages (including form controls and CJK text), not just `about:blank`.

## 3. Missing `libsqlite3.so.0` → NSS `FATAL` crash on every HTTPS site
- **Symptom:** HTTP and `data:` URLs worked; every `https://` site crashed Chromium with exit `133`:
  `Error initializing NSS with a persistent database: libsqlite3.so.0: cannot open shared object file` → `FATAL: nss_util.cc:146 nss_error=-5925`.
- **Why:** Chromium's Linux TLS/cert stack uses **NSS** (`libnss3.so` → `libsoftokn3.so`), which `dlopen()`s `libsqlite3.so.0` at runtime when initializing the cert database. Because it is dynamically loaded, startup succeeded and only the **first HTTPS handshake** crashed.
- **Fix:** Added matching Debian `libsqlite3.so.0*` libraries into `${DSH_CHROMIUM_ROOT}/debs/libroot/usr/lib/x86_64-linux-gnu/` and verified `ldd libsoftokn3.so`.
- **Lesson:** Run `ldd` on `dlopen()`ed plugin and crypto libraries (`libsoftokn3.so`), not only on the main executable.

## 4. Stale `lastSeqByTab` dropped fresh frames after profile switch
- **Symptom:** Switching `Personal → Testing → Personal` left the panel permanently on `"No frames yet"` even though Chromium was alive and emitting frames.
- **Why:** The WebSocket client deduplicated frames using `if (event.seq <= lastSeqByTab.get(tabId)) return;`. Switching profiles or reconnecting reset the server's `frameSeq` back to `1`, while the client still remembered `seq: 12` — silently dropping every new frame.
- **Fix:** Clear `lastSeqByTab.clear()` whenever the source key (`mode | activeProfile | cdpEndpoint`) changes, and clear `this.session` automatically on `transport.socket.on("close")`.
- **Lesson:** Pair every monotonic sequence counter with an epoch/source key (or clear high-water marks on epoch change).

## 5. `onKeyDown` + `<form onSubmit>` controlled-input race
- **Symptom:** Typing a URL like `en.wikipedia.org` and pressing Enter logged **two** `navigate` traces and snapped straight back to `dsh://home`.
- **Why:**
  1. `onKeyDown` (`Enter`) called `submitUrl()` and `blur()`, flipping `editingUrl = false` and snapping React's controlled `<input value={editingUrl ? urlDraft : url}>` back to `"dsh://home"`.
  2. `<form onSubmit>` fired immediately after, read `inputEl.value` (`"dsh://home"`), and sent a **second** `navigate-url("dsh://home")`.
- **Fix:** Keep **one** submit path (`<form onSubmit>` only), guard IME composition (`event.nativeEvent.isComposing`), and never call `submitUrl()` inside `onKeyDown`.
- **Lesson:** Never double-handle `Enter` on both `onKeyDown` and `<form onSubmit>` for a controlled React input.

## 6. Hardcoded `5000ms` CDP timeout + fatal `refreshFrame()`
- **Symptom:** Heavy pages threw `Page.captureScreenshot: timed out after 5000 ms` (`command-failed`) and displayed a sticky `"Browser view error"` overlay over a tab that had actually navigated cleanly.
- **Why:** `openExternalSession` hardcoded `timeoutMs: 5e3` while isolated mode used `30s`, and `navigateTo()` treated post-navigation `refreshFrame()` as fatal.
- **Fix:** Increased external CDP timeout to `15s`, caught `refreshFrame()` non-fatally (since `Page.startScreencast` keeps painting + a 1.2s follow-up frame after `navigate-url`), and cleared stale errors on navigation/tab/reload actions.
- **Lesson:** Separate **primary command success** (navigation finished) from **best-effort secondary telemetry** (thumbnail/screenshot capture).

## 7. Strict "lossless JSON" validation rejects `undefined` keys
- **Symptom:** `browser_storage get_cookies` failed with `value is not lossless JSON`.
- **Why:** CDP `Network.getAllCookies` sometimes returns `sameSite: undefined`, which DSH's strict JSON round-trip validator rejects.
- **Fix:** Normalize every cookie field explicitly (`sameSite: typeof c.sameSite === "string" ? c.sameSite : null`, `expires: Number.isFinite(c.expires) ? c.expires : null`).
- **Lesson:** Sanitize third-party RPC objects at your tool boundary before returning them to an LLM harness.

## 8. Nested template-literal escaping bugs
- **Symptom:**
  1. A nested backtick inside `box.style.cssText` caused a `SyntaxError` in `lib/index.js`.
  2. Escaped `\"-1\"` inside `querySelectorAll("[tabindex]:not([tabindex=\"-1\"])")` became invalid JS inside `Runtime.evaluate`, silently returning `annotatedCount: 0`.
- **Fix:** Use plain string concatenation and single-quoted attribute selectors (`[tabindex='-1']`) inside injected `Runtime.evaluate` snippets, and assert `annotatedCount > 0` during live tests.

## 9. Anti-bot WAFs blocking headless Chromium on SSO portals
- **Symptom:** Redirecting to a strict campus/corporate SSO login page (e.g., `sso.example.org`) returned a blank page (`bodyLen: 0`) containing dynamic `<meta>` challenge markup.
- **Why:** Many WAFs run browser/WebGL checks that reject `chrome-headless-shell` (`--disable-gpu`, headless user agent).
- **Fix (legitimate, zero spoofing):** Launch the host **DSH Browser** desktop app (`~/.local/bin/dsh-browser-desktop.sh`), sign in yourself in the real visible Chromium window, and let DSH share that live tab over `127.0.0.1:9225`.

## 10. Ubuntu 23.10+ AppArmor restricts Playwright Chromium's sandbox
- **Symptom:** `FATAL:zygote_host_impl_linux.cc:145 No usable sandbox!` when launching Playwright's downloaded Chromium on Ubuntu.
- **Why:** Ubuntu sets `kernel.apparmor_restrict_unprivileged_userns = 1`. System `google-chrome` / `chromium` ships an AppArmor profile; Playwright's cached binary does not.
- **Fix:** `dsh-browser-desktop.sh` prefers system `google-chrome` / `chromium` (keeping sandboxing intact) and applies `--no-sandbox` **only** when explicitly configured or when launched from the desktop app icon using the Playwright fallback binary.
