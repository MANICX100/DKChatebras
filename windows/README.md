# DKChatebras for Windows

DKChatebras for Windows is a fast, minimal, dependency-free native desktop client written in **Zig** (0.15.2). It renders directly to a 32-bit Win32 DIBSection framebuffer with analytical anti-aliased geometry, cached GDI TrueType glyph rasterization with automatic fallback fonts, lazy-loaded WinHTTP HTTPS/SSE streaming, and DPAPI credential encryption — with **no Electron, WebView, .NET, RichEdit (`Msftedit.dll`), Common Controls (`comctl32.dll`), C/C++ runtime, or third-party dependencies**.

The stripped standalone `x86_64` release executable is **~284 KiB** and statically imports **5 Windows system DLLs** (`kernel32.dll`, `user32.dll`, `gdi32.dll`, `advapi32.dll`, `ntdll.dll`), targeting **Windows 7 SP1 or later** (`subsystem 6.0`).

Choose **Light**, **Dark**, or **System** above the API key status. The app saves your choice in `HKCU\Software\DKChatebras`. System follows [AppsUseLightTheme](https://learn.microsoft.com/en-us/windows/apps/develop/settings/settings-common) and falls back to dark on older systems. Zig calls the Windows registry APIs through [extern declarations](https://ziglang.org/documentation/0.15.2/#extern) and refreshes on Windows notifications. This adds one system DLL import and avoids a polling thread.

> **API key required:** You need your own Cerebras Cloud API key to use DKChatebras. See [Before You Start: Get a Cerebras API Key](../README.md#before-you-start-get-a-cerebras-api-key-required) for step-by-step account, billing, and key setup instructions.

## Features (Full Parity with Linux v4)

- **Minimal & fast native UI**: Direct Win32 32-bit BGRA DIBSection rendering with analytical anti-aliased rounded geometry, 12 custom vector icons, cached TrueType glyph bitmaps (`Segoe UI`, `Consolas`, automatic symbol/math/emoji/CJK fallbacks), Per-Monitor DPI scaling (`WM_DPICHANGED`), themed DWM titlebar where supported, viewport culling, and 60 fps streaming paint pacing
- **Responsive layout**: Collapsible sidebar that automatically switches to an overlay drawer below `740px` width, top-bar model selector (`gpt-oss-120b`, `gemma-4-31b`), API key modal with peek toggle, empty-state starter prompt cards, toast notifications, custom thin scrollbar, message text selection, per-message copy button, and full Win32 Unicode clipboard copy/cut/paste
- **Rich native Markdown, GFM Tables & LaTeX**: Zero-dependency single-pass parser supporting headings 1–6, nested bold/italic/strikethrough, inline code pills, clickable `http://`/`https://` links, coral-bordered blockquotes, ordered/unordered lists, horizontal rules, fenced code blocks with language headers, bordered auto-sized GFM tables with `<br>` support, balanced-brace LaTeX math normalization (`\frac`, `\underbrace`, Greek & math symbols), and keycap/emoji glyph normalization
- **Direct streaming HTTPS**: Lazy-loaded `winhttp.dll` (respecting system proxy & Windows root certificates) with TLS 1.2/1.3, SSE delta streaming, JSON error extraction, and instant request-handle cancellation
- **Lazy local history**: Compatible JSON format (`%LOCALAPPDATA%\DKChatebras\chats\index.json` + `<uuid>.json`) written atomically (`MoveFileExW` with `MOVEFILE_WRITE_THROUGH`) on a lazy background writer thread so disk I/O never stalls the UI — with automatic one-time migration of legacy `conversations\*.chat` files
- **Credential storage**: Checks `CEREBRAS_API_KEY` environment variable first, then current-user Windows DPAPI-encrypted `%LOCALAPPDATA%\DKChatebras\credentials.dat` (100% compatible with previous Windows releases)

## Keyboard shortcuts

- `Enter` — Send message (`Shift+Enter` for newline)
- `Ctrl+N` — New chat
- `Ctrl+B` — Toggle sidebar
- `Ctrl+K` — Open API key modal
- `Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Ctrl+A` — Clipboard and selection in composer, key modal, or message selection
- `PageUp` / `PageDown` — Scroll conversation
- `Escape` — Close modal/dropdown, clear selection, or stop active generation
- `Ctrl+Q` / `Alt+F4` — Quit

## Benchmarks vs previous C++17 / RichEdit build (`v3`)

Measured on Windows x86_64 with isolated `LOCALAPPDATA` / `DKCHATEBRAS_DATA_DIR`:

| Metric | Old C++17 / RichEdit (`v3`) | New Native Zig / Win32 (`v5`) | Improvement |
| --- | ---: | ---: | ---: |
| Release executable size | 399.5 KiB | **284.0 KiB** | **29% smaller** |
| Direct PE imported DLLs | 9 (`comctl32`, `crypt32`, `dwmapi`, `gdi32`, `kernel32`, `ole32`, `shell32`, `user32`, `winhttp`) | **4** (`kernel32`, `user32`, `gdi32`, `ntdll`) | Lazy-loaded optional DLLs |
| Loaded runtime DLLs (idle) | 45 | **33** | **12 fewer DLLs** |
| Startup to visible window (median, 5 runs) | 100.4 ms | **62.5 ms** | **1.6× faster** |
| Idle Working Set (median) | 14.75 MiB | **14.02 MiB** | Lower working set |
| Idle threads | 2 | **2** | Lazy background writer |
| Markdown parse (2,000 iters, rich doc) | — | **6.56 µs/iter (126.9 MB/s)** | Single-pass native parser |
| Markdown parse + full wrap/table layout | — | **20.37 µs/iter (40.8 MB/s)** | Faster than Linux v4 (40.4 MB/s) |

## Quick install via Scoop

Install directly from [`bucket/dkchatebras.json`](../bucket/dkchatebras.json) in PowerShell:

```powershell
scoop install https://raw.githubusercontent.com/MANICX100/DKChatebras/main/bucket/dkchatebras.json
```

Or add the repository as a Scoop bucket:

```powershell
scoop bucket add dkchatebras https://github.com/MANICX100/DKChatebras && scoop install dkchatebras/dkchatebras
```

*(Don't have [Scoop](https://scoop.sh/) yet? Install it first in PowerShell with `irm get.scoop.sh | iex`.)*

## Build from source

### Requirements

- Windows 7 SP1 or later (TLS 1.2 updates required on Windows 7 to reach `api.cerebras.ai`)
- [Zig 0.15.2](https://ziglang.org/download/) (no Visual Studio Build Tools or CMake required)

### Build, test, and benchmark

From PowerShell in `windows/`:

```powershell
.\build.ps1 -Configuration Release -Clean -Test
```

Or directly with Zig:

```powershell
zig build -Doptimize=ReleaseFast   # builds zig-out\bin\DKChatebras.exe
zig build test                     # runs Markdown, LaTeX, GFM table, JSON, store, and DPAPI tests with leak detection
zig build bench                    # runs Markdown parse + layout throughput benchmark
```

`build.ps1` copies the final release executable to:

```text
build\bin\DKChatebras.exe
```

## Data and privacy

- Protected API key: `%LOCALAPPDATA%\DKChatebras\credentials.dat` (current-user DPAPI, or `CEREBRAS_API_KEY` env var)
- Conversations: `%LOCALAPPDATA%\DKChatebras\chats\index.json` + `<uuid>.json` (override base folder with `DKCHATEBRAS_DATA_DIR`)
- Requests are sent directly to `https://api.cerebras.ai/v1/chat/completions` using Windows' configured WinHTTP proxy behavior.

DPAPI binds the credential ciphertext to the current Windows user profile. Conversation text itself is stored locally but is not encrypted. Prompt history is sent to Cerebras when requesting a completion.
