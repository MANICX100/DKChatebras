# DKChatebras

[![Latest Release](https://img.shields.io/github/v/release/MANICX100/DKChatebras?style=flat-square&color=ff5b38&label=release)](https://github.com/MANICX100/DKChatebras/releases/latest)
[![Release Date](https://img.shields.io/github/release-date/MANICX100/DKChatebras?style=flat-square&color=blue)](https://github.com/MANICX100/DKChatebras/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/MANICX100/DKChatebras/total?style=flat-square&color=brightgreen)](https://github.com/MANICX100/DKChatebras/releases)
[![Web Deploy](https://img.shields.io/github/actions/workflow/status/MANICX100/DKChatebras/pages.yml?style=flat-square&label=web%20deploy)](https://github.com/MANICX100/DKChatebras/actions/workflows/pages.yml)
[![Live Web App](https://img.shields.io/badge/web%20app-live-ff5b38?style=flat-square&logo=githubpages&logoColor=white)](https://manicx100.github.io/DKChatebras/)
[![Last Commit](https://img.shields.io/github/last-commit/MANICX100/DKChatebras?style=flat-square)](https://github.com/MANICX100/DKChatebras/commits/main)
[![Repo Size](https://img.shields.io/github/repo-size/MANICX100/DKChatebras?style=flat-square)](https://github.com/MANICX100/DKChatebras)
[![Stars](https://img.shields.io/github/stars/MANICX100/DKChatebras?style=flat-square)](https://github.com/MANICX100/DKChatebras/stargazers)
[![Issues](https://img.shields.io/github/issues/MANICX100/DKChatebras?style=flat-square)](https://github.com/MANICX100/DKChatebras/issues)

[![Linux](https://img.shields.io/badge/Linux-C17%20%7C%20X11%20%2B%20FreeType2-FCC624?style=flat-square&logo=linux&logoColor=black)](linux/README.md)
[![Windows](https://img.shields.io/badge/Windows-Zig%20%7C%20Win32%20DIB-0078D6?style=flat-square&logo=windows&logoColor=white)](windows/README.md)
[![Scoop](https://img.shields.io/badge/Scoop-dkchatebras-0078D6?style=flat-square&logo=windows&logoColor=white)](bucket/dkchatebras.json)
[![Android](https://img.shields.io/badge/Android-Java%20%2B%20Zig%20JNI%20%7C%20API%2023--37-3DDC84?style=flat-square&logo=android&logoColor=black)](android/README.md)
[![Web](https://img.shields.io/badge/Web-Zig%20Wasm%20%2B%20Vanilla%20JS-F7DF1E?style=flat-square&logo=webassembly&logoColor=black)](https://manicx100.github.io/DKChatebras/)
[![Android License](https://img.shields.io/badge/Android%20license-MIT-blue?style=flat-square)](android/LICENSE)
[![Linux License](https://img.shields.io/badge/Linux%20license-GPL--3.0--or--later-blue?style=flat-square&logo=gnu&logoColor=white)](linux/COPYING)

[![Linux Binary](https://img.shields.io/badge/Linux%20binary-204%20KiB-2ea44f?style=flat-square)](linux/README.md#benchmarks-vs-previous-builds-v3-gtk4--v4-c17)
[![Linux Startup](https://img.shields.io/badge/Linux%20startup-42.6%20ms-2ea44f?style=flat-square)](linux/README.md#benchmarks-vs-previous-builds-v3-gtk4--v4-c17)
[![Linux Parse+Layout](https://img.shields.io/badge/Linux%20parse%2Blayout-97.5%20MB%2Fs-2ea44f?style=flat-square)](linux/README.md#benchmarks-vs-previous-builds-v3-gtk4--v4-c17)
[![Linux Direct Libs](https://img.shields.io/badge/Linux%20direct%20libs-6-2ea44f?style=flat-square)](linux/README.md#benchmarks-vs-previous-builds-v3-gtk4--v4-c17)
[![Android APK](https://img.shields.io/badge/Android%20APK-227%20KiB%20release%20%2F%20351%20KiB%20debug-2ea44f?style=flat-square)](android/README.md#benchmarks-vs-previous-javalight-build-v1v5)
[![Android Zig JNI](https://img.shields.io/badge/Android%20Zig%20JNI-115.8%20MB%2Fs-2ea44f?style=flat-square)](android/README.md#benchmarks-vs-previous-javalight-build-v1v5)
[![Web Payload](https://img.shields.io/badge/Web%20payload-33.2%20KiB%20gzip-2ea44f?style=flat-square)](#web)
[![Web Zig Wasm](https://img.shields.io/badge/Web%20Zig%20Wasm-59.4%20MB%2Fs-2ea44f?style=flat-square)](#web)
[![No Electron or WebView](https://img.shields.io/badge/Electron%20%2F%20WebView-none-ff5b38?style=flat-square)](#dkchatebras)
[![Cerebras API](https://img.shields.io/badge/API-Cerebras%20SSE-7c3aed?style=flat-square)](https://cerebras.ai/)
[![Models](https://img.shields.io/badge/Models-gpt--oss--120b%20%7C%20gemma--4--31b-555555?style=flat-square)](#dkchatebras)

DKChatebras is a fast, local Cerebras chat client with native Android, Windows, and Linux editions plus the original dependency-light web app.

All editions support:

- Cerebras streaming chat completions
- `gpt-oss-120b` and `gemma-4-31b`
- Locally stored API-key management
- Lazy conversation history: metadata loads at startup; messages load only when selected
- Plain-text streaming followed by one-pass native or sanitized HTML-style Markdown formatting
- New, delete, and cancellable conversations

## Before You Start: Get a Cerebras API Key (Required)

> [!IMPORTANT]
> **A Cerebras API key is required to use DKChatebras.**
> DKChatebras is a free client app — it does **not** include built-in AI credits or a subscription. Your messages go directly from your device to Cerebras, so you need your own Cerebras Cloud account and API key before the app can answer prompts.

Never used an API key before? Follow these 4 quick steps:

### 1. Create a Cerebras Cloud account
1. Open [**cloud.cerebras.ai**](https://cloud.cerebras.ai/) in your browser.
2. Click **Sign Up** and create an account (using email, Google, or GitHub).

### 2. Set up billing / add prepaid credits
Cerebras uses **prepaid pay-as-you-go credits** (similar to topping up a gift card — **not** a recurring monthly subscription):
1. In the Cerebras Cloud Console, open the **Billing** / **Pay as you go** tab.
2. **Add a payment card:** Adding a verified card unlocks a one-time **$5 promotional credit** (valid for 30 days) so you can try it out — you are not charged just for adding a card.
3. **Buy credits when ready:** Click **Add Credits** to top up your balance (deposits start at **$10 USD**). Buying credits upgrades your account to the **Developer** tier with higher rate limits and larger context windows.
4. **Stay in control of spending:**
   - **Auto-Recharge is OFF by default.** If your balance reaches \$0, requests simply stop until you choose to add more credits — no surprise bills.
   - You only pay for the exact tokens you send and receive. Check current per-model rates at [**cerebras.ai/pricing**](https://www.cerebras.ai/pricing) and monitor your spend anytime under **Usage Monitoring → Cost**.

### 3. Generate and copy your API key
1. In the left sidebar of [**cloud.cerebras.ai**](https://cloud.cerebras.ai/), click **API Keys** (if you are on a paid account, select a project first).
2. Click **Generate API Key**, type a label like `DKChatebras`, and confirm.
3. **Copy the key right away** (it looks like `csk-...`). For security, Cerebras will not display the full key again once you close the popup.
4. Treat your API key like a password — never post it publicly or commit it to Git.

### 4. Paste your key into DKChatebras
- **Linux:** Click the key icon in the top bar (or press `Ctrl+K`), paste your key, and click **Save Key** (or set the `CEREBRAS_API_KEY` environment variable).
- **Windows:** Click **API Key** in the top bar (or press `Ctrl+K`), paste your key, and click **Save Key** (encrypted with Windows DPAPI, or set the `CEREBRAS_API_KEY` environment variable).
- **Android:** Tap **API Key** in the top bar (or the status footer in the sidebar), paste your key, and tap **Save Key** (encrypted in Android Keystore).
- **Web:** Click **API Key** in the top bar (or press `Ctrl+K`), paste your key, and click **Save Key** (saved in browser `localStorage`).

## Theme

Open the sidebar and choose **Light**, **Dark**, or **System** above the API key status. Dark uses true black (`#000000`) for the sidebar, chat, composer, menus, dialogs, code blocks, and table bodies. Borders separate messages and controls, while selections retain their highlights. System is the default and follows changes while the app is running. Each client remembers its own choice.

The web app follows the browser's color preference. Windows follows the app color setting. Linux uses the XDG Settings portal through an optional `libsystemd` library. If the desktop setting is unavailable, the native apps fall back to dark. Android follows the device night mode.

## Web

The root `index.html`, `styles.css`, `light.css`, `app.js`, and **native Zig WebAssembly engine** (`dkmd.wasm`) implement the web edition with **zero third-party JS dependencies** (`marked` and `DOMPurify` removed).

```sh
python -m http.server 8080
```

Open `http://localhost:8080`, click **API Key** (or press `Ctrl+K`), and save your Cerebras API key. It stores locally in browser `localStorage`, and conversation summaries + messages use separate IndexedDB stores (100% compatible with previous versions). A source key in `config.js` remains an optional migration fallback.

Anyone with access to the browser profile or developer tools can read a web-stored key. Use the web edition only on a trusted local profile.

### Web performance & benchmarks vs previous JS (`marked` + `DOMPurify`) build

| Metric | Old JS (`marked` + `DOMPurify`) | New Native Zig Wasm (`v8`) | Improvement |
| --- | ---: | ---: | ---: |
| Markdown + LaTeX + table parse (2,000 iters, 873B doc) | 106.21 µs/iter (7.8 MB/s, excl. DOMPurify) | **14.01 µs/iter (59.4 MB/s)** | **7.6× faster** (and >10× incl. sanitize) |
| Markdown/sanitize payload | 72.2 KiB JS (`marked` + `DOMPurify`) | **43.5 KiB raw / 15.5 KiB gzip** (`dkmd.wasm`) | **40% smaller**, zero third-party JS |
| Total web payload | 115.9 KiB raw | **106.8 KiB raw / 32.3 KiB gzip** | Smaller even with full desktop UI parity |
| XSS / DOM safety | `innerHTML` + `DOMPurify` | **Direct `createElement` + `textContent`** | Zero `innerHTML`, zero XSS surface |
| Steady-state Wasm RAM | — | **512 KiB** (zero growth across 2,000 parses) | Deterministic arena reset |

To rebuild `dkmd.wasm` from `web/native/src/*.zig` (requires Zig 0.16+):

```sh
./web/native/build-wasm.sh
```

## Android

**Author** Dan Kendall · [MIT License](android/LICENSE)

[Download the installable Android v11 APK](https://github.com/MANICX100/DKChatebras/releases/download/v11/DKChatebras-v11-android-debug.apk) (debug signed). The optimized release APK is unsigned and requires signing before installation.

`android/` contains a fast, minimal native Android Views + **native Zig JNI** (`libdkmd.so`) application targeting Android 17 / API 37 with no WebView, Compose, AndroidX, Kotlin stdlib, or third-party runtime dependencies.

- Footprint: **~227 KiB** R8-shrunk release APK / **~351 KiB** debug APK (including zero-dependency, 16 KB-aligned Zig `libdkmd.so` for `arm64-v8a`, `armeabi-v7a`, `x86_64`, and `x86`)
- Minimum: Android 6.0 / API 23 (earliest practical baseline for native Android Keystore AES-GCM key generation)
- Appearance: Light, Dark, and System themes, 12 custom vector icons, responsive docked sidebar (`>= 740dp`) / overlay drawer (`< 740dp`), empty-state starter cards, custom model dropdown & API key modal with eye peek toggle, per-message copy button, fenced code containers with language headers, LaTeX math symbols, and bordered GFM tables
- Native Zig Markdown JNI: parses rich Markdown + LaTeX + GFM tables at **115.8 MB/s** (`7.19 µs/iter`) with zero libc dependencies
- Streaming feedback: 60 fps batched streaming updates with blinking coral cursor and subtle system-controlled haptic ticks throttled to 80 ms
- History: private metadata index plus separate atomic JSON chat files
- Debug APK: `android/app/build/outputs/apk/debug/app-debug.apk`

Build and install from `android/`:

```sh
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

See [`android/README.md`](android/README.md) for installation, native Zig JNI build instructions, benchmarks, and architecture details.

## Windows

`windows/` contains a minimal, performance-first native Zig Win32 application using direct 32-bit DIBSection rendering, GDI TrueType glyph caching, lazy-loaded WinHTTP, and DPAPI — with full UI and feature parity with the Linux v4 edition and no Electron, WebView, .NET, RichEdit, or third-party runtime requirement.

- Footprint: **~284 KiB** stripped standalone x64 executable (5 direct system DLL imports)
- Compatibility target: Windows 7 SP1 or later (`subsystem 6.0`, no static Windows 8/10/11 imports)
- Appearance: responsive light and dark interface with collapsible/overlay sidebar, bordered GFM tables, LaTeX math symbol normalization, fenced code containers, and Per-Monitor DPI scaling
- API key: `CEREBRAS_API_KEY` env var or current-user Windows DPAPI encryption (compatible with previous Windows releases)
- History: metadata index plus separate per-conversation JSON files written atomically on a lazy background writer thread (with automatic migration from legacy `.chat` files)
- Release executable: `windows/build/bin/DKChatebras.exe`

### Quick install via Scoop

Install directly from the Scoop manifest ([`bucket/dkchatebras.json`](bucket/dkchatebras.json)) in PowerShell:

```powershell
scoop install https://raw.githubusercontent.com/MANICX100/DKChatebras/main/bucket/dkchatebras.json
```

Or add this repository as a Scoop bucket for easy `scoop update dkchatebras` updates:

```powershell
scoop bucket add dkchatebras https://github.com/MANICX100/DKChatebras && scoop install dkchatebras/dkchatebras
```

*(Don't have [Scoop](https://scoop.sh/) yet? Install it first in PowerShell with `irm get.scoop.sh | iex`.)*

### Build from source

From PowerShell in `windows/`:

```powershell
.\build.ps1 -Configuration Release -Clean
```

Windows 7 requires current TLS 1.2 and root-certificate servicing to reach the Cerebras HTTPS endpoint. See [`windows/README.md`](windows/README.md) for details.

## Linux

`linux/` contains a minimal, performance-first native C17 Linux client using direct X11 (MIT-SHM), FreeType2, Fontconfig, and lazy-loaded system OpenSSL — with no Electron, WebView, GTK, Qt, or GLib runtime.

- Footprint: **~204 KiB** stripped standalone executable (6 direct shared libraries)
- Appearance: responsive light and dark interface with HiDPI (`Xft.dpi`/`DK_DPI`) scaling, collapsible/overlay sidebar, programmatic `_NET_WM_ICON` brand icon, composer vertical scrolling, focus-aware caret/border pausing, bordered GFM tables, LaTeX math symbol normalization, and fenced code containers
- API key: `CEREBRAS_API_KEY` env var, Secret Service (`secret-tool`), or `0600` local config fallback
- History: metadata index plus separate per-conversation JSON files written asynchronously on a lazy background writer thread (100% compatible with previous Linux versions)

### Quick install (x86_64)

Privileged commands below use [`doas`](https://wiki.archlinux.org/title/Doas) ([OpenDoas install & setup guide](https://github.com/Duncaen/OpenDoas)) by default, with `sudo` alternatives provided.

Install directly into `/usr/local/bin/dkchatebras` with `doas`:

```sh
curl -fsSL https://github.com/MANICX100/DKChatebras/releases/download/v10/DKChatebras-v10-linux-x86_64 -o /tmp/dkchatebras && doas install -Dm755 /tmp/dkchatebras /usr/local/bin/dkchatebras && rm -f /tmp/dkchatebras
```

Or with `sudo`:

```sh
curl -fsSL https://github.com/MANICX100/DKChatebras/releases/download/v10/DKChatebras-v10-linux-x86_64 -o /tmp/dkchatebras && sudo install -Dm755 /tmp/dkchatebras /usr/local/bin/dkchatebras && rm -f /tmp/dkchatebras
```

### Build from source

From `linux/`:

```sh
make release
make test
make bench
./build/dkchatebras
```

Build standalone release binary and portable `.tar.gz` bundle:

```sh
./packaging/build-release.sh v10
```

See [`linux/README.md`](linux/README.md) for build dependencies, keyboard shortcuts, installation, and benchmarks against the previous GTK4 edition.

## Privacy

Requests go directly from each client to `https://api.cerebras.ai/v1/chat/completions`. Conversation content remains local until included as context in a Cerebras request. Native editions protect API keys with their platform credential facilities; conversation text itself is not encrypted.
