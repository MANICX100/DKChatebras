const std = @import("std");
const win = @import("win32.zig");
const str = @import("str.zig");
const store = @import("store.zig");

const ENTROPY = "DKChatebras:CerebrasApiKey:v1";

const CryptProtectDataFn = *const fn (
    *const win.DATA_BLOB,
    ?win.LPCWSTR,
    ?*const win.DATA_BLOB,
    ?*anyopaque,
    ?*anyopaque,
    win.DWORD,
    *win.DATA_BLOB,
) callconv(.winapi) win.BOOL;

const CryptUnprotectDataFn = *const fn (
    *const win.DATA_BLOB,
    ?*win.LPWSTR,
    ?*const win.DATA_BLOB,
    ?*anyopaque,
    ?*anyopaque,
    win.DWORD,
    *win.DATA_BLOB,
) callconv(.winapi) win.BOOL;

const CryptApi = struct {
    protect: CryptProtectDataFn,
    unprotect: CryptUnprotectDataFn,
};

fn loadCryptApi() ?CryptApi {
    const mod = win.LoadLibraryW(std.unicode.utf8ToUtf16LeStringLiteral("crypt32.dll")) orelse return null;
    const p1 = win.GetProcAddress(mod, "CryptProtectData") orelse return null;
    const p2 = win.GetProcAddress(mod, "CryptUnprotectData") orelse return null;
    return .{
        .protect = @ptrCast(@alignCast(p1)),
        .unprotect = @ptrCast(@alignCast(p2)),
    };
}

fn getCredentialsPathUtf8(alloc: std.mem.Allocator) ![]u8 {
    const base = try store.getBaseDirUtf8(alloc);
    defer alloc.free(base);
    return try std.fmt.allocPrint(alloc, "{s}\\credentials.dat", .{base});
}

fn ensureBaseDir(alloc: std.mem.Allocator) bool {
    const base = store.getBaseDirUtf8(alloc) catch return false;
    defer alloc.free(base);
    const w = str.utf8ToUtf16AllocZ(alloc, base) catch return false;
    defer alloc.free(w);
    if (win.CreateDirectoryW(w.ptr, null) != 0) return true;
    return win.GetLastError() == win.ERROR_ALREADY_EXISTS;
}

pub fn hasEnvApiKey() bool {
    var buf: [8]u16 = undefined;
    const name = std.unicode.utf8ToUtf16LeStringLiteral("CEREBRAS_API_KEY");
    const n = win.GetEnvironmentVariableW(name, &buf, buf.len);
    return n > 0;
}

pub fn hasSavedCredentialsFile(alloc: std.mem.Allocator) bool {
    const path = getCredentialsPathUtf8(alloc) catch return false;
    defer alloc.free(path);
    return store.fileExistsUtf8(alloc, path);
}

/// Looks up API key: CEREBRAS_API_KEY env var first, then DPAPI-protected credentials.dat.
/// Caller must free returned slice with `freeKey`.
pub fn lookup(alloc: std.mem.Allocator) ?[]u8 {
    // 1. Environment variable override (parity with Linux)
    {
        var wbuf: [1024]u16 = undefined;
        const name = std.unicode.utf8ToUtf16LeStringLiteral("CEREBRAS_API_KEY");
        const n = win.GetEnvironmentVariableW(name, &wbuf, wbuf.len);
        if (n > 0 and n < wbuf.len) {
            const utf8 = str.utf16ToUtf8Alloc(alloc, wbuf[0..n]) catch null;
            std.crypto.secureZero(u16, wbuf[0..n]);
            if (utf8) |k| {
                const trimmed = std.mem.trim(u8, k, " \t\r\n");
                if (trimmed.len > 0) {
                    if (trimmed.len == k.len) return k;
                    const out = alloc.dupe(u8, trimmed) catch {
                        freeKey(alloc, k);
                        return null;
                    };
                    freeKey(alloc, k);
                    return out;
                }
                freeKey(alloc, k);
            }
        }
    }

    // 2. DPAPI-encrypted %LOCALAPPDATA%\DKChatebras\credentials.dat
    const path = getCredentialsPathUtf8(alloc) catch return null;
    defer alloc.free(path);
    const encrypted = (store.readFileAllUtf8(alloc, path) catch return null) orelse return null;
    defer alloc.free(encrypted);
    if (encrypted.len == 0) return null;

    const api = loadCryptApi() orelse return null;
    var entropy_bytes = ENTROPY.*;
    const input: win.DATA_BLOB = .{
        .cbData = @intCast(encrypted.len),
        .pbData = encrypted.ptr,
    };
    const entropy: win.DATA_BLOB = .{
        .cbData = entropy_bytes.len,
        .pbData = &entropy_bytes,
    };
    var output: win.DATA_BLOB = .{};
    if (api.unprotect(&input, null, &entropy, null, null, win.CRYPTPROTECT_UI_FORBIDDEN, &output) == 0) {
        return null;
    }
    defer {
        if (output.pbData) |ptr| {
            std.crypto.secureZero(u8, ptr[0..output.cbData]);
            _ = win.LocalFree(ptr);
        }
    }
    if (output.cbData == 0 or output.pbData == null) return null;
    const raw = output.pbData.?[0..output.cbData];
    const trimmed = std.mem.trim(u8, raw, " \t\r\n");
    if (trimmed.len == 0) return null;
    return alloc.dupe(u8, trimmed) catch null;
}

/// Encrypts API key with current-user Windows DPAPI and atomically writes credentials.dat.
pub fn save(alloc: std.mem.Allocator, api_key: []const u8) bool {
    if (!ensureBaseDir(alloc)) return false;
    const api = loadCryptApi() orelse return false;

    const kbuf = alloc.dupe(u8, api_key) catch return false;
    defer freeKey(alloc, kbuf);

    var entropy_bytes = ENTROPY.*;
    const input: win.DATA_BLOB = .{
        .cbData = @intCast(kbuf.len),
        .pbData = kbuf.ptr,
    };
    const entropy: win.DATA_BLOB = .{
        .cbData = entropy_bytes.len,
        .pbData = &entropy_bytes,
    };
    var output: win.DATA_BLOB = .{};
    const desc = std.unicode.utf8ToUtf16LeStringLiteral("DKChatebras API key");
    if (api.protect(&input, desc, &entropy, null, null, win.CRYPTPROTECT_UI_FORBIDDEN, &output) == 0) {
        return false;
    }
    defer if (output.pbData) |ptr| {
        _ = win.LocalFree(ptr);
    };

    const path = getCredentialsPathUtf8(alloc) catch return false;
    defer alloc.free(path);
    const enc_slice = if (output.pbData) |p| p[0..output.cbData] else return false;
    return store.writeFileAtomicUtf8(alloc, path, enc_slice);
}

pub fn clear(alloc: std.mem.Allocator) bool {
    const path = getCredentialsPathUtf8(alloc) catch return false;
    defer alloc.free(path);
    const wpath = str.utf8ToUtf16AllocZ(alloc, path) catch return false;
    defer alloc.free(wpath);
    if (win.DeleteFileW(wpath.ptr) != 0) return true;
    const e = win.GetLastError();
    return e == win.ERROR_FILE_NOT_FOUND or e == win.ERROR_PATH_NOT_FOUND;
}

pub fn freeKey(alloc: std.mem.Allocator, key: []u8) void {
    std.crypto.secureZero(u8, key);
    alloc.free(key);
}
