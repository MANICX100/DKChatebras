const std = @import("std");
const win = @import("win32.zig");
const str = @import("str.zig");
const json = @import("json.zig");
const store = @import("store.zig");

const WinHttpOpenFn = *const fn (?win.LPCWSTR, win.DWORD, ?win.LPCWSTR, ?win.LPCWSTR, win.DWORD) callconv(.winapi) ?win.HINTERNET;
const WinHttpSetTimeoutsFn = *const fn (win.HINTERNET, win.INT, win.INT, win.INT, win.INT) callconv(.winapi) win.BOOL;
const WinHttpSetOptionFn = *const fn (?win.HINTERNET, win.DWORD, *const anyopaque, win.DWORD) callconv(.winapi) win.BOOL;
const WinHttpConnectFn = *const fn (win.HINTERNET, win.LPCWSTR, u16, win.DWORD) callconv(.winapi) ?win.HINTERNET;
const WinHttpOpenRequestFn = *const fn (win.HINTERNET, ?win.LPCWSTR, ?win.LPCWSTR, ?win.LPCWSTR, ?win.LPCWSTR, ?*const ?win.LPCWSTR, win.DWORD) callconv(.winapi) ?win.HINTERNET;
const WinHttpSendRequestFn = *const fn (win.HINTERNET, ?win.LPCWSTR, win.DWORD, ?*anyopaque, win.DWORD, win.DWORD, usize) callconv(.winapi) win.BOOL;
const WinHttpReceiveResponseFn = *const fn (win.HINTERNET, ?*anyopaque) callconv(.winapi) win.BOOL;
const WinHttpQueryHeadersFn = *const fn (win.HINTERNET, win.DWORD, ?win.LPCWSTR, ?*anyopaque, *win.DWORD, ?*win.DWORD) callconv(.winapi) win.BOOL;
const WinHttpQueryDataAvailableFn = *const fn (win.HINTERNET, *win.DWORD) callconv(.winapi) win.BOOL;
const WinHttpReadDataFn = *const fn (win.HINTERNET, [*]u8, win.DWORD, *win.DWORD) callconv(.winapi) win.BOOL;
const WinHttpCloseHandleFn = *const fn (win.HINTERNET) callconv(.winapi) win.BOOL;

const WinHttpApi = struct {
    open: WinHttpOpenFn,
    setTimeouts: WinHttpSetTimeoutsFn,
    setOption: WinHttpSetOptionFn,
    connect: WinHttpConnectFn,
    openRequest: WinHttpOpenRequestFn,
    sendRequest: WinHttpSendRequestFn,
    receiveResponse: WinHttpReceiveResponseFn,
    queryHeaders: WinHttpQueryHeadersFn,
    queryDataAvailable: WinHttpQueryDataAvailableFn,
    readData: WinHttpReadDataFn,
    closeHandle: WinHttpCloseHandleFn,
};

fn loadWinHttp() ?WinHttpApi {
    const mod = win.LoadLibraryW(std.unicode.utf8ToUtf16LeStringLiteral("winhttp.dll")) orelse return null;
    return .{
        .open = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpOpen") orelse return null)),
        .setTimeouts = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpSetTimeouts") orelse return null)),
        .setOption = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpSetOption") orelse return null)),
        .connect = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpConnect") orelse return null)),
        .openRequest = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpOpenRequest") orelse return null)),
        .sendRequest = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpSendRequest") orelse return null)),
        .receiveResponse = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpReceiveResponse") orelse return null)),
        .queryHeaders = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpQueryHeaders") orelse return null)),
        .queryDataAvailable = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpQueryDataAvailable") orelse return null)),
        .readData = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpReadData") orelse return null)),
        .closeHandle = @ptrCast(@alignCast(win.GetProcAddress(mod, "WinHttpCloseHandle") orelse return null)),
    };
}

pub const NetClient = struct {
    alloc: std.mem.Allocator,
    wake_hwnd: ?win.HWND = null,
    wake_msg: win.UINT = 0,
    mtx: win.Mutex = .{},
    thread: ?win.HANDLE = null,
    running: bool = false,
    finished: bool = false,
    cancelled: bool = false,
    stop_flag: std.atomic.Value(bool) = std.atomic.Value(bool).init(false),
    active_req: std.atomic.Value(usize) = std.atomic.Value(usize).init(0),
    pending_chunks: str.Str = .{},
    error_buf: [512]u8 = .{0} ** 512,
    error_len: usize = 0,

    // Worker-owned request data
    req_headers_w: ?[:0]u16 = null,
    req_body: ?[]u8 = null,

    pub fn create(alloc: std.mem.Allocator, wake_hwnd: win.HWND, wake_msg: win.UINT) !*NetClient {
        const c = try alloc.create(NetClient);
        c.* = .{
            .alloc = alloc,
            .wake_hwnd = wake_hwnd,
            .wake_msg = wake_msg,
        };
        c.mtx.init();
        return c;
    }

    pub fn destroy(self: *NetClient) void {
        self.stop();
        if (self.thread) |th| {
            _ = win.WaitForSingleObject(th, win.INFINITE);
            _ = win.CloseHandle(th);
            self.thread = null;
        }
        self.freeRequestPayload();
        self.pending_chunks.deinit(self.alloc);
        self.mtx.deinit();
        self.alloc.destroy(self);
    }

    fn freeRequestPayload(self: *NetClient) void {
        if (self.req_headers_w) |h| {
            std.crypto.secureZero(u16, h);
            self.alloc.free(h);
            self.req_headers_w = null;
        }
        if (self.req_body) |b| {
            self.alloc.free(b);
            self.req_body = null;
        }
    }

    fn wakeUi(self: *NetClient) void {
        if (self.wake_hwnd) |hwnd| {
            _ = win.PostMessageW(hwnd, self.wake_msg, 0, 0);
        }
    }

    fn pushChunk(self: *NetClient, data: []const u8) void {
        if (data.len == 0) return;
        self.mtx.lock();
        self.pending_chunks.append(self.alloc, data) catch {};
        self.mtx.unlock();
        self.wakeUi();
    }

    pub fn stop(self: *NetClient) void {
        self.stop_flag.store(true, .release);
        const raw = self.active_req.swap(0, .acq_rel);
        if (raw != 0) {
            if (loadWinHttp()) |api| {
                const h: win.HINTERNET = @ptrFromInt(raw);
                _ = api.closeHandle(h);
            }
        }
    }

    pub fn startStream(
        self: *NetClient,
        api_key: []const u8,
        model: []const u8,
        messages: []const store.Message,
    ) bool {
        if (self.thread) |th| {
            _ = win.WaitForSingleObject(th, win.INFINITE);
            _ = win.CloseHandle(th);
            self.thread = null;
        }
        self.freeRequestPayload();

        // Build JSON body
        const root = json.Value.newObject(self.alloc) catch return false;
        defer root.deinit(self.alloc);

        root.objectSet(self.alloc, "model", json.Value.newString(self.alloc, model) catch return false) catch return false;
        root.objectSet(self.alloc, "stream", json.Value.newBool(self.alloc, true) catch return false) catch return false;

        const arr = json.Value.newArray(self.alloc) catch return false;
        for (messages) |m| {
            const mo = json.Value.newObject(self.alloc) catch {
                arr.deinit(self.alloc);
                return false;
            };
            mo.objectSet(self.alloc, "role", json.Value.newString(self.alloc, m.role) catch {
                mo.deinit(self.alloc);
                arr.deinit(self.alloc);
                return false;
            }) catch {
                mo.deinit(self.alloc);
                arr.deinit(self.alloc);
                return false;
            };
            mo.objectSet(self.alloc, "content", json.Value.newString(self.alloc, m.content) catch {
                mo.deinit(self.alloc);
                arr.deinit(self.alloc);
                return false;
            }) catch {
                mo.deinit(self.alloc);
                arr.deinit(self.alloc);
                return false;
            };
            arr.arrayPush(self.alloc, mo) catch {
                mo.deinit(self.alloc);
                arr.deinit(self.alloc);
                return false;
            };
        }
        root.objectSet(self.alloc, "messages", arr) catch {
            arr.deinit(self.alloc);
            return false;
        };

        var body_str = str.Str.initCap(self.alloc, 512);
        json.write(self.alloc, root, &body_str, false) catch {
            body_str.deinit(self.alloc);
            return false;
        };
        const body_owned = body_str.toOwnedSlice(self.alloc) catch {
            body_str.deinit(self.alloc);
            return false;
        };

        const hdr_utf8 = std.fmt.allocPrint(
            self.alloc,
            "Content-Type: application/json\r\nAccept: text/event-stream\r\nAuthorization: Bearer {s}\r\n",
            .{api_key},
        ) catch {
            self.alloc.free(body_owned);
            return false;
        };
        defer {
            std.crypto.secureZero(u8, hdr_utf8);
            self.alloc.free(hdr_utf8);
        }

        const hdr_w = str.utf8ToUtf16AllocZ(self.alloc, hdr_utf8) catch {
            self.alloc.free(body_owned);
            return false;
        };

        self.mtx.lock();
        self.pending_chunks.clear();
        self.error_len = 0;
        self.running = true;
        self.finished = false;
        self.cancelled = false;
        self.stop_flag.store(false, .release);
        self.active_req.store(0, .release);
        self.req_headers_w = hdr_w;
        self.req_body = body_owned;
        self.mtx.unlock();

        const th = win.CreateThread(null, 0, workerMain, self, 0, null);
        if (th == null) {
            self.mtx.lock();
            self.running = false;
            self.freeRequestPayload();
            self.mtx.unlock();
            return false;
        }
        self.thread = th;
        return true;
    }

    pub const PollResult = struct {
        done: bool = false,
        cancelled: bool = false,
        error_msg: []const u8 = "",
    };

    pub fn poll(self: *NetClient, out_chunk: *str.Str, err_storage: *[512]u8) PollResult {
        var res: PollResult = .{};
        self.mtx.lock();
        if (self.pending_chunks.len() > 0) {
            out_chunk.append(self.alloc, self.pending_chunks.slice()) catch {};
            self.pending_chunks.clear();
        }
        if (self.finished) {
            self.finished = false;
            res.done = true;
            res.cancelled = self.cancelled;
            if (self.error_len > 0) {
                @memcpy(err_storage[0..self.error_len], self.error_buf[0..self.error_len]);
                res.error_msg = err_storage[0..self.error_len];
            }
        }
        self.mtx.unlock();

        if (res.done) {
            if (self.thread) |th| {
                _ = win.WaitForSingleObject(th, win.INFINITE);
                _ = win.CloseHandle(th);
                self.thread = null;
            }
        }
        return res;
    }

    const SseParser = struct {
        line_buf: str.Str = .{},
        event_data: str.Str = .{},
        done: bool = false,
        has_error: bool = false,
        err_buf: [512]u8 = .{0} ** 512,
        err_len: usize = 0,

        fn deinit(self: *SseParser, alloc: std.mem.Allocator) void {
            self.line_buf.deinit(alloc);
            self.event_data.deinit(alloc);
        }

        fn setErr(self: *SseParser, msg: []const u8) void {
            const n = @min(msg.len, self.err_buf.len);
            @memcpy(self.err_buf[0..n], msg[0..n]);
            self.err_len = n;
            self.has_error = true;
        }

        fn handleData(self: *SseParser, c: *NetClient, data: []const u8) bool {
            if (std.mem.eql(u8, data, "[DONE]")) {
                self.done = true;
                return false;
            }
            const root = (json.parse(c.alloc, data) catch return true) orelse return true;
            defer root.deinit(c.alloc);
            if (root.* != .object) return true;

            if (root.objectGet("error")) |eo| {
                if (eo.* == .object) {
                    self.setErr(eo.getStr("message", "Cerebras API error"));
                    return false;
                }
            }
            if (root.objectGet("choices")) |choices| {
                if (choices.* == .array and choices.array.items.len > 0) {
                    const ch = choices.array.items[0];
                    if (ch.objectGet("delta")) |delta| {
                        if (delta.getStrOpt("content")) |content| {
                            if (content.len > 0) c.pushChunk(content);
                        }
                    }
                }
            }
            return true;
        }

        fn dispatch(self: *SseParser, c: *NetClient) bool {
            if (self.event_data.len() == 0) return true;
            var slice = self.event_data.slice();
            if (slice[slice.len - 1] == '\n') slice = slice[0 .. slice.len - 1];
            const ok = self.handleData(c, slice);
            self.event_data.clear();
            return ok;
        }

        fn feed(self: *SseParser, c: *NetClient, bytes: []const u8, flush: bool) bool {
            if (bytes.len > 0) {
                self.line_buf.append(c.alloc, bytes) catch {};
            }
            while (!self.done and !self.has_error) {
                const buf = self.line_buf.slice();
                if (buf.len == 0) break;
                const nl = std.mem.indexOfScalar(u8, buf, '\n') orelse break;
                const consumed = nl + 1;
                var llen = nl;
                if (llen > 0 and buf[llen - 1] == '\r') llen -= 1;

                if (llen == 0) {
                    self.line_buf.erase(0, consumed);
                    if (!self.dispatch(c)) return false;
                    continue;
                }
                if (llen >= 5 and std.mem.startsWith(u8, buf[0..llen], "data:")) {
                    var d = buf[5..llen];
                    if (d.len > 0 and d[0] == ' ') d = d[1..];
                    self.event_data.append(c.alloc, d) catch {};
                    self.event_data.push(c.alloc, '\n') catch {};
                }
                self.line_buf.erase(0, consumed);
            }

            if (flush and !self.done and !self.has_error) {
                const buf = self.line_buf.slice();
                if (buf.len > 0) {
                    var llen = buf.len;
                    if (buf[llen - 1] == '\r') llen -= 1;
                    if (llen >= 5 and std.mem.startsWith(u8, buf[0..llen], "data:")) {
                        var d = buf[5..llen];
                        if (d.len > 0 and d[0] == ' ') d = d[1..];
                        self.event_data.append(c.alloc, d) catch {};
                        self.event_data.push(c.alloc, '\n') catch {};
                    }
                    self.line_buf.clear();
                }
                _ = self.dispatch(c);
            }
            return !self.done and !self.has_error;
        }
    };

    fn workerMain(arg: ?*anyopaque) callconv(.winapi) win.DWORD {
        const c: *NetClient = @ptrCast(@alignCast(arg.?));
        var err_buf: [512]u8 = .{0} ** 512;
        var err_len: usize = 0;
        var cancelled = false;

        const setErr = struct {
            fn f(buf: *[512]u8, out_len: *usize, msg: []const u8) void {
                const n = @min(msg.len, buf.len);
                @memcpy(buf[0..n], msg[0..n]);
                out_len.* = n;
            }
        }.f;

        blk: {
            if (c.stop_flag.load(.acquire)) {
                cancelled = true;
                break :blk;
            }
            const api = loadWinHttp() orelse {
                setErr(&err_buf, &err_len, "Could not load winhttp.dll");
                break :blk;
            };

            const session = api.open(
                std.unicode.utf8ToUtf16LeStringLiteral("DKChatebras/5.0"),
                win.WINHTTP_ACCESS_TYPE_DEFAULT_PROXY,
                null,
                null,
                0,
            ) orelse {
                setErr(&err_buf, &err_len, "WinHTTP initialization failed");
                break :blk;
            };
            defer _ = api.closeHandle(session);

            _ = api.setTimeouts(session, 15000, 15000, 30000, 60000);
            var protocols: win.DWORD = win.WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2 | win.WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3;
            if (api.setOption(session, win.WINHTTP_OPTION_SECURE_PROTOCOLS, &protocols, @sizeOf(win.DWORD)) == 0) {
                // Fallback for Windows 7 / older builds that reject TLS 1.3 flag
                protocols = win.WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2;
                _ = api.setOption(session, win.WINHTTP_OPTION_SECURE_PROTOCOLS, &protocols, @sizeOf(win.DWORD));
            }

            const conn = api.connect(
                session,
                std.unicode.utf8ToUtf16LeStringLiteral("api.cerebras.ai"),
                win.INTERNET_DEFAULT_HTTPS_PORT,
                0,
            ) orelse {
                setErr(&err_buf, &err_len, "Could not connect to api.cerebras.ai");
                break :blk;
            };
            defer _ = api.closeHandle(conn);

            const req = api.openRequest(
                conn,
                std.unicode.utf8ToUtf16LeStringLiteral("POST"),
                std.unicode.utf8ToUtf16LeStringLiteral("/v1/chat/completions"),
                null,
                null,
                null,
                win.WINHTTP_FLAG_SECURE,
            ) orelse {
                setErr(&err_buf, &err_len, "Could not create HTTPS request");
                break :blk;
            };

            // Publish request handle for instant cancellation
            c.active_req.store(@intFromPtr(req), .release);
            defer {
                const prev = c.active_req.cmpxchgStrong(@intFromPtr(req), 0, .acq_rel, .acquire);
                if (prev == null) {
                    _ = api.closeHandle(req);
                }
            }

            if (c.stop_flag.load(.acquire)) {
                cancelled = true;
                break :blk;
            }

            const hdr_w = c.req_headers_w orelse break :blk;
            const body = c.req_body orelse break :blk;

            const sent = api.sendRequest(
                req,
                hdr_w.ptr,
                @intCast(hdr_w.len),
                @ptrCast(body.ptr),
                @intCast(body.len),
                @intCast(body.len),
                0,
            );
            if (sent == 0 or api.receiveResponse(req, null) == 0) {
                if (c.stop_flag.load(.acquire)) {
                    cancelled = true;
                } else {
                    var msg_buf: [160]u8 = undefined;
                    const msg = std.fmt.bufPrint(&msg_buf, "Cerebras request failed (WinHTTP error {d})", .{win.GetLastError()}) catch "Cerebras request failed";
                    setErr(&err_buf, &err_len, msg);
                }
                break :blk;
            }

            var status_code: win.DWORD = 0;
            var status_size: win.DWORD = @sizeOf(win.DWORD);
            if (api.queryHeaders(
                req,
                win.WINHTTP_QUERY_STATUS_CODE | win.WINHTTP_QUERY_FLAG_NUMBER,
                null,
                &status_code,
                &status_size,
                win.WINHTTP_NO_HEADER_INDEX,
            ) == 0) {
                if (c.stop_flag.load(.acquire)) {
                    cancelled = true;
                } else {
                    setErr(&err_buf, &err_len, "Could not read HTTP response status");
                }
                break :blk;
            }

            var tmp: [8192]u8 = undefined;

            if (status_code < 200 or status_code >= 300) {
                var err_body = str.Str.initCap(c.alloc, 512);
                defer err_body.deinit(c.alloc);
                while (!c.stop_flag.load(.acquire) and err_body.len() < 8192) {
                    var avail: win.DWORD = 0;
                    if (api.queryDataAvailable(req, &avail) == 0 or avail == 0) break;
                    const to_read: win.DWORD = @min(avail, tmp.len);
                    var nread: win.DWORD = 0;
                    if (api.readData(req, &tmp, to_read, &nread) == 0 or nread == 0) break;
                    err_body.append(c.alloc, tmp[0..nread]) catch break;
                }
                if (c.stop_flag.load(.acquire)) {
                    cancelled = true;
                    break :blk;
                }

                var parsed_msg = false;
                if (err_body.len() > 0) {
                    if ((json.parse(c.alloc, err_body.slice()) catch null)) |j| {
                        defer j.deinit(c.alloc);
                        if (j.* == .object) {
                            const m_opt = if (j.objectGet("error")) |eo| eo.getStrOpt("message") else j.getStrOpt("message");
                            if (m_opt) |m| {
                                if (m.len > 0) {
                                    const formatted = std.fmt.bufPrint(&err_buf, "HTTP {d}: {s}", .{ status_code, m }) catch m;
                                    err_len = formatted.len;
                                    parsed_msg = true;
                                }
                            }
                        }
                    }
                }
                if (!parsed_msg) {
                    const formatted = std.fmt.bufPrint(&err_buf, "Cerebras returned HTTP {d}", .{status_code}) catch "Cerebras HTTP error";
                    err_len = formatted.len;
                }
                break :blk;
            }

            var sp: SseParser = .{};
            defer sp.deinit(c.alloc);

            var keep_going = true;
            while (keep_going and !c.stop_flag.load(.acquire)) {
                var avail: win.DWORD = 0;
                if (api.queryDataAvailable(req, &avail) == 0) {
                    if (c.stop_flag.load(.acquire)) {
                        cancelled = true;
                    } else {
                        setErr(&err_buf, &err_len, "Network error while streaming response");
                    }
                    break;
                }
                if (avail == 0) break;
                const to_read: win.DWORD = @min(avail, tmp.len);
                var nread: win.DWORD = 0;
                if (api.readData(req, &tmp, to_read, &nread) == 0) {
                    if (c.stop_flag.load(.acquire)) {
                        cancelled = true;
                    } else {
                        setErr(&err_buf, &err_len, "Network error while streaming response");
                    }
                    break;
                }
                if (nread == 0) break;
                keep_going = sp.feed(c, tmp[0..nread], false);
            }

            if (!cancelled and err_len == 0 and !sp.done and !sp.has_error) {
                _ = sp.feed(c, "", true);
            }
            if (sp.has_error and err_len == 0) {
                setErr(&err_buf, &err_len, sp.err_buf[0..sp.err_len]);
            }
        }

        c.freeRequestPayload();

        c.mtx.lock();
        c.running = false;
        c.finished = true;
        c.cancelled = cancelled;
        @memcpy(c.error_buf[0..err_len], err_buf[0..err_len]);
        c.error_len = err_len;
        c.mtx.unlock();
        c.wakeUi();
        return 0;
    }
};
