const std = @import("std");
const win = @import("win32.zig");
const str = @import("str.zig");
const json = @import("json.zig");

pub const ChatMeta = struct {
    id: []u8,
    title: []u8,
    model: []u8,
    updated_at: i64,

    pub fn deinit(self: *ChatMeta, alloc: std.mem.Allocator) void {
        alloc.free(self.id);
        alloc.free(self.title);
        alloc.free(self.model);
    }
};

pub const Message = struct {
    role: []u8,
    content: []u8,

    pub fn deinit(self: *Message, alloc: std.mem.Allocator) void {
        alloc.free(self.role);
        alloc.free(self.content);
    }
};

pub const Chat = struct {
    id: []u8,
    title: []u8,
    model: []u8,
    updated_at: i64,
    messages: std.ArrayListUnmanaged(Message) = .empty,

    pub fn createNew(alloc: std.mem.Allocator, model: []const u8) !*Chat {
        const c = try alloc.create(Chat);
        errdefer alloc.destroy(c);
        const id = try generateUuidV4(alloc);
        errdefer alloc.free(id);
        const title = try alloc.dupe(u8, "New Chat");
        errdefer alloc.free(title);
        const m = try alloc.dupe(u8, if (model.len > 0) model else "gpt-oss-120b");
        c.* = .{
            .id = id,
            .title = title,
            .model = m,
            .updated_at = win.unixTimeSec(),
        };
        return c;
    }

    pub fn clone(self: *const Chat, alloc: std.mem.Allocator) !*Chat {
        const c = try alloc.create(Chat);
        errdefer alloc.destroy(c);
        c.* = .{
            .id = try alloc.dupe(u8, self.id),
            .title = try alloc.dupe(u8, self.title),
            .model = try alloc.dupe(u8, self.model),
            .updated_at = self.updated_at,
        };
        errdefer c.deinit(alloc);
        try c.messages.ensureTotalCapacity(alloc, self.messages.items.len);
        for (self.messages.items) |msg| {
            const role = try alloc.dupe(u8, msg.role);
            errdefer alloc.free(role);
            const content = try alloc.dupe(u8, msg.content);
            c.messages.appendAssumeCapacity(.{ .role = role, .content = content });
        }
        return c;
    }

    pub fn deinit(self: *Chat, alloc: std.mem.Allocator) void {
        alloc.free(self.id);
        alloc.free(self.title);
        alloc.free(self.model);
        for (self.messages.items) |*m| m.deinit(alloc);
        self.messages.deinit(alloc);
        alloc.destroy(self);
    }

    pub fn appendMessage(self: *Chat, alloc: std.mem.Allocator, role: []const u8, content: []const u8) !void {
        const r = try alloc.dupe(u8, if (role.len > 0) role else "user");
        errdefer alloc.free(r);
        const c = try alloc.dupe(u8, content);
        errdefer alloc.free(c);
        try self.messages.append(alloc, .{ .role = r, .content = c });
        self.updated_at = win.unixTimeSec();
    }

    pub fn setTitle(self: *Chat, alloc: std.mem.Allocator, title: []const u8) !void {
        const copy = try alloc.dupe(u8, if (title.len > 0) title else "New Chat");
        alloc.free(self.title);
        self.title = copy;
    }

    pub fn setModel(self: *Chat, alloc: std.mem.Allocator, model: []const u8) !void {
        const copy = try alloc.dupe(u8, if (model.len > 0) model else "gpt-oss-120b");
        alloc.free(self.model);
        self.model = copy;
    }
};

pub const MetaList = struct {
    items: std.ArrayListUnmanaged(ChatMeta) = .empty,

    pub fn deinit(self: *MetaList, alloc: std.mem.Allocator) void {
        for (self.items.items) |*m| m.deinit(alloc);
        self.items.deinit(alloc);
    }
};

fn generateUuidV4(alloc: std.mem.Allocator) ![]u8 {
    var b: [16]u8 = undefined;
    if (!win.fillRandomBytes(&b)) {
        var t: u64 = @as(u64, @bitCast(win.unixTimeSec())) ^ (@as(u64, win.GetCurrentProcessId()) << 32) ^ win.nowMs();
        for (&b) |*byte| {
            t = t *% 6364136223846793005 +% 1442695040888963407;
            byte.* = @truncate(t >> 56);
        }
    }
    b[6] = (b[6] & 0x0F) | 0x40;
    b[8] = (b[8] & 0x3F) | 0x80;

    const out = try alloc.alloc(u8, 36);
    _ = std.fmt.bufPrint(
        out,
        "{x:0>2}{x:0>2}{x:0>2}{x:0>2}-{x:0>2}{x:0>2}-{x:0>2}{x:0>2}-{x:0>2}{x:0>2}-{x:0>2}{x:0>2}{x:0>2}{x:0>2}{x:0>2}{x:0>2}",
        .{ b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15] },
    ) catch unreachable;
    return out;
}

pub fn isSafeId(id: []const u8) bool {
    if (id.len == 0 or id.len > 128) return false;
    for (id, 0..) |c, i| {
        if (c == '/' or c == '\\' or c == ':' or c == '*' or c == '?' or c == '"' or c == '<' or c == '>' or c == '|')
            return false;
        if (c == '.' and i + 1 < id.len and id[i + 1] == '.') return false;
    }
    return true;
}

pub fn getBaseDirUtf8(alloc: std.mem.Allocator) ![]u8 {
    var wbuf: [1024]u16 = undefined;
    const override_name = std.unicode.utf8ToUtf16LeStringLiteral("DKCHATEBRAS_DATA_DIR");
    const ov_len = win.GetEnvironmentVariableW(override_name, &wbuf, wbuf.len);
    if (ov_len > 0 and ov_len < wbuf.len) {
        return try str.utf16ToUtf8Alloc(alloc, wbuf[0..ov_len]);
    }
    const local = win.getLocalAppDataW(&wbuf) orelse return try alloc.dupe(u8, ".\\DKChatebras");
    const base_utf8 = try str.utf16ToUtf8Alloc(alloc, local);
    defer alloc.free(base_utf8);
    return try std.fmt.allocPrint(alloc, "{s}\\DKChatebras", .{base_utf8});
}

fn getChatsDirUtf8(alloc: std.mem.Allocator) ![]u8 {
    const base = try getBaseDirUtf8(alloc);
    defer alloc.free(base);
    return try std.fmt.allocPrint(alloc, "{s}\\chats", .{base});
}

fn ensureDirRecursive(alloc: std.mem.Allocator, path_utf8: []const u8) bool {
    const copy = alloc.dupe(u8, path_utf8) catch return false;
    defer alloc.free(copy);

    var end = copy.len;
    while (end > 3 and (copy[end - 1] == '\\' or copy[end - 1] == '/')) : (end -= 1) {}

    var i: usize = 0;
    while (i < end) : (i += 1) {
        if (copy[i] == '\\' or copy[i] == '/') {
            if (i == 2 and copy[1] == ':') continue; // skip "C:\"
            if (i == 0) continue;
            const saved = copy[i];
            copy[i] = 0;
            const w = str.utf8ToUtf16AllocZ(alloc, copy[0..i]) catch return false;
            _ = win.CreateDirectoryW(w.ptr, null);
            alloc.free(w);
            copy[i] = saved;
        }
    }
    const w = str.utf8ToUtf16AllocZ(alloc, copy[0..end]) catch return false;
    defer alloc.free(w);
    if (win.CreateDirectoryW(w.ptr, null) != 0) return true;
    return win.GetLastError() == win.ERROR_ALREADY_EXISTS;
}

pub fn fileExistsUtf8(alloc: std.mem.Allocator, path_utf8: []const u8) bool {
    const w = str.utf8ToUtf16AllocZ(alloc, path_utf8) catch return false;
    defer alloc.free(w);
    return win.GetFileAttributesW(w.ptr) != 0xFFFFFFFF;
}

pub fn readFileAllUtf8(alloc: std.mem.Allocator, path_utf8: []const u8) !?[]u8 {
    const w = try str.utf8ToUtf16AllocZ(alloc, path_utf8);
    defer alloc.free(w);

    const h = win.CreateFileW(
        w.ptr,
        win.GENERIC_READ,
        win.FILE_SHARE_READ | win.FILE_SHARE_WRITE | win.FILE_SHARE_DELETE,
        null,
        win.OPEN_EXISTING,
        win.FILE_ATTRIBUTE_NORMAL,
        null,
    );
    if (h == win.INVALID_HANDLE_VALUE) {
        const e = win.GetLastError();
        if (e == win.ERROR_FILE_NOT_FOUND or e == win.ERROR_PATH_NOT_FOUND) return null;
        return error.FileOpenFailed;
    }
    defer _ = win.CloseHandle(h);

    var fsize: i64 = 0;
    var init_cap: usize = 4096;
    if (win.GetFileSizeEx(h, &fsize) != 0 and fsize >= 0 and fsize < 64 * 1024 * 1024) {
        init_cap = @intCast(fsize);
    }

    var buf = str.Str.initCap(alloc, init_cap);
    errdefer buf.deinit(alloc);

    var chunk: [8192]u8 = undefined;
    while (true) {
        var nread: win.DWORD = 0;
        if (win.ReadFile(h, &chunk, chunk.len, &nread, null) == 0) return error.FileReadFailed;
        if (nread == 0) break;
        try buf.append(alloc, chunk[0..nread]);
    }
    return try buf.toOwnedSlice(alloc);
}

pub fn writeFileAtomicUtf8(alloc: std.mem.Allocator, path_utf8: []const u8, data: []const u8) bool {
    const tmp_utf8 = std.fmt.allocPrint(alloc, "{s}.tmp.{d}.{d}", .{
        path_utf8,
        win.GetCurrentProcessId(),
        win.nowMs(),
    }) catch return false;
    defer alloc.free(tmp_utf8);

    const wtmp = str.utf8ToUtf16AllocZ(alloc, tmp_utf8) catch return false;
    defer alloc.free(wtmp);
    const wdst = str.utf8ToUtf16AllocZ(alloc, path_utf8) catch return false;
    defer alloc.free(wdst);

    const h = win.CreateFileW(
        wtmp.ptr,
        win.GENERIC_WRITE,
        0,
        null,
        win.CREATE_ALWAYS,
        win.FILE_ATTRIBUTE_NORMAL,
        null,
    );
    if (h == win.INVALID_HANDLE_VALUE) return false;

    var off: usize = 0;
    while (off < data.len) {
        const chunk_len: win.DWORD = @intCast(@min(data.len - off, 1024 * 1024));
        var written: win.DWORD = 0;
        if (win.WriteFile(h, data.ptr + off, chunk_len, &written, null) == 0 or written == 0) {
            _ = win.CloseHandle(h);
            _ = win.DeleteFileW(wtmp.ptr);
            return false;
        }
        off += written;
    }
    _ = win.FlushFileBuffers(h);
    _ = win.CloseHandle(h);

    if (win.MoveFileExW(wtmp.ptr, wdst.ptr, win.MOVEFILE_REPLACE_EXISTING | win.MOVEFILE_WRITE_THROUGH) == 0) {
        _ = win.DeleteFileW(wtmp.ptr);
        return false;
    }
    return true;
}

const SaveJob = struct {
    chat: *Chat,
    next: ?*SaveJob = null,
};

pub const Store = struct {
    alloc: std.mem.Allocator,
    io_mtx: win.Mutex = .{},
    q_mtx: win.Mutex = .{},
    q_cv: win.CondVar = .{},
    q_head: ?*SaveJob = null,
    q_tail: ?*SaveJob = null,
    writer_thread: ?win.HANDLE = null,
    writer_stop: bool = false,
    initialized: bool = false,

    pub fn init(self: *Store, alloc: std.mem.Allocator) void {
        if (self.initialized) return;
        self.alloc = alloc;
        self.io_mtx.init();
        self.q_mtx.init();
        self.q_cv.init();
        self.q_head = null;
        self.q_tail = null;
        self.writer_stop = false;
        self.initialized = true;
    }

    pub fn shutdown(self: *Store) void {
        if (!self.initialized) return;
        self.q_mtx.lock();
        self.writer_stop = true;
        self.q_cv.signal();
        self.q_mtx.unlock();

        if (self.writer_thread) |th| {
            _ = win.WaitForSingleObject(th, win.INFINITE);
            _ = win.CloseHandle(th);
            self.writer_thread = null;
        }
        self.q_mtx.deinit();
        self.io_mtx.deinit();
        self.initialized = false;
    }

    fn writerMain(arg: ?*anyopaque) callconv(.winapi) win.DWORD {
        const self: *Store = @ptrCast(@alignCast(arg.?));
        while (true) {
            self.q_mtx.lock();
            while (self.q_head == null and !self.writer_stop) {
                self.q_cv.wait(&self.q_mtx);
            }
            const job = self.q_head;
            if (job) |j| {
                self.q_head = j.next;
                if (self.q_head == null) self.q_tail = null;
            }
            const done = (job == null and self.writer_stop);
            self.q_mtx.unlock();

            if (done) break;
            if (job) |j| {
                _ = self.saveChatSync(j.chat);
                j.chat.deinit(self.alloc);
                self.alloc.destroy(j);
            }
        }
        return 0;
    }

    /// One-time migration from legacy Windows v3 binary `conversations\*.chat` files if `chats\index.json` does not exist.
    pub fn migrateLegacyIfNeeded(self: *Store) void {
        const chats_dir = getChatsDirUtf8(self.alloc) catch return;
        defer self.alloc.free(chats_dir);
        const index_path = std.fmt.allocPrint(self.alloc, "{s}\\index.json", .{chats_dir}) catch return;
        defer self.alloc.free(index_path);
        if (fileExistsUtf8(self.alloc, index_path)) return;

        const base_dir = getBaseDirUtf8(self.alloc) catch return;
        defer self.alloc.free(base_dir);
        const legacy_pattern = std.fmt.allocPrint(self.alloc, "{s}\\conversations\\*.chat", .{base_dir}) catch return;
        defer self.alloc.free(legacy_pattern);
        const wpat = str.utf8ToUtf16AllocZ(self.alloc, legacy_pattern) catch return;
        defer self.alloc.free(wpat);

        var fdata: win.WIN32_FIND_DATAW = .{};
        const hfind = win.FindFirstFileW(wpat.ptr, &fdata);
        if (hfind == win.INVALID_HANDLE_VALUE) return;
        defer _ = win.FindClose(hfind);

        while (true) {
            if ((fdata.dwFileAttributes & win.FILE_ATTRIBUTE_DIRECTORY) == 0) {
                var flen: usize = 0;
                while (flen < fdata.cFileName.len and fdata.cFileName[flen] != 0) : (flen += 1) {}
                if (str.utf16ToUtf8Alloc(self.alloc, fdata.cFileName[0..flen])) |fname| {
                    defer self.alloc.free(fname);
                    if (fname.len > 5 and std.mem.endsWith(u8, fname, ".chat")) {
                        const id = fname[0 .. fname.len - 5];
                        if (isSafeId(id)) {
                            const fpath = std.fmt.allocPrint(self.alloc, "{s}\\conversations\\{s}", .{ base_dir, fname }) catch null;
                            if (fpath) |fp| {
                                defer self.alloc.free(fp);
                                self.importLegacyChatFile(id, fp, fdata.ftLastWriteTime);
                            }
                        }
                    }
                } else |_| {}
            }
            if (win.FindNextFileW(hfind, &fdata) == 0) break;
        }
    }

    fn importLegacyChatFile(self: *Store, id: []const u8, fpath: []const u8, ft: win.FILETIME) void {
        const raw = (readFileAllUtf8(self.alloc, fpath) catch return) orelse return;
        defer self.alloc.free(raw);
        if (raw.len < 12) return;
        const magic = std.mem.readInt(u32, raw[0..4], .little);
        if (magic != 0x31434B44) return; // 'DKC1'
        const title_bytes = std.mem.readInt(u32, raw[4..8], .little);
        const msg_count = std.mem.readInt(u32, raw[8..12], .little);
        if (title_bytes > 4096 or msg_count > 10000 or 12 + title_bytes > raw.len) return;

        const title = raw[12 .. 12 + title_bytes];
        const chat = self.alloc.create(Chat) catch return;
        chat.* = .{
            .id = self.alloc.dupe(u8, id) catch {
                self.alloc.destroy(chat);
                return;
            },
            .title = self.alloc.dupe(u8, if (title.len > 0) title else "New Chat") catch {
                self.alloc.free(chat.id);
                self.alloc.destroy(chat);
                return;
            },
            .model = self.alloc.dupe(u8, "gpt-oss-120b") catch {
                self.alloc.free(chat.id);
                self.alloc.free(chat.title);
                self.alloc.destroy(chat);
                return;
            },
            .updated_at = blk: {
                const ticks = (@as(u64, ft.dwHighDateTime) << 32) | ft.dwLowDateTime;
                const diff: u64 = 116444736000000000;
                break :blk if (ticks > diff) @as(i64, @intCast((ticks - diff) / 10_000_000)) else win.unixTimeSec();
            },
        };
        defer chat.deinit(self.alloc);

        var pos: usize = 12 + title_bytes;
        const saved_ts = chat.updated_at;
        for (0..msg_count) |_| {
            if (pos + 8 > raw.len) return;
            const rlen = std.mem.readInt(u32, raw[pos..][0..4], .little);
            const clen = std.mem.readInt(u32, raw[pos + 4 ..][0..4], .little);
            pos += 8;
            if (rlen > 32 or pos + rlen + clen > raw.len) return;
            const role = raw[pos .. pos + rlen];
            pos += rlen;
            const content = raw[pos .. pos + clen];
            pos += clen;
            chat.appendMessage(self.alloc, role, content) catch return;
        }
        chat.updated_at = saved_ts;
        _ = self.saveChatSync(chat);
    }

    pub fn loadIndex(self: *Store, out_list: *MetaList) bool {
        out_list.deinit(self.alloc);
        out_list.* = .{};

        const dir = getChatsDirUtf8(self.alloc) catch return false;
        defer self.alloc.free(dir);
        const path = std.fmt.allocPrint(self.alloc, "{s}\\index.json", .{dir}) catch return false;
        defer self.alloc.free(path);

        const raw_opt = readFileAllUtf8(self.alloc, path) catch return false;
        const raw = raw_opt orelse return true; // empty index is fine
        defer self.alloc.free(raw);

        const root = (json.parse(self.alloc, raw) catch return false) orelse return false;
        defer root.deinit(self.alloc);

        switch (root.*) {
            .array => |arr| {
                for (arr.items) |obj| {
                    if (obj.* != .object) continue;
                    const id = obj.getStrOpt("id") orelse continue;
                    if (id.len == 0) continue;
                    const id_c = self.alloc.dupe(u8, id) catch continue;
                    const title_c = self.alloc.dupe(u8, obj.getStr("title", "New Chat")) catch {
                        self.alloc.free(id_c);
                        continue;
                    };
                    const model_c = self.alloc.dupe(u8, obj.getStr("model", "gpt-oss-120b")) catch {
                        self.alloc.free(id_c);
                        self.alloc.free(title_c);
                        continue;
                    };
                    out_list.items.append(self.alloc, .{
                        .id = id_c,
                        .title = title_c,
                        .model = model_c,
                        .updated_at = obj.getInt("updated_at", 0),
                    }) catch {
                        self.alloc.free(id_c);
                        self.alloc.free(title_c);
                        self.alloc.free(model_c);
                    };
                }
                return true;
            },
            else => return false,
        }
    }

    pub fn loadChat(self: *Store, id: []const u8) ?*Chat {
        if (!isSafeId(id)) return null;
        const dir = getChatsDirUtf8(self.alloc) catch return null;
        defer self.alloc.free(dir);
        const path = std.fmt.allocPrint(self.alloc, "{s}\\{s}.json", .{ dir, id }) catch return null;
        defer self.alloc.free(path);

        const raw = (readFileAllUtf8(self.alloc, path) catch return null) orelse return null;
        defer self.alloc.free(raw);

        const root = (json.parse(self.alloc, raw) catch return null) orelse return null;
        defer root.deinit(self.alloc);
        if (root.* != .object) return null;

        const chat = self.alloc.create(Chat) catch return null;
        chat.* = .{
            .id = self.alloc.dupe(u8, root.getStr("id", id)) catch {
                self.alloc.destroy(chat);
                return null;
            },
            .title = self.alloc.dupe(u8, root.getStr("title", "New Chat")) catch {
                self.alloc.free(chat.id);
                self.alloc.destroy(chat);
                return null;
            },
            .model = self.alloc.dupe(u8, root.getStr("model", "gpt-oss-120b")) catch {
                self.alloc.free(chat.id);
                self.alloc.free(chat.title);
                self.alloc.destroy(chat);
                return null;
            },
            .updated_at = root.getInt("updated_at", 0),
        };
        const orig_ts = chat.updated_at;
        if (root.objectGet("messages")) |msgs| {
            if (msgs.* == .array) {
                for (msgs.array.items) |m| {
                    if (m.* != .object) continue;
                    chat.appendMessage(self.alloc, m.getStr("role", "user"), m.getStr("content", "")) catch {};
                }
            }
        }
        chat.updated_at = orig_ts;
        return chat;
    }

    fn saveIndexLocked(self: *Store, chat: ?*const Chat, deleted_id: ?[]const u8) bool {
        var list: MetaList = .{};
        defer list.deinit(self.alloc);
        _ = self.loadIndex(&list);

        var next: std.ArrayListUnmanaged(ChatMeta) = .empty;
        defer {
            for (next.items) |*m| m.deinit(self.alloc);
            next.deinit(self.alloc);
        }

        var replaced = false;
        for (list.items.items) |m| {
            if (deleted_id) |del| {
                if (std.mem.eql(u8, m.id, del)) continue;
            }
            if (chat) |c| {
                if (std.mem.eql(u8, m.id, c.id)) {
                    next.append(self.alloc, .{
                        .id = self.alloc.dupe(u8, c.id) catch return false,
                        .title = self.alloc.dupe(u8, c.title) catch return false,
                        .model = self.alloc.dupe(u8, c.model) catch return false,
                        .updated_at = c.updated_at,
                    }) catch return false;
                    replaced = true;
                    continue;
                }
            }
            next.append(self.alloc, .{
                .id = self.alloc.dupe(u8, m.id) catch return false,
                .title = self.alloc.dupe(u8, m.title) catch return false,
                .model = self.alloc.dupe(u8, m.model) catch return false,
                .updated_at = m.updated_at,
            }) catch return false;
        }

        if (chat) |c| {
            if (!replaced) {
                next.append(self.alloc, .{
                    .id = self.alloc.dupe(u8, c.id) catch return false,
                    .title = self.alloc.dupe(u8, c.title) catch return false,
                    .model = self.alloc.dupe(u8, c.model) catch return false,
                    .updated_at = c.updated_at,
                }) catch return false;
            }
        }

        std.mem.sort(ChatMeta, next.items, {}, struct {
            fn lessThan(_: void, a: ChatMeta, b: ChatMeta) bool {
                return a.updated_at < b.updated_at;
            }
        }.lessThan);

        const arr = json.Value.newArray(self.alloc) catch return false;
        defer arr.deinit(self.alloc);
        for (next.items) |m| {
            const obj = json.Value.newObject(self.alloc) catch return false;
            obj.objectSet(self.alloc, "id", json.Value.newString(self.alloc, m.id) catch {
                obj.deinit(self.alloc);
                return false;
            }) catch {
                obj.deinit(self.alloc);
                return false;
            };
            obj.objectSet(self.alloc, "title", json.Value.newString(self.alloc, m.title) catch {
                obj.deinit(self.alloc);
                return false;
            }) catch {
                obj.deinit(self.alloc);
                return false;
            };
            obj.objectSet(self.alloc, "model", json.Value.newString(self.alloc, m.model) catch {
                obj.deinit(self.alloc);
                return false;
            }) catch {
                obj.deinit(self.alloc);
                return false;
            };
            obj.objectSet(self.alloc, "updated_at", json.Value.newInt(self.alloc, m.updated_at) catch {
                obj.deinit(self.alloc);
                return false;
            }) catch {
                obj.deinit(self.alloc);
                return false;
            };
            arr.arrayPush(self.alloc, obj) catch {
                obj.deinit(self.alloc);
                return false;
            };
        }

        var out = str.Str.initCap(self.alloc, 256);
        defer out.deinit(self.alloc);
        json.write(self.alloc, arr, &out, true) catch return false;
        out.push(self.alloc, '\n') catch return false;

        const dir = getChatsDirUtf8(self.alloc) catch return false;
        defer self.alloc.free(dir);
        if (!ensureDirRecursive(self.alloc, dir)) return false;

        const path = std.fmt.allocPrint(self.alloc, "{s}\\index.json", .{dir}) catch return false;
        defer self.alloc.free(path);
        return writeFileAtomicUtf8(self.alloc, path, out.slice());
    }

    pub fn saveChatSync(self: *Store, chat: *const Chat) bool {
        if (!isSafeId(chat.id)) return false;

        self.io_mtx.lock();
        defer self.io_mtx.unlock();

        const dir = getChatsDirUtf8(self.alloc) catch return false;
        defer self.alloc.free(dir);
        if (!ensureDirRecursive(self.alloc, dir)) return false;

        const root = json.Value.newObject(self.alloc) catch return false;
        defer root.deinit(self.alloc);

        root.objectSet(self.alloc, "id", json.Value.newString(self.alloc, chat.id) catch return false) catch return false;
        root.objectSet(self.alloc, "title", json.Value.newString(self.alloc, chat.title) catch return false) catch return false;
        root.objectSet(self.alloc, "model", json.Value.newString(self.alloc, chat.model) catch return false) catch return false;
        root.objectSet(self.alloc, "updated_at", json.Value.newInt(self.alloc, chat.updated_at) catch return false) catch return false;

        const msgs = json.Value.newArray(self.alloc) catch return false;
        for (chat.messages.items) |m| {
            const mo = json.Value.newObject(self.alloc) catch {
                msgs.deinit(self.alloc);
                return false;
            };
            mo.objectSet(self.alloc, "role", json.Value.newString(self.alloc, m.role) catch {
                mo.deinit(self.alloc);
                msgs.deinit(self.alloc);
                return false;
            }) catch {
                mo.deinit(self.alloc);
                msgs.deinit(self.alloc);
                return false;
            };
            mo.objectSet(self.alloc, "content", json.Value.newString(self.alloc, m.content) catch {
                mo.deinit(self.alloc);
                msgs.deinit(self.alloc);
                return false;
            }) catch {
                mo.deinit(self.alloc);
                msgs.deinit(self.alloc);
                return false;
            };
            msgs.arrayPush(self.alloc, mo) catch {
                mo.deinit(self.alloc);
                msgs.deinit(self.alloc);
                return false;
            };
        }
        root.objectSet(self.alloc, "messages", msgs) catch {
            msgs.deinit(self.alloc);
            return false;
        };

        var out = str.Str.initCap(self.alloc, 512);
        defer out.deinit(self.alloc);
        json.write(self.alloc, root, &out, true) catch return false;
        out.push(self.alloc, '\n') catch return false;

        const path = std.fmt.allocPrint(self.alloc, "{s}\\{s}.json", .{ dir, chat.id }) catch return false;
        defer self.alloc.free(path);

        if (!writeFileAtomicUtf8(self.alloc, path, out.slice())) return false;
        return self.saveIndexLocked(chat, null);
    }

    pub fn saveChatAsync(self: *Store, chat: *const Chat) void {
        const copy = chat.clone(self.alloc) catch return;
        self.q_mtx.lock();
        if (self.writer_stop) {
            self.q_mtx.unlock();
            _ = self.saveChatSync(copy);
            copy.deinit(self.alloc);
            return;
        }
        if (self.writer_thread == null) {
            self.writer_thread = win.CreateThread(null, 0, writerMain, self, 0, null);
            if (self.writer_thread == null) {
                self.q_mtx.unlock();
                _ = self.saveChatSync(copy);
                copy.deinit(self.alloc);
                return;
            }
        }
        const job = self.alloc.create(SaveJob) catch {
            self.q_mtx.unlock();
            copy.deinit(self.alloc);
            return;
        };
        job.* = .{ .chat = copy, .next = null };
        if (self.q_tail) |tail| {
            tail.next = job;
        } else {
            self.q_head = job;
        }
        self.q_tail = job;
        self.q_cv.signal();
        self.q_mtx.unlock();
    }

    pub fn deleteChat(self: *Store, id: []const u8) bool {
        if (!isSafeId(id)) return false;

        self.io_mtx.lock();
        defer self.io_mtx.unlock();

        const dir = getChatsDirUtf8(self.alloc) catch return false;
        defer self.alloc.free(dir);
        const path = std.fmt.allocPrint(self.alloc, "{s}\\{s}.json", .{ dir, id }) catch return false;
        defer self.alloc.free(path);
        const wpath = str.utf8ToUtf16AllocZ(self.alloc, path) catch return false;
        defer self.alloc.free(wpath);

        if (win.DeleteFileW(wpath.ptr) == 0) {
            const e = win.GetLastError();
            if (e != win.ERROR_FILE_NOT_FOUND and e != win.ERROR_PATH_NOT_FOUND) return false;
        }
        return self.saveIndexLocked(null, id);
    }
};
