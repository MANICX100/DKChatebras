# DKChatebras for Android

DKChatebras for Android is a fast, minimal native Android client combining zero-dependency Android Views (`Java 17`) with a **native Zig JNI Markdown/LaTeX/GFM-Table engine** (`libdkmd.so`) — with **no WebView, Compose, AndroidX, Kotlin stdlib, or third-party runtime libraries**.

> **API key required:** You need your own Cerebras Cloud API key to use DKChatebras. See [Before You Start: Get a Cerebras API Key](../README.md#before-you-start-get-a-cerebras-api-key-required) for step-by-step account, billing, and key setup instructions.

## Appearance

Open the sidebar and tap **Light**, **Dark**, or **System** above the API key status. System is selected by default and follows Android's night mode while the app is open. The other options override the device setting. The app saves this choice locally.

Android's [uiMode notifications](https://developer.android.com/develop/ui/views/theming/darktheme) let the activity update colors in place. Views added later, including streamed messages and formatted Markdown, inherit the current palette. The system launch screen follows the device setting before the app reads its saved preference.

## Features

- **Shared desktop themes**: Original dark palette (`#080B0F` background, `#0C1015` sidebar, `#0A0E13` topbar, `#11161D` assistant cards, `#181418` user cards with `#3A2524` border, `#FF5B38` coral accent, `#64D795` ready indicator, `#E04F4F` stop/danger), 12 custom native Canvas vector icons, and matching launcher/splash brand icon
- **Responsive sidebar & navigation**: Automatically docks a collapsible `268dp` sidebar on tablets/landscape (`>= 740dp`) and switches to a smooth overlay drawer with dark scrim on phones (`< 740dp`), complete with `"New Chat"` button, active coral left accent bar, timestamps (`MMM d · HH:mm`), per-row delete, and status footer
- **Top bar & custom overlays**: `[Sidebar] [Title] [Model pill v] [● API Key] [Delete]` top bar, custom model dropdown with coral checkmark, custom API key modal with eye peek toggle and Remove/Cancel/Save Key buttons, and floating toast pills
- **Empty state & starter prompts**: Centered emblem + coral brand mark + 3 responsive starter prompt cards (3-column on wide screens, stacked on phones)
- **Native Zig Markdown, GFM Tables & LaTeX**: Single-pass native Zig parser (`libdkmd.so`, zero libc deps, 16 KB page-aligned across `arm64-v8a`, `armeabi-v7a`, `x86_64`, and `x86`) rendering headings H1–H6, nested bold/italic/strikethrough, rounded inline code pills, clickable coral links, fenced code containers with language headers, coral-bordered blockquotes, ordered/unordered lists, horizontal rules, LaTeX math symbols (`\frac`, `\underbrace`, Greek/operators), and horizontally scrollable bordered GFM tables with `<br>` support
- **Smooth streaming & copy UX**: 60 fps batched streaming updates with blinking coral cursor, native streaming glyph filtering, subtle 80 ms throttled `CLOCK_TICK` haptic ticks, smart auto-scroll, and per-message copy button (`COPY` → green `CHECK` confirmation)
- **Device-bound security & lazy history**: API key encrypted with non-exportable 256-bit `AndroidKeyStore` AES-GCM (`minSdk 23`, `targetSdk 37`); private atomic JSON conversation storage (`files/conversations/index.json` + `<uuid>.json`)

## Benchmarks vs previous Java/Light build (`v1`–`v5`)

| Metric | Previous Android build | New Native Zig JNI + Dark UI (`v6`) | Improvement |
| --- | ---: | ---: | ---: |
| Debug APK size | 901 KiB (922,317 B) | **298 KiB (305,136 B)** (incl. 4 Zig `.so` ABIs) | **3.0× smaller** |
| Release APK size (R8 shrunk) | — | **227 KiB** (incl. 4 Zig `.so` ABIs) | **4.0× smaller vs old debug** |
| Native `libdkmd.so` size (`arm64-v8a`) | — | **45 KiB** (0 `NEEDED` libs, 16 KB aligned) | Zero libc deps |
| Unused `kotlin-stdlib` DEX bloat | 2.42 MiB uncompressed | **0 B** | Eliminated |
| Native Zig JNI parse + wire decode (5,000 iters, 873B rich doc) | — (no GFM tables) | **7.19 µs/iter (115.8 MB/s)** | Native single-pass Zig |

## Requirements

- JDK 21 (or JDK 17+)
- Android SDK Platform 37 and Build Tools 37
- [Zig 0.16+](https://ziglang.org/download/) (only needed when rebuilding `native/src/*.zig`; prebuilt `libdkmd.so` binaries for all 4 ABIs are already included under `app/src/main/jniLibs/`)

## Build and install

[Download the debug-signed APK](https://github.com/MANICX100/DKChatebras/releases/download/v9/DKChatebras-v9-android-debug.apk) for direct installation. The [optimized APK](https://github.com/MANICX100/DKChatebras/releases/download/v9/DKChatebras-v9-android-release-unsigned.apk) requires signing. Use the [Android v9 source archive](https://github.com/MANICX100/DKChatebras/releases/download/v9/DKChatebras-v9-android-source.tar.gz) to build these APKs. The original v9 tag predates the Android update.

To rebuild the native Zig JNI libraries (runs host Zig leak-checked unit tests first):

```sh
./native/build-android.sh
```

Build the APK from `android/`:

```sh
./gradlew assembleDebug
./gradlew assembleRelease
```

On Windows Command Prompt or PowerShell:

```bat
gradlew.bat assembleDebug
gradlew.bat installDebug
```

The debug APK is written to `app/build/outputs/apk/debug/app-debug.apk`. To install directly with ADB:

```sh
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

## Theme regression check

1. Start in System mode and type a draft. Switch the device between light and dark with the app open. Check the draft, status bar, composer, and messages.
2. Select Light, switch the device to dark, and reopen the app. Check that Light remains selected and the sidebar is light.
3. Repeat with Dark and a light device setting. Switch back to System and confirm the palette changes immediately.
4. Restore the original device setting.

## Architecture

- `native/src/markdown.zig`, `str.zig`, `jni.zig`: Zero-dependency native Zig single-pass Markdown, GFM table, LaTeX math, and glyph-filter engine compiled to 16 KB-aligned `libdkmd.so` with a stack-backed arena (`64 KiB` stack buffer + `16 KiB` `mmap`/`munmap` spillover) and pre-mapped UTF-16 span/block/cell offsets.
- `NativeMarkdown.java`: Lightweight JNI bridge decoding the packed little-endian binary wire format directly into flat `int[]` arrays with zero per-span object allocation.
- `MarkdownRenderer.java`: Builds native Android Views from `NativeMarkdown.Doc` (headings, inline code pills, fenced code containers with language headers, coral-bordered blockquotes, bordered GFM `TableLayout` grids, lists, and horizontal rules).
- `IconView.java`: Lightweight native Canvas renderer for all 12 vector icons matching Windows/Linux.
- `MainActivity.java`: Owns the responsive themed UI, docked/overlay sidebar, topbar, custom model dropdown & API key modal, empty-state starter cards, message cards with copy feedback, 60 fps streaming updates, haptics, and toast pills.
- `CerebrasClient.java`, `SecureApiKey.java`, `ConversationStore.java`: Direct HTTPS SSE streaming (`HttpURLConnection`), `AndroidKeyStore` AES-GCM credential encryption, and lazy atomic per-chat JSON persistence.

The app requests only `INTERNET`, rejects cleartext network traffic, disables cloud backups, and sends the API key only as the Cerebras authorization header.
