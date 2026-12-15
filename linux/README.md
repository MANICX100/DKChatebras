# DKChatebras for Linux

DKChatebras for Linux is a fast, minimal, dependency-light native desktop client written in C17. It talks directly to X11 (with MIT-SHM), FreeType2, Fontconfig, and lazy-loaded system OpenSSL (`libssl.so.4` / `libssl.so.3` / `libssl.so.1.1`) — with **no Electron, WebView, GTK, Qt, GLib, libsoup, json-glib, or libsecret**.

The stripped release executable is **~204 KiB** and links directly to **6 system libraries** (`libX11`, `libXext`, `libfreetype`, `libfontconfig`, `libm`, `libc`).

Choose **Light**, **Dark**, or **System** at the bottom of the sidebar. The choice is saved in `$XDG_CONFIG_HOME/dkchatebras/theme` (normally `~/.config/dkchatebras/theme`). System uses the [XDG Settings portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.Settings.html) and falls back to dark when unavailable. Install the optional libsystemd headers (241 or later) before building to enable live desktop detection. The library is loaded dynamically at runtime. The C client uses [sd-bus poll integration](https://www.freedesktop.org/software/systemd/man/latest/sd_bus_get_fd.html) to receive changes without a polling timer or extra thread.

> **Note on privilege elevation:** Commands below use [`doas`](https://wiki.archlinux.org/title/Doas) by default. See the [ArchWiki `doas` guide](https://wiki.archlinux.org/title/Doas) or [OpenDoas on GitHub](https://github.com/Duncaen/OpenDoas) for how to install and configure `doas` on Linux. Equivalent `sudo` alternatives are included alongside each command.

## Features

- **Minimal & fast native UI**: Direct X11 + MIT-SHM ARGB32 software rendering with analytical anti-aliased rounded geometry, FreeType2 glyph caching with automatic Fontconfig fallback faces, HiDPI scaling (`Xft.dpi` / `DK_DPI`), programmatic `_NET_WM_ICON` brand icon, focus-aware caret/border pausing, viewport culling, and 60 fps streaming paint pacing
- **Responsive layout**: Collapsible sidebar that automatically switches to an overlay drawer below `740px` DIP width, top-bar model selector (`gpt-oss-120b`, `gemma-4-31b`), API key modal with eye peek toggle, empty-state starter prompts, composer vertical scrolling beyond 5 lines, toast notifications, and full X11 `CLIPBOARD` copy/cut/paste
- **Rich native Markdown, GFM Tables & LaTeX**: Zero-dependency single-pass parser supporting headings 1–6, nested bold/italic/strikethrough, inline code pills, clickable links (`xdg-open`), coral-bordered blockquotes, ordered/unordered lists, horizontal rules, fenced code blocks with language headers, bordered auto-sized GFM tables with `<br>` support, balanced-brace LaTeX math normalization (`\frac`, `\underbrace`, Greek & math symbols), and keycap/emoji glyph normalization
- **Direct streaming HTTPS**: Non-blocking POSIX TCP + lazy `dlopen` OpenSSL with full `SSL_VERIFY_PEER` certificate and hostname verification, HTTP/1.1 chunked/SSE streaming, and instant pipe-signaled cancellation
- **Lazy local history**: 100% compatible with previous versions (`~/.local/share/dkchatebras/chats/index.json` + `<uuid>.json`), atomic `0600` writes on a background writer thread so disk I/O never stalls the UI
- **Credential storage**: Checks `CEREBRAS_API_KEY` env var → `secret-tool` (GNOME Keyring / KWallet Secret Service, compatible with existing `service=cerebras-api` entries) → `0600` fallback file at `$XDG_CONFIG_HOME/dkchatebras/api_key`

## Quick install (x86_64)

Install the prebuilt binary directly into `/usr/local/bin/dkchatebras` using `doas`:

```sh
curl -fsSL https://github.com/MANICX100/DKChatebras/releases/download/v10/DKChatebras-v10-linux-x86_64 -o /tmp/dkchatebras && doas install -Dm755 /tmp/dkchatebras /usr/local/bin/dkchatebras && rm -f /tmp/dkchatebras
```

Alternative using `sudo`:

```sh
curl -fsSL https://github.com/MANICX100/DKChatebras/releases/download/v10/DKChatebras-v10-linux-x86_64 -o /tmp/dkchatebras && sudo install -Dm755 /tmp/dkchatebras /usr/local/bin/dkchatebras && rm -f /tmp/dkchatebras
```

## Keyboard shortcuts

- `Enter` — Send message (`Shift+Enter` for newline)
- `Ctrl+N` — New chat
- `Ctrl+B` — Toggle sidebar
- `Ctrl+K` — Open API key modal
- `Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Ctrl+A` — Clipboard and selection in composer or message selection
- `PageUp` / `PageDown` — Scroll conversation
- `Escape` — Close modal/dropdown, clear selection, or stop active generation
- `Ctrl+Q` — Quit

## Benchmarks vs previous builds (`v3` GTK4 & `v4` C17)

Measured on Fedora 45 (`x86_64`, live X11 `:0`), same isolated `XDG_DATA_HOME` fixture:

| Metric | Old GTK4/libadwaita (`v3`) | Native C17/X11 (`v4`) | Native C17/X11 (`v6`, Windows UI parity) | Change vs `v4` |
| --- | ---: | ---: | ---: | ---: |
| Release artifact size | 32.19 MiB (AppImage) | 175.7 KiB binary | **187.7 KiB** binary | +12 KiB (HiDPI + icon + scroll) |
| Direct `NEEDED` shared libs | 9 (GTK4/Adwaita/Soup/JSON/Secret) | 6 (`X11`, `Xext`, `freetype`, `fontconfig`, `m`, `c`) | **6** | Zero new deps |
| Startup to mapped window (median, 7 runs) | 123.8 ms | 47.9 ms | **42.6 ms** | **11% faster** |
| Idle memory (PrivDirty) | 29.3 MiB | 3.26 MiB | **3.29 MiB** | Parity |
| Idle threads | 22–24 | 2 | **1** | **2× fewer (lazy writer)** |
| Markdown parse (2,000 iters, 873B rich doc) | 46.29 µs/iter (20.5 MB/s) | 4.52 µs/iter (184.3 MB/s) | **4.50 µs/iter (185.2 MB/s)** | Faster |
| Markdown parse + full wrap/table layout | — | 13.90 µs/iter (59.9 MB/s) | **8.54 µs/iter (97.5 MB/s)** | **1.63× faster (`O(log S)` spans)** |

## Build dependencies

Only a C17 compiler, `make`, `pkg-config`, and development headers for X11/Xext/FreeType2/Fontconfig are needed (plus system `libssl` at runtime for HTTPS; `secret-tool` is optional for keyring storage). Don't have `doas` yet? Follow the [ArchWiki `doas` guide](https://wiki.archlinux.org/title/Doas) or [OpenDoas setup instructions](https://github.com/Duncaen/OpenDoas), or use the `sudo` alternatives below.

**Fedora:**
```sh
doas dnf install gcc make pkgconf-pkg-config libX11-devel libXext-devel freetype-devel fontconfig-devel systemd-devel
# Alternative with sudo:
# sudo dnf install gcc make pkgconf-pkg-config libX11-devel libXext-devel freetype-devel fontconfig-devel systemd-devel
```

**Debian / Ubuntu:**
```sh
doas apt install gcc make pkg-config libx11-dev libxext-dev libfreetype-dev libfontconfig-dev libsystemd-dev
# Alternative with sudo:
# sudo apt install gcc make pkg-config libx11-dev libxext-dev libfreetype-dev libfontconfig-dev libsystemd-dev
```

**Arch Linux:**
```sh
doas pacman -S gcc make pkgconf libx11 libxext freetype2 fontconfig systemd-libs
# Alternative with sudo:
# sudo pacman -S gcc make pkgconf libx11 libxext freetype2 fontconfig systemd-libs
```

## Build, test, and install

From this `linux/` directory:

```sh
make release          # builds stripped build/dkchatebras (~188 KiB)
make test             # runs 71 Markdown, LaTeX, GFM table, JSON, and store assertions
make bench            # runs Markdown parse + full layout throughput benchmark
./build/dkchatebras
```

Debug build (add `SANITIZE=1` for ASan + UBSan):

```sh
make debug
make CC=clang test-asan
```

Install system-wide (using `doas`, or `sudo` as alternative) or per-user:

```sh
doas make install                      # installs under /usr/local (alternative: sudo make install)
make install PREFIX="$HOME/.local"     # installs under ~/.local (no root required)
```

Build release distribution artifacts (`build/dist/DKChatebras-<ver>-linux-<arch>` and `.tar.gz`):

```sh
./packaging/build-release.sh v10
```

## Validation

```sh
make test
desktop-file-validate data/io.github.dkchatebras.DKChatebras.desktop
appstreamcli validate --no-net data/io.github.dkchatebras.DKChatebras.metainfo.xml
```

## License

GPL-3.0-or-later. See `COPYING`.
