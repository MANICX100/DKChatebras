const theme = @import("theme.zig");
const std = @import("std");
const win = @import("win32.zig");
const str = @import("str.zig");
const md = @import("markdown.zig");
const store = @import("store.zig");
const secret = @import("secret.zig");
const net = @import("net.zig");
const gfx = @import("gfx.zig");
const layout = @import("layout.zig");

const COL_DANGER_SOFT = gfx.rgba(224, 79, 79, 42);
const COL_SEL_BG = gfx.rgba(255, 91, 56, 82);
const COL_SCRIM = gfx.rgba(0, 0, 0, 150);

const SIDEBAR_WIDTH_DIP: i32 = 268;
const TOPBAR_HEIGHT_DIP: i32 = 54;
const COLLAPSE_BREAKPT_DIP: i32 = 740;
const MAX_CHAT_COL_W_DIP: i32 = 820;

const WM_APP_NET_WAKE: win.UINT = win.WM_APP + 1;
const WM_APP_KEY_DONE: win.UINT = win.WM_APP + 2;

const TIMER_BLINK: usize = 1;
const TIMER_FRAME: usize = 2;
const TIMER_TOAST: usize = 3;

const MODELS = [_][]const u8{
    "gpt-oss-120b",
    "gemma-4-31b",
};

const STARTER_PROMPTS = [3][]const u8{
    "Compare quicksort vs mergesort in a concise Markdown table",
    "Explain how C LTO and inlining speed up native binaries",
    "Derive the monthly break-even formula cleanly with math",
};

const MONTHS = [12][]const u8{
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
};

const WND_CLASS_NAME = std.unicode.utf8ToUtf16LeStringLiteral("DKChatebras.NativeWindow");
const WND_TITLE = std.unicode.utf8ToUtf16LeStringLiteral("DKChatebras");

// ---- Reusable UTF-8 Text Input ----
const TextInput = struct {
    text: str.Str = .{},
    caret: usize = 0,
    sel_anchor: usize = 0,
    multiline: bool = false,
    masked: bool = false,

    fn deinit(self: *TextInput, alloc: std.mem.Allocator) void {
        if (self.masked and self.text.list.items.len > 0) {
            std.crypto.secureZero(u8, self.text.list.items);
        }
        self.text.deinit(alloc);
    }

    fn clear(self: *TextInput) void {
        if (self.masked and self.text.list.items.len > 0) {
            std.crypto.secureZero(u8, self.text.list.items);
        }
        self.text.clear();
        self.caret = 0;
        self.sel_anchor = 0;
    }

    fn set(self: *TextInput, alloc: std.mem.Allocator, s: []const u8) void {
        self.clear();
        if (s.len > 0) {
            self.text.append(alloc, s) catch {};
            self.caret = self.text.len();
            self.sel_anchor = self.caret;
        }
    }

    fn hasSel(self: *const TextInput) bool {
        return self.caret != self.sel_anchor;
    }

    fn selBounds(self: *const TextInput) struct { a: usize, b: usize } {
        return if (self.caret <= self.sel_anchor)
            .{ .a = self.caret, .b = self.sel_anchor }
        else
            .{ .a = self.sel_anchor, .b = self.caret };
    }

    fn deleteSel(self: *TextInput) void {
        if (!self.hasSel()) return;
        const b = self.selBounds();
        self.text.erase(b.a, b.b - b.a);
        self.caret = b.a;
        self.sel_anchor = b.a;
    }

    fn insert(self: *TextInput, alloc: std.mem.Allocator, s: []const u8) void {
        if (s.len == 0) return;
        self.deleteSel();
        var clean = str.Str.initCap(alloc, s.len);
        defer clean.deinit(alloc);
        var i: usize = 0;
        while (i < s.len) : (i += 1) {
            const c = s[i];
            if (c == '\r') {
                if (self.multiline) {
                    clean.push(alloc, '\n') catch {};
                    if (i + 1 < s.len and s[i + 1] == '\n') i += 1;
                }
                continue;
            }
            if (c == '\n' and !self.multiline) continue;
            if (c < 0x20 and c != '\n' and c != '\t') continue;
            clean.push(alloc, c) catch {};
        }
        if (clean.len() > 0) {
            self.text.insertAt(alloc, self.caret, clean.slice()) catch return;
            self.caret += clean.len();
            self.sel_anchor = self.caret;
        }
    }

    fn backspace(self: *TextInput, whole_word: bool) void {
        if (self.hasSel()) {
            self.deleteSel();
            return;
        }
        if (self.caret == 0) return;
        const s = self.text.slice();
        var p = self.caret;
        if (whole_word) {
            while (p > 0 and (s[p - 1] == ' ' or s[p - 1] == '\t' or s[p - 1] == '\n')) {
                p = str.utf8PrevIndex(s, p) orelse 0;
            }
            while (p > 0 and s[p - 1] != ' ' and s[p - 1] != '\t' and s[p - 1] != '\n') {
                p = str.utf8PrevIndex(s, p) orelse 0;
            }
        } else {
            p = str.utf8PrevIndex(s, p) orelse 0;
        }
        self.text.erase(p, self.caret - p);
        self.caret = p;
        self.sel_anchor = p;
    }

    fn deleteFwd(self: *TextInput) void {
        if (self.hasSel()) {
            self.deleteSel();
            return;
        }
        const s = self.text.slice();
        if (self.caret >= s.len) return;
        const next = str.utf8NextIndex(s, self.caret);
        self.text.erase(self.caret, next - self.caret);
    }

    fn moveLeft(self: *TextInput, shift: bool, word: bool) void {
        if (!shift and self.hasSel()) {
            const b = self.selBounds();
            self.caret = b.a;
            self.sel_anchor = b.a;
            return;
        }
        if (self.caret == 0) return;
        const s = self.text.slice();
        var p = self.caret;
        if (word) {
            while (p > 0 and (s[p - 1] == ' ' or s[p - 1] == '\t')) {
                p = str.utf8PrevIndex(s, p) orelse 0;
            }
            while (p > 0 and s[p - 1] != ' ' and s[p - 1] != '\t' and s[p - 1] != '\n') {
                p = str.utf8PrevIndex(s, p) orelse 0;
            }
        } else {
            p = str.utf8PrevIndex(s, p) orelse 0;
        }
        self.caret = p;
        if (!shift) self.sel_anchor = p;
    }

    fn moveRight(self: *TextInput, shift: bool, word: bool) void {
        if (!shift and self.hasSel()) {
            const b = self.selBounds();
            self.caret = b.b;
            self.sel_anchor = b.b;
            return;
        }
        const s = self.text.slice();
        if (self.caret >= s.len) return;
        var p = self.caret;
        if (word) {
            while (p < s.len and (s[p] == ' ' or s[p] == '\t')) {
                p = str.utf8NextIndex(s, p);
            }
            while (p < s.len and s[p] != ' ' and s[p] != '\t' and s[p] != '\n') {
                p = str.utf8NextIndex(s, p);
            }
        } else {
            p = str.utf8NextIndex(s, p);
        }
        self.caret = p;
        if (!shift) self.sel_anchor = p;
    }
};

const UiMsg = struct {
    is_user: bool = false,
    raw: str.Str = .{},
    stream_display: str.Str = .{},
    doc: ?*md.Doc = null,
    lay: layout.MsgLayout = .{},
    card_y: i32 = 0,
    card_h: i32 = 0,
    content_x: i32 = 0,
    content_y: i32 = 0,
    content_w: i32 = 0,
    copy_btn: gfx.Rect = .{},
    copied_until_ms: u64 = 0,

    fn deinit(self: *UiMsg, alloc: std.mem.Allocator) void {
        self.raw.deinit(alloc);
        self.stream_display.deinit(alloc);
        if (self.doc) |d| d.deinit(alloc);
        self.lay.deinit(alloc);
    }
};

const App = struct {
    alloc: std.mem.Allocator,
    hwnd: ?win.HWND = null,
    g: ?*gfx.Gfx = null,
    win_w: i32 = 1100,
    win_h: i32 = 760,
    dpi: u32 = 96,

    cur_default: ?win.HCURSOR = null,
    cur_ibeam: ?win.HCURSOR = null,
    cur_hand: ?win.HCURSOR = null,
    cur_active: ?win.HCURSOR = null,
    mode: theme.Mode = .system,
    theme_buttons: [3]gfx.Rect = @splat(.{}),

    // Data & networking
    st: store.Store = undefined,
    net_client: ?*net.NetClient = null,
    history: store.MetaList = .{},
    current_chat: ?*store.Chat = null,
    msgs: std.ArrayListUnmanaged(UiMsg) = .empty,

    model_idx: usize = 0,
    generating: bool = false,
    has_api_key: bool = false,
    key_checked: bool = false,
    pending_prompt: ?[]u8 = null,

    // Async key lookup worker
    key_thread: ?win.HANDLE = null,
    fetched_key: ?[]u8 = null,
    key_action_send: bool = false,

    // Layout & UI state
    sidebar_open: bool = true,
    sidebar_collapsed: bool = false,
    history_scroll_y: i32 = 0,
    chat_scroll_y: i32 = 0,
    chat_content_h: i32 = 0,
    auto_scroll: bool = true,
    dragging_scrollbar: bool = false,
    scroll_drag_offset: i32 = 0,

    // Message selection
    sel_msg_idx: i32 = -1,
    sel_anchor: usize = 0,
    sel_caret: usize = 0,
    dragging_msg_sel: bool = false,

    // Composer & modals
    composer: TextInput = .{ .multiline = true, .masked = false },
    composer_focused: bool = true,
    composer_h: i32 = 54,
    pending_high_surrogate: u16 = 0,

    model_menu_open: bool = false,
    key_modal_open: bool = false,
    key_peek: bool = false,
    key_input: TextInput = .{ .multiline = false, .masked = true },

    // Toast
    toast_buf: [256]u8 = .{0} ** 256,
    toast_len: usize = 0,
    toast_until_ms: u64 = 0,

    // Mouse & frame state
    mouse_x: i32 = -1,
    mouse_y: i32 = -1,
    hovered_hist_idx: i32 = -1,
    hovered_hist_del_idx: i32 = -1,
    window_focused: bool = true,
    caret_visible: bool = true,
    last_paint_ms: u64 = 0,
    frame_timer_armed: bool = false,
    needs_render: bool = true,

    // Hit rects
    r_sidebar_toggle: gfx.Rect = .{},
    r_new_chat: gfx.Rect = .{},
    r_model_btn: gfx.Rect = .{},
    r_key_btn: gfx.Rect = .{},
    r_del_btn: gfx.Rect = .{},
    r_send_btn: gfx.Rect = .{},
    r_composer_box: gfx.Rect = .{},
    r_composer_text: gfx.Rect = .{},
    r_chat_viewport: gfx.Rect = .{},
    r_chat_scrollbar: gfx.Rect = .{},
    r_hist_viewport: gfx.Rect = .{},
    r_starter: [3]gfx.Rect = [_]gfx.Rect{.{}} ** 3,
    r_model_menu: gfx.Rect = .{},
    r_model_items: [MODELS.len]gfx.Rect = [_]gfx.Rect{.{}} ** MODELS.len,
    r_modal_box: gfx.Rect = .{},
    r_modal_input: gfx.Rect = .{},
    r_modal_peek: gfx.Rect = .{},
    r_modal_save: gfx.Rect = .{},
    r_modal_clear: gfx.Rect = .{},
    r_modal_cancel: gfx.Rect = .{},

    inline fn s(self: *const App, dip: i32) i32 {
        return @divTrunc(dip * @as(i32, @intCast(self.dpi)) + 48, 96);
    }

    inline fn sf(self: *const App, dip: f32) f32 {
        return dip * (@as(f32, @floatFromInt(self.dpi)) / 96.0);
    }

    fn requestRedraw(self: *App) void {
        self.needs_render = true;
        const hwnd = self.hwnd orelse return;
        if (self.generating) {
            const now = win.nowMs();
            if (now -| self.last_paint_ms < 16) {
                if (!self.frame_timer_armed) {
                    _ = win.SetTimer(hwnd, TIMER_FRAME, 16, null);
                    self.frame_timer_armed = true;
                }
                return;
            }
        }
        _ = win.InvalidateRect(hwnd, null, win.FALSE);
    }

    fn showToast(self: *App, msg: []const u8) void {
        if (msg.len == 0) return;
        const n = @min(msg.len, self.toast_buf.len);
        @memcpy(self.toast_buf[0..n], msg[0..n]);
        self.toast_len = n;
        self.toast_until_ms = win.nowMs() + 3500;
        if (self.hwnd) |hwnd| {
            _ = win.SetTimer(hwnd, TIMER_TOAST, 3550, null);
        }
        self.requestRedraw();
    }

    fn setCursor(self: *App, c: ?win.HCURSOR) void {
        if (self.cur_active != c) {
            self.cur_active = c;
            _ = win.SetCursor(c);
        }
    }

    fn clipboardSet(self: *App, text: []const u8) void {
        const hwnd = self.hwnd orelse return;
        const w = str.utf8ToUtf16AllocZ(self.alloc, text) catch return;
        defer self.alloc.free(w);

        if (win.OpenClipboard(hwnd) == 0) return;
        defer _ = win.CloseClipboard();
        _ = win.EmptyClipboard();

        const bytes = (w.len + 1) * @sizeOf(u16);
        const hmem = win.GlobalAlloc(win.GMEM_MOVEABLE, bytes) orelse return;
        const ptr = win.GlobalLock(hmem) orelse {
            _ = win.GlobalFree(hmem);
            return;
        };
        const dst: [*]u16 = @ptrCast(@alignCast(ptr));
        @memcpy(dst[0 .. w.len + 1], w.ptr[0 .. w.len + 1]);
        _ = win.GlobalUnlock(hmem);
        if (win.SetClipboardData(win.CF_UNICODETEXT, hmem) == null) {
            _ = win.GlobalFree(hmem);
        }
    }

    fn clipboardPaste(self: *App) void {
        const hwnd = self.hwnd orelse return;
        if (win.OpenClipboard(hwnd) == 0) return;
        defer _ = win.CloseClipboard();

        const hmem = win.GetClipboardData(win.CF_UNICODETEXT) orelse return;
        const ptr = win.GlobalLock(hmem) orelse return;
        defer _ = win.GlobalUnlock(hmem);

        const wptr: [*:0]const u16 = @ptrCast(@alignCast(ptr));
        const wslice = std.mem.span(wptr);
        const utf8 = str.utf16ToUtf8Alloc(self.alloc, wslice) catch return;
        defer {
            if (self.key_modal_open) std.crypto.secureZero(u8, utf8);
            self.alloc.free(utf8);
        }

        const ti = if (self.key_modal_open) &self.key_input else &self.composer;
        ti.insert(self.alloc, utf8);
        self.requestRedraw();
    }

    fn clearUiMsgs(self: *App) void {
        for (self.msgs.items) |*m| m.deinit(self.alloc);
        self.msgs.clearRetainingCapacity();
        self.sel_msg_idx = -1;
        self.sel_anchor = 0;
        self.sel_caret = 0;
        self.chat_scroll_y = 0;
        self.chat_content_h = 0;
    }

    fn appendUiMsg(self: *App, is_user: bool, content: []const u8, render_md: bool) void {
        var m: UiMsg = .{ .is_user = is_user };
        if (content.len > 0) {
            m.raw.append(self.alloc, content) catch {};
            if (render_md) {
                m.doc = md.parse(self.alloc, content) catch null;
            } else {
                str.utf8FilterProblemGlyphs(self.alloc, &m.stream_display, content) catch {};
            }
        }
        self.msgs.append(self.alloc, m) catch {
            m.deinit(self.alloc);
        };
    }

    fn reloadHistory(self: *App) void {
        if (!self.st.loadIndex(&self.history)) {
            self.showToast("Could not load conversation history");
        }
        self.requestRedraw();
    }

    fn findModelIndex(model: []const u8) usize {
        for (MODELS, 0..) |m, i| {
            if (std.mem.eql(u8, m, model)) return i;
        }
        return 0;
    }

    fn loadChatIntoUi(self: *App, chat_opt: ?*store.Chat) void {
        if (self.current_chat) |c| c.deinit(self.alloc);
        self.current_chat = chat_opt;
        self.clearUiMsgs();
        if (chat_opt) |chat| {
            self.model_idx = findModelIndex(chat.model);
            for (chat.messages.items) |msg| {
                const is_user = std.mem.eql(u8, msg.role, "user");
                self.appendUiMsg(is_user, msg.content, true);
            }
        }
        self.auto_scroll = true;
        self.requestRedraw();
    }

    fn updateSidebarCollapse(self: *App) void {
        const narrow = self.win_w < self.s(COLLAPSE_BREAKPT_DIP);
        if (narrow != self.sidebar_collapsed) {
            self.sidebar_collapsed = narrow;
            self.sidebar_open = !narrow;
        }
    }

    fn keyLookupWorker(arg: ?*anyopaque) callconv(.winapi) win.DWORD {
        const self: *App = @ptrCast(@alignCast(arg.?));
        self.fetched_key = secret.lookup(self.alloc);
        if (self.hwnd) |hwnd| {
            _ = win.PostMessageW(hwnd, WM_APP_KEY_DONE, 0, 0);
        }
        return 0;
    }

    fn startAsyncKeyLookup(self: *App, for_send: bool) void {
        if (self.key_thread != null) return;
        self.key_action_send = for_send;
        self.fetched_key = null;
        self.key_thread = win.CreateThread(null, 0, keyLookupWorker, self, 0, null);
    }

    fn startStreamWithKey(self: *App, api_key: []const u8) void {
        const prompt = self.pending_prompt orelse return;
        const model = MODELS[self.model_idx];

        if (self.current_chat == null) {
            self.current_chat = store.Chat.createNew(self.alloc, model) catch null;
        }
        const chat = self.current_chat orelse return;

        if (chat.messages.items.len == 0) {
            var p: usize = 0;
            var chars: usize = 0;
            while (p < prompt.len and chars < 48) : (chars += 1) {
                if (prompt[p] == '\n' or prompt[p] == '\r') break;
                p = str.utf8NextIndex(prompt, p);
            }
            chat.setTitle(self.alloc, prompt[0..p]) catch {};
        }

        chat.setModel(self.alloc, model) catch {};
        chat.appendMessage(self.alloc, "user", prompt) catch {};
        self.appendUiMsg(true, prompt, true);
        self.appendUiMsg(false, "", false);

        self.alloc.free(prompt);
        self.pending_prompt = null;

        self.st.saveChatAsync(chat);

        // Update in-memory sidebar metadata immediately without blocking on disk
        var found = false;
        for (self.history.items.items, 0..) |*item, i| {
            if (std.mem.eql(u8, item.id, chat.id)) {
                const new_title = self.alloc.dupe(u8, chat.title) catch break;
                const new_model = self.alloc.dupe(u8, chat.model) catch {
                    self.alloc.free(new_title);
                    break;
                };
                self.alloc.free(item.title);
                self.alloc.free(item.model);
                item.title = new_title;
                item.model = new_model;
                item.updated_at = chat.updated_at;
                // Move to end (newest)
                const moved = item.*;
                const tail = self.history.items.items.len - 1 - i;
                if (tail > 0) {
                    std.mem.copyForwards(store.ChatMeta, self.history.items.items[i .. i + tail], self.history.items.items[i + 1 ..]);
                }
                self.history.items.items[self.history.items.items.len - 1] = moved;
                found = true;
                break;
            }
        }
        if (!found) {
            const id_c = self.alloc.dupe(u8, chat.id) catch null;
            const title_c = self.alloc.dupe(u8, chat.title) catch null;
            const model_c = self.alloc.dupe(u8, chat.model) catch null;
            if (id_c != null and title_c != null and model_c != null) {
                self.history.items.append(self.alloc, .{
                    .id = id_c.?,
                    .title = title_c.?,
                    .model = model_c.?,
                    .updated_at = chat.updated_at,
                }) catch {
                    self.alloc.free(id_c.?);
                    self.alloc.free(title_c.?);
                    self.alloc.free(model_c.?);
                };
            } else {
                if (id_c) |x| self.alloc.free(x);
                if (title_c) |x| self.alloc.free(x);
                if (model_c) |x| self.alloc.free(x);
            }
        }

        self.auto_scroll = true;
        self.requestRedraw();

        if (self.net_client) |nc| {
            if (!nc.startStream(api_key, model, chat.messages.items)) {
                self.generating = false;
                self.showToast("Failed to start network stream");
            }
        }
    }

    fn openKeyModal(self: *App) void {
        self.key_modal_open = true;
        self.model_menu_open = false;
        self.key_peek = false;
        self.key_input.clear();
        self.caret_visible = true;
        self.requestRedraw();
    }

    fn beginSendPrompt(self: *App, raw_text: []const u8) void {
        if (self.generating) return;
        const trimmed = std.mem.trim(u8, raw_text, " \t\n\r");
        if (trimmed.len == 0) return;

        if (self.pending_prompt) |p| self.alloc.free(p);
        self.pending_prompt = self.alloc.dupe(u8, trimmed) catch return;
        self.composer.clear();
        self.generating = true;
        self.requestRedraw();
        self.startAsyncKeyLookup(true);
    }

    fn handleKeyLookupDone(self: *App) void {
        if (self.key_thread) |th| {
            _ = win.WaitForSingleObject(th, win.INFINITE);
            _ = win.CloseHandle(th);
            self.key_thread = null;
        }
        const key_opt = self.fetched_key;
        self.fetched_key = null;
        defer if (key_opt) |k| secret.freeKey(self.alloc, k);

        self.key_checked = true;
        self.has_api_key = (key_opt != null and key_opt.?.len > 0);

        if (self.key_action_send) {
            if (!self.generating) {
                if (self.pending_prompt) |p| {
                    self.composer.set(self.alloc, p);
                    self.alloc.free(p);
                    self.pending_prompt = null;
                }
            } else if (!self.has_api_key) {
                if (self.pending_prompt) |p| {
                    self.composer.set(self.alloc, p);
                    self.alloc.free(p);
                    self.pending_prompt = null;
                }
                self.generating = false;
                self.openKeyModal();
                self.showToast("Add your Cerebras API key, then send again");
            } else {
                self.startStreamWithKey(key_opt.?);
            }
        }
        self.requestRedraw();
    }

    fn actionNewChat(self: *App) void {
        if (self.generating) {
            self.showToast("Stop the current response before starting a new chat");
            return;
        }
        const chat = store.Chat.createNew(self.alloc, MODELS[self.model_idx]) catch return;
        self.loadChatIntoUi(chat);
        self.composer_focused = true;
        self.model_menu_open = false;
        if (self.sidebar_collapsed) self.sidebar_open = false;
        self.requestRedraw();
    }

    fn actionDeleteChatById(self: *App, id: []const u8) void {
        if (self.generating) return;
        if (!self.st.deleteChat(id)) {
            self.showToast("Could not delete chat");
            return;
        }
        if (self.current_chat) |c| {
            if (std.mem.eql(u8, c.id, id)) {
                c.deinit(self.alloc);
                self.current_chat = null;
                self.clearUiMsgs();
            }
        }
        self.reloadHistory();
        self.showToast("Chat deleted");
    }

    fn actionStopGeneration(self: *App) void {
        if (!self.generating) return;
        if (self.net_client) |nc| nc.stop();
        if (self.key_thread != null) {
            self.generating = false;
            self.requestRedraw();
        }
    }

    fn actionSaveKey(self: *App) void {
        const trimmed = std.mem.trim(u8, self.key_input.text.slice(), " \t\r\n");
        if (trimmed.len == 0) {
            self.showToast("Enter an API key first");
            return;
        }
        if (secret.save(self.alloc, trimmed)) {
            self.has_api_key = true;
            self.key_checked = true;
            self.key_modal_open = false;
            self.key_input.clear();
            self.showToast("API key saved (Windows DPAPI)");
        } else {
            self.showToast("Could not save API key with DPAPI");
        }
        self.requestRedraw();
    }

    fn actionClearKey(self: *App) void {
        _ = secret.clear(self.alloc);
        self.has_api_key = secret.hasEnvApiKey();
        self.key_checked = true;
        self.key_input.clear();
        self.key_modal_open = false;
        self.showToast("API key removed");
        self.requestRedraw();
    }

    fn pollNetworkStream(self: *App) void {
        const nc = self.net_client orelse return;
        var chunk: str.Str = .{};
        defer chunk.deinit(self.alloc);
        var err_storage: [512]u8 = undefined;

        const res = nc.poll(&chunk, &err_storage);

        if (chunk.len() > 0 and self.msgs.items.len > 0) {
            const m = &self.msgs.items[self.msgs.items.len - 1];
            m.raw.append(self.alloc, chunk.slice()) catch {};
            str.utf8FilterProblemGlyphs(self.alloc, &m.stream_display, chunk.slice()) catch {};
            m.lay.cached_width = 0;
            self.requestRedraw();
        }

        if (res.done) {
            if (self.msgs.items.len > 0 and self.current_chat != null) {
                const m = &self.msgs.items[self.msgs.items.len - 1];
                const chat = self.current_chat.?;
                if (m.raw.len() > 0) {
                    chat.appendMessage(self.alloc, "assistant", m.raw.slice()) catch {};
                    if (m.doc) |d| d.deinit(self.alloc);
                    m.doc = md.parse(self.alloc, m.raw.slice()) catch null;
                    m.lay.cached_width = 0;
                    self.st.saveChatAsync(chat);
                } else {
                    const status_msg: []const u8 = if (res.error_msg.len > 0)
                        res.error_msg
                    else if (res.cancelled)
                        "Generation stopped."
                    else
                        "Cerebras returned an empty response.";
                    m.raw.clear();
                    m.raw.append(self.alloc, status_msg) catch {};
                    if (m.doc) |d| d.deinit(self.alloc);
                    m.doc = md.parse(self.alloc, status_msg) catch null;
                    m.lay.cached_width = 0;
                }
            }
            if (res.error_msg.len > 0 and !res.cancelled) {
                self.showToast(res.error_msg);
            }
            self.generating = false;
            self.composer_focused = true;
            if (self.hwnd) |hwnd| {
                if (self.frame_timer_armed) {
                    _ = win.KillTimer(hwnd, TIMER_FRAME);
                    self.frame_timer_armed = false;
                }
            }
            self.requestRedraw();
        }
    }

    // ---- Layout ----
    fn computeComposerGeometry(self: *App, main_x: i32, main_w: i32) void {
        const g = self.g orelse return;
        var col_w = main_w - self.s(48);
        const max_col = self.s(MAX_CHAT_COL_W_DIP);
        if (col_w > max_col) col_w = max_col;
        if (col_w < self.s(240)) col_w = @max(self.s(120), main_w - self.s(16));
        const col_x = main_x + @divTrunc(main_w - col_w, 2);

        const text_w = @max(self.s(80), col_w - self.s(72));
        const fm = g.fontMetrics(.regular, self.s(15));
        const lh = fm.line_height + self.s(4);

        var lines: i32 = 1;
        const txt = self.composer.text.slice();
        if (txt.len > 0) {
            var pos: usize = 0;
            var cur_w: i32 = 0;
            while (pos < txt.len) {
                if (txt[pos] == '\n') {
                    lines += 1;
                    cur_w = 0;
                    pos += 1;
                    continue;
                }
                const d = str.utf8Decode(txt[pos..]);
                pos += d.len;
                const cw = g.charAdvance(.regular, self.s(15), d.cp);
                if (cur_w > 0 and cur_w + cw > text_w) {
                    lines += 1;
                    cur_w = cw;
                } else {
                    cur_w += cw;
                }
            }
        }
        if (lines > 5) lines = 5;
        const box_h = @max(self.s(54), lines * lh + self.s(24));
        self.composer_h = box_h;

        self.r_composer_box = .{ .x = col_x, .y = self.win_h - box_h - self.s(14), .w = col_w, .h = box_h };
        self.r_send_btn = .{ .x = col_x + col_w - self.s(44), .y = self.r_composer_box.y + box_h - self.s(44), .w = self.s(36), .h = self.s(36) };
        self.r_composer_text = .{ .x = col_x + self.s(16), .y = self.r_composer_box.y + self.s(12), .w = col_w - self.s(68), .h = box_h - self.s(24) };
    }

    fn relayoutMessages(self: *App) void {
        const g = self.g orelse return;
        const sb_w: i32 = if (!self.sidebar_collapsed and self.sidebar_open) self.s(SIDEBAR_WIDTH_DIP) else 0;
        const main_x = sb_w;
        const main_w = @max(1, self.win_w - sb_w);
        self.computeComposerGeometry(main_x, main_w);

        const topbar_h = self.s(TOPBAR_HEIGHT_DIP);
        self.r_chat_viewport = .{
            .x = main_x,
            .y = topbar_h,
            .w = main_w,
            .h = @max(self.s(40), self.r_composer_box.y - topbar_h - self.s(8)),
        };

        var col_w = main_w - self.s(48);
        const max_col = self.s(MAX_CHAT_COL_W_DIP);
        if (col_w > max_col) col_w = max_col;
        if (col_w < self.s(240)) col_w = @max(self.s(120), main_w - self.s(16));
        const col_x = main_x + @divTrunc(main_w - col_w, 2);

        const indent_user = if (col_w > self.s(440)) self.s(64) else self.s(20);
        const pad16 = self.s(16);
        const hdr34 = self.s(34);
        const pad14 = self.s(14);
        var y = self.s(20);

        for (self.msgs.items) |*m| {
            const card_x = if (m.is_user) (col_x + indent_user) else col_x;
            const card_w = if (m.is_user) (col_w - indent_user) else col_w;
            const inner_w = @max(self.s(80), card_w - pad16 * 2);

            if (m.lay.cached_width != inner_w or m.lay.cached_dpi != self.dpi) {
                layout.build(self.alloc, &m.lay, g, m.doc, m.stream_display.slice(), inner_w, self.dpi);
            }

            m.card_y = y;
            m.content_x = card_x + pad16;
            m.content_y = y + hdr34;
            m.content_w = inner_w;
            m.card_h = hdr34 + m.lay.total_height + pad14;
            m.copy_btn = .{ .x = card_x + card_w - self.s(38), .y = y + self.s(8), .w = self.s(28), .h = self.s(24) };
            y += m.card_h + pad14;
        }

        self.chat_content_h = y + self.s(12);
        const max_scroll = @max(0, self.chat_content_h - self.r_chat_viewport.h);
        if (self.auto_scroll) {
            self.chat_scroll_y = max_scroll;
        } else {
            self.chat_scroll_y = std.math.clamp(self.chat_scroll_y, 0, max_scroll);
        }
    }

    // ---- Rendering ----
    fn paintTopbar(self: *App, main_x: i32, main_w: i32) void {
        const g = self.g orelse return;
        const tbh = self.s(TOPBAR_HEIGHT_DIP);
        g.fillRect(main_x, 0, main_w, tbh, theme.colors.topbar_bg);
        g.fillRect(main_x, tbh - 1, main_w, 1, theme.colors.border_soft);

        // Sidebar toggle
        self.r_sidebar_toggle = .{ .x = main_x + self.s(14), .y = self.s(11), .w = self.s(32), .h = self.s(32) };
        const hov_sb = self.r_sidebar_toggle.contains(self.mouse_x, self.mouse_y);
        if (hov_sb) {
            g.fillRRect(self.r_sidebar_toggle.x, self.r_sidebar_toggle.y, self.r_sidebar_toggle.w, self.r_sidebar_toggle.h, self.sf(7.0), theme.colors.card_hover);
        }
        g.drawIcon(.sidebar, self.r_sidebar_toggle.x + self.s(7), self.r_sidebar_toggle.y + self.s(7), self.s(18), if (hov_sb) theme.colors.text else theme.colors.text_sub);

        // Right-side controls: [Model v] [API Key] [Delete]
        var rx = main_x + main_w - self.s(14);

        // Delete button
        rx -= self.s(34);
        self.r_del_btn = .{ .x = rx, .y = self.s(11), .w = self.s(32), .h = self.s(32) };
        const can_del = (self.current_chat != null and !self.generating);
        const hov_del = can_del and self.r_del_btn.contains(self.mouse_x, self.mouse_y);
        if (hov_del) {
            g.fillRRect(self.r_del_btn.x, self.r_del_btn.y, self.r_del_btn.w, self.r_del_btn.h, self.sf(7.0), COL_DANGER_SOFT);
        }
        g.drawIcon(
            .trash,
            self.r_del_btn.x + self.s(7),
            self.r_del_btn.y + self.s(7),
            self.s(18),
            if (!can_del) theme.colors.disabled else if (hov_del) theme.colors.danger else theme.colors.text_sub,
        );

        // API Key button
        const key_w = self.s(78);
        rx -= self.s(8) + key_w;
        self.r_key_btn = .{ .x = rx, .y = self.s(11), .w = key_w, .h = self.s(32) };
        const hov_key = self.r_key_btn.contains(self.mouse_x, self.mouse_y);
        g.fillRRect(self.r_key_btn.x, self.r_key_btn.y, self.r_key_btn.w, self.r_key_btn.h, self.sf(7.0), if (hov_key) theme.colors.card_hover else theme.colors.card);
        g.strokeRRect(self.r_key_btn.x, self.r_key_btn.y, self.r_key_btn.w, self.r_key_btn.h, self.sf(7.0), theme.colors.border);
        g.fillCircle(@floatFromInt(self.r_key_btn.x + self.s(13)), @floatFromInt(self.r_key_btn.y + self.s(16)), self.sf(3.5), if (self.has_api_key) theme.colors.success else theme.colors.accent);
        _ = g.drawText(self.r_key_btn.x + self.s(23), self.r_key_btn.y + self.s(21), .regular, self.s(13), theme.colors.text, "API Key");

        // Model dropdown pill
        const mname = MODELS[self.model_idx];
        const mw = @max(self.s(126), g.textWidth(.mono, self.s(12), mname) + self.s(34));
        rx -= self.s(8) + mw;
        self.r_model_btn = .{ .x = rx, .y = self.s(11), .w = mw, .h = self.s(32) };
        const hov_mod = !self.generating and self.r_model_btn.contains(self.mouse_x, self.mouse_y);
        g.fillRRect(self.r_model_btn.x, self.r_model_btn.y, mw, self.s(32), self.sf(7.0), if (hov_mod or self.model_menu_open) theme.colors.card_hover else theme.colors.card);
        g.strokeRRect(self.r_model_btn.x, self.r_model_btn.y, mw, self.s(32), self.sf(7.0), if (self.model_menu_open) theme.colors.accent else theme.colors.border);
        _ = g.drawText(self.r_model_btn.x + self.s(11), self.r_model_btn.y + self.s(20), .mono, self.s(12), if (self.generating) theme.colors.text_dim else theme.colors.text, mname);
        g.drawIcon(.chevron_down, self.r_model_btn.x + mw - self.s(22), self.r_model_btn.y + self.s(10), self.s(13), theme.colors.text_sub);

        // Chat title
        const tx = self.r_sidebar_toggle.x + self.s(42);
        const tw = rx - tx - self.s(14);
        if (tw > self.s(40)) {
            const title = if (self.current_chat) |c| c.title else "DKChatebras";
            g.drawTextEllipsize(tx, self.s(33), tw, .bold, self.s(15), theme.colors.text, title);
        }
    }

    fn paintSidebar(self: *App) void {
        if (!self.sidebar_open) return;
        const g = self.g orelse return;
        const sb_w = self.s(SIDEBAR_WIDTH_DIP);

        if (self.sidebar_collapsed) {
            g.fillRect(sb_w, 0, self.win_w - sb_w, self.win_h, COL_SCRIM);
        }

        g.fillRect(0, 0, sb_w, self.win_h, theme.colors.sidebar_bg);
        g.fillRect(sb_w - 1, 0, 1, self.win_h, theme.colors.border_soft);

        // Brand header
        g.drawIcon(.brand, self.s(18), self.s(16), self.s(22), theme.colors.accent);
        _ = g.drawText(self.s(46), self.s(33), .bold, self.s(14), theme.colors.text, "DKCHATEBRAS");

        // New Chat button
        self.r_new_chat = .{ .x = self.s(14), .y = self.s(56), .w = sb_w - self.s(28), .h = self.s(40) };
        const hov_new = self.r_new_chat.contains(self.mouse_x, self.mouse_y);
        g.fillRRect(self.r_new_chat.x, self.r_new_chat.y, self.r_new_chat.w, self.r_new_chat.h, self.sf(9.0), if (hov_new) theme.colors.card_hover else theme.colors.card);
        g.strokeRRect(self.r_new_chat.x, self.r_new_chat.y, self.r_new_chat.w, self.r_new_chat.h, self.sf(9.0), if (hov_new) theme.colors.button_border_hover else theme.colors.border);
        g.drawIcon(.plus, self.r_new_chat.x + self.s(12), self.r_new_chat.y + self.s(11), self.s(18), theme.colors.accent);
        _ = g.drawText(self.r_new_chat.x + self.s(36), self.r_new_chat.y + self.s(25), .bold, self.s(13), theme.colors.text, "New Chat");
        _ = g.drawText(self.r_new_chat.x + self.r_new_chat.w - self.s(48), self.r_new_chat.y + self.s(24), .mono, self.s(11), theme.colors.text_dim, "Ctrl+N");

        // History heading
        _ = g.drawText(self.s(20), self.s(122), .bold, self.s(10), theme.colors.text_dim, "CONVERSATIONS");

        const footer_h = self.s(106);
        self.r_hist_viewport = .{ .x = 0, .y = self.s(130), .w = sb_w - 1, .h = @max(0, self.win_h - self.s(130) - footer_h) };
        g.clipPush(self.r_hist_viewport);

        self.hovered_hist_idx = -1;
        self.hovered_hist_del_idx = -1;

        const item_h = self.s(54);
        const count = self.history.items.items.len;
        const total_h: i32 = @as(i32, @intCast(count)) * item_h;
        const max_sc = @max(0, total_h - self.r_hist_viewport.h);
        self.history_scroll_y = std.math.clamp(self.history_scroll_y, 0, max_sc);

        if (count == 0) {
            _ = g.drawText(self.s(20), self.s(156), .regular, self.s(13), theme.colors.text_dim, "No chats yet");
        } else {
            for (0..count) |row| {
                const idx = count - 1 - row;
                const m = &self.history.items.items[idx];
                const iy = self.r_hist_viewport.y + @as(i32, @intCast(row)) * item_h - self.history_scroll_y;
                if (iy + item_h < self.r_hist_viewport.y or iy > self.r_hist_viewport.y + self.r_hist_viewport.h) continue;

                const ir: gfx.Rect = .{ .x = self.s(10), .y = iy + self.s(2), .w = sb_w - self.s(22), .h = item_h - self.s(4) };
                const active = (self.current_chat != null and std.mem.eql(u8, self.current_chat.?.id, m.id));
                const hov = self.r_hist_viewport.contains(self.mouse_x, self.mouse_y) and ir.contains(self.mouse_x, self.mouse_y);
                if (hov) self.hovered_hist_idx = @intCast(idx);

                if (active or hov) {
                    g.fillRRect(ir.x, ir.y, ir.w, ir.h, self.sf(8.0), if (active) theme.colors.history_active else theme.colors.history_hover);
                }
                if (active) {
                    g.fillRRect(ir.x, ir.y + self.s(10), @max(2, self.s(3)), ir.h - self.s(20), 1.5, theme.colors.accent);
                }

                const text_max_w = ir.w - self.s(if (hov) 44 else 20);
                g.drawTextEllipsize(
                    ir.x + self.s(12),
                    ir.y + self.s(21),
                    text_max_w,
                    if (active) .bold else .regular,
                    self.s(13),
                    if (active) theme.colors.text else theme.colors.text_sub,
                    m.title,
                );

                var sub_buf: [64]u8 = undefined;
                const sub_text: []const u8 = if (win.unixSecToLocalSystemTime(m.updated_at)) |st| blk: {
                    const mon = if (st.wMonth >= 1 and st.wMonth <= 12) MONTHS[st.wMonth - 1] else "Jan";
                    break :blk std.fmt.bufPrint(&sub_buf, "{s} {d} \xC2\xB7 {d:0>2}:{d:0>2}", .{ mon, st.wDay, st.wHour, st.wMinute }) catch m.model;
                } else m.model;

                g.drawTextEllipsize(ir.x + self.s(12), ir.y + self.s(39), text_max_w, .regular, self.s(11), theme.colors.text_dim, sub_text);

                if (hov and !self.generating) {
                    const dr: gfx.Rect = .{ .x = ir.x + ir.w - self.s(30), .y = ir.y + self.s(12), .w = self.s(24), .h = self.s(24) };
                    const hdel = dr.contains(self.mouse_x, self.mouse_y);
                    if (hdel) {
                        self.hovered_hist_del_idx = @intCast(idx);
                        g.fillRRect(dr.x, dr.y, dr.w, dr.h, self.sf(5.0), COL_DANGER_SOFT);
                    }
                    g.drawIcon(.trash, dr.x + self.s(4), dr.y + self.s(4), self.s(15), if (hdel) theme.colors.danger else theme.colors.text_dim);
                }
            }
        }
        g.clipPop();

        // Sidebar footer
        const fy = self.win_h - self.s(54);
        const labels = [_][]const u8{ "Light", "Dark", "System" };
        for (labels, 0..) |label, i| {
            const r = gfx.Rect{ .x = self.s(14 + 81 * @as(i32, @intCast(i))), .y = fy - self.s(44), .w = self.s(77), .h = self.s(32) };
            self.theme_buttons[i] = r;
            const active = i == @intFromEnum(self.mode);
            const hover = r.contains(self.mouse_x, self.mouse_y);
            g.fillRRect(r.x, r.y, r.w, r.h, self.sf(7), if (hover) theme.colors.card_hover else theme.colors.card);
            g.strokeRRect(r.x, r.y, r.w, r.h, self.sf(7), if (active) theme.colors.accent else theme.colors.border);
            const width = g.textWidth(.bold, self.s(12), label);
            _ = g.drawText(r.x + @divTrunc(r.w - width, 2), r.y + self.s(21), .bold, self.s(12), if (active) theme.colors.accent else theme.colors.text_sub, label);
        }
        g.fillRect(self.s(14), fy, sb_w - self.s(28), 1, theme.colors.border_soft);
        g.fillCircle(@floatFromInt(self.s(24)), @floatFromInt(fy + self.s(27)), self.sf(4.0), if (self.has_api_key) theme.colors.success else theme.colors.accent);
        const st_title = if (self.has_api_key) "Cerebras Ready" else "API Key Needed";
        _ = g.drawText(self.s(36), fy + self.s(24), .bold, self.s(12), theme.colors.text, st_title);
        _ = g.drawText(self.s(36), fy + self.s(40), .mono, self.s(10), theme.colors.text_dim, MODELS[self.model_idx]);
    }

    fn paintEmptyState(self: *App) void {
        const g = self.g orelse return;
        const vp = self.r_chat_viewport;
        const cx = vp.x + @divTrunc(vp.w, 2);
        const cy = @max(vp.y + self.s(84), vp.y + @divTrunc(vp.h, 2) - self.s(36));

        const r34 = self.s(34);
        g.fillCircle(@floatFromInt(cx), @floatFromInt(cy - self.s(44)), @floatFromInt(r34), theme.colors.card);
        g.strokeRRect(cx - r34, cy - self.s(78), r34 * 2, r34 * 2, @floatFromInt(r34), theme.colors.border);
        g.drawIcon(.brand, cx - self.s(15), cy - self.s(59), self.s(30), theme.colors.accent);

        const heading = "DKChatebras";
        const hw = g.textWidth(.bold, self.s(28), heading);
        _ = g.drawText(cx - @divTrunc(hw, 2), cy + self.s(26), .bold, self.s(28), theme.colors.text, heading);

        const sub = "Native Windows Cerebras client \xC2\xB7 Direct HTTPS streaming";
        const sw = g.textWidth(.regular, self.s(14), sub);
        _ = g.drawText(cx - @divTrunc(sw, 2), cy + self.s(52), .regular, self.s(14), theme.colors.text_sub, sub);

        const avail_w = @min(self.s(640), vp.w - self.s(48));
        const card_w = @divTrunc(avail_w - self.s(20), 3);
        const stacked = card_w < self.s(165);
        const start_y = cy + self.s(80);
        const font12 = self.s(12);

        for (0..3) |i| {
            const r: gfx.Rect = if (stacked) blk: {
                const w = @min(self.s(340), avail_w);
                break :blk .{ .x = cx - @divTrunc(w, 2), .y = start_y + @as(i32, @intCast(i)) * self.s(52), .w = w, .h = self.s(44) };
            } else blk: {
                const total = card_w * 3 + self.s(20);
                break :blk .{ .x = cx - @divTrunc(total, 2) + @as(i32, @intCast(i)) * (card_w + self.s(10)), .y = start_y, .w = card_w, .h = self.s(78) };
            };
            self.r_starter[i] = r;
            const hov = r.contains(self.mouse_x, self.mouse_y);
            g.fillRRect(r.x, r.y, r.w, r.h, self.sf(10.0), if (hov) theme.colors.card_hover else theme.colors.card);
            g.strokeRRect(r.x, r.y, r.w, r.h, self.sf(10.0), if (hov) theme.colors.suggestion_border_hover else theme.colors.border);

            const prompt = STARTER_PROMPTS[i];
            var p: usize = 0;
            var ty = r.y + self.s(if (stacked) 26 else 24);
            const max_lines: usize = if (stacked) 1 else 3;
            const max_tw = r.w - self.s(24);
            var ln: usize = 0;
            while (ln < max_lines and p < prompt.len) : (ln += 1) {
                const ls = p;
                var last_sp: ?usize = null;
                var w: i32 = 0;
                while (p < prompt.len) {
                    const d = str.utf8Decode(prompt[p..]);
                    const cw = g.charAdvance(.regular, font12, d.cp);
                    if (w > 0 and w + cw > max_tw) {
                        if (last_sp != null and ln + 1 < max_lines) p = last_sp.?;
                        break;
                    }
                    w += cw;
                    p += d.len;
                    if (d.cp == ' ') last_sp = p;
                }
                const col = if (hov) theme.colors.text else theme.colors.text_sub;
                if (ln + 1 == max_lines and p < prompt.len) {
                    g.drawTextEllipsize(r.x + self.s(12), ty, max_tw, .regular, font12, col, prompt[ls..]);
                } else {
                    _ = g.drawText(r.x + self.s(12), ty, .regular, font12, col, prompt[ls..p]);
                }
                while (p < prompt.len and prompt[p] == ' ') : (p += 1) {}
                ty += self.s(18);
            }
        }
    }

    fn paintMessages(self: *App) void {
        const g = self.g orelse return;
        const vp = self.r_chat_viewport;
        g.clipPush(vp);
        defer g.clipPop();

        if (self.msgs.items.len == 0) {
            self.paintEmptyState();
            self.r_chat_scrollbar = .{};
            return;
        }

        const tnow = win.nowMs();
        const vp_y0 = vp.y;
        const vp_y1 = vp.y + vp.h;
        const pad16 = self.s(16);
        const hdr34 = self.s(34);

        for (self.msgs.items, 0..) |*m, i| {
            const card_y = vp.y + m.card_y - self.chat_scroll_y;
            if (card_y + m.card_h < vp_y0 or card_y > vp_y1) continue;

            const card_x = m.content_x - pad16;
            const card_w = m.content_w + pad16 * 2;
            const rad = self.sf(13.0);

            g.fillRRect(card_x, card_y, card_w, m.card_h, rad, if (m.is_user) theme.colors.user_card else theme.colors.card);
            g.strokeRRect(card_x, card_y, card_w, m.card_h, rad, if (m.is_user) theme.colors.user_border else theme.colors.border_soft);

            const role = if (m.is_user) "YOU" else "DKCHATEBRAS";
            _ = g.drawText(card_x + pad16, card_y + self.s(21), .bold, self.s(10), if (m.is_user) theme.colors.text_sub else theme.colors.accent, role);

            // Copy button
            const cb: gfx.Rect = .{ .x = m.copy_btn.x, .y = card_y + self.s(7), .w = self.s(28), .h = self.s(24) };
            const hov_cp = vp.contains(self.mouse_x, self.mouse_y) and cb.contains(self.mouse_x, self.mouse_y);
            const copied = tnow < m.copied_until_ms;
            if (hov_cp or copied) {
                g.fillRRect(cb.x, cb.y, cb.w, cb.h, self.sf(5.0), theme.colors.card_hover);
            }
            g.drawIcon(
                if (copied) .check else .copy,
                cb.x + self.s(7),
                cb.y + self.s(5),
                self.s(14),
                if (copied) theme.colors.success else if (hov_cp) theme.colors.text else theme.colors.text_dim,
            );

            var s0: usize = 0;
            var s1: usize = 0;
            if (@as(i32, @intCast(i)) == self.sel_msg_idx) {
                s0 = self.sel_anchor;
                s1 = self.sel_caret;
            }
            const show_stream_cursor = (self.generating and i + 1 == self.msgs.items.len and !m.is_user and self.caret_visible);
            layout.paint(
                g,
                &m.lay,
                m.doc,
                m.stream_display.slice(),
                m.content_x,
                card_y + hdr34,
                vp_y0,
                vp_y1,
                s0,
                s1,
                show_stream_cursor,
                self.dpi,
            );
        }

        // Thin custom scrollbar
        if (self.chat_content_h > vp.h) {
            const track_h = vp.h - self.s(16);
            const thumb_h = @max(self.s(32), @divTrunc(vp.h * track_h, self.chat_content_h));
            const max_scroll = self.chat_content_h - vp.h;
            const thumb_y = vp.y + self.s(8) + @as(i32, @intCast(@divTrunc(@as(i64, self.chat_scroll_y) * (track_h - thumb_h), max_scroll)));
            const sb_w = @max(5, self.s(6));
            self.r_chat_scrollbar = .{ .x = vp.x + vp.w - self.s(11), .y = thumb_y, .w = sb_w, .h = thumb_h };
            const hov_sb = self.dragging_scrollbar or self.r_chat_scrollbar.contains(self.mouse_x, self.mouse_y);
            g.fillRRect(self.r_chat_scrollbar.x, self.r_chat_scrollbar.y, sb_w, thumb_h, @as(f32, @floatFromInt(sb_w)) * 0.5, if (hov_sb) theme.colors.scroll_hover else theme.colors.scroll_thumb);
        } else {
            self.r_chat_scrollbar = .{};
        }
    }

    fn paintComposer(self: *App) void {
        const g = self.g orelse return;
        const box = self.r_composer_box;
        const focused = self.composer_focused and !self.key_modal_open and !self.generating and self.window_focused;

        g.fillRRect(box.x, box.y, box.w, box.h, self.sf(14.0), theme.colors.composer);
        g.strokeRRect(box.x, box.y, box.w, box.h, self.sf(14.0), if (focused) theme.colors.accent else theme.colors.border);

        const tr = self.r_composer_text;
        g.clipPush(tr);
        const font15 = self.s(15);
        const fm = g.fontMetrics(.regular, font15);
        const lh = fm.line_height + self.s(4);

        const txt = self.composer.text.slice();
        if (txt.len == 0) {
            const ph = if (self.generating)
                "Streaming response... (Esc to stop)"
            else
                "Message DKChatebras... (Enter to send, Shift+Enter for newline)";
            g.drawTextEllipsize(tr.x, tr.y + fm.ascent + self.s(2), tr.w, .regular, font15, theme.colors.text_dim, ph);
            if (focused and self.caret_visible) {
                g.fillRect(tr.x, tr.y + self.s(3), @max(2, self.s(2)), lh - self.s(5), theme.colors.accent);
            }
        } else {
            const sb = self.composer.selBounds();
            // First pass: find caret visual Y to scroll vertically if > 5 lines
            var caret_rel_y: i32 = 0;
            {
                var cx: i32 = 0;
                var cy: i32 = 0;
                var p: usize = 0;
                while (p < txt.len and p < self.composer.caret) {
                    if (txt[p] == '\n') {
                        cx = 0;
                        cy += lh;
                        p += 1;
                        continue;
                    }
                    const d = str.utf8Decode(txt[p..]);
                    const cw = g.charAdvance(.regular, font15, d.cp);
                    if (cx > 0 and cx + cw > tr.w) {
                        cx = 0;
                        cy += lh;
                    }
                    cx += cw;
                    p += d.len;
                }
                caret_rel_y = cy;
            }
            const scroll_y: i32 = if (caret_rel_y + lh > tr.h) (caret_rel_y + lh - tr.h) else 0;

            var cur_x = tr.x;
            var cur_y = tr.y - scroll_y;
            var caret_x = tr.x;
            var caret_y = cur_y;
            var caret_placed = false;

            var pos: usize = 0;
            while (pos <= txt.len) {
                if (pos == self.composer.caret and !caret_placed) {
                    caret_x = cur_x;
                    caret_y = cur_y;
                    caret_placed = true;
                }
                if (pos == txt.len) break;

                if (txt[pos] == '\n') {
                    cur_x = tr.x;
                    cur_y += lh;
                    pos += 1;
                    continue;
                }
                const d = str.utf8Decode(txt[pos..]);
                const cw = g.charAdvance(.regular, font15, d.cp);
                if (cur_x > tr.x and (cur_x - tr.x) + cw > tr.w) {
                    cur_x = tr.x;
                    cur_y += lh;
                    if (pos == self.composer.caret) {
                        caret_x = cur_x;
                        caret_y = cur_y;
                    }
                }
                if (pos >= sb.a and pos < sb.b) {
                    g.fillRect(cur_x, cur_y + 1, cw, lh - 2, COL_SEL_BG);
                }
                _ = g.drawText(cur_x, cur_y + fm.ascent + self.s(2), .regular, font15, theme.colors.text, txt[pos .. pos + d.len]);
                cur_x += cw;
                pos += d.len;
            }
            if (focused and self.caret_visible) {
                g.fillRect(caret_x, caret_y + self.s(3), @max(2, self.s(2)), lh - self.s(5), theme.colors.accent);
            }
        }
        g.clipPop();

        // Send / Stop button
        const sb_btn = self.r_send_btn;
        const hov = sb_btn.contains(self.mouse_x, self.mouse_y);
        if (self.generating) {
            g.fillRRect(sb_btn.x, sb_btn.y, sb_btn.w, sb_btn.h, self.sf(9.0), if (hov) theme.colors.danger_hover else theme.colors.danger);
            g.drawIcon(.stop, sb_btn.x + self.s(9), sb_btn.y + self.s(9), self.s(18), gfx.rgb(255, 255, 255));
        } else {
            const has_text = self.composer.text.len() > 0;
            const bg = if (has_text) (if (hov) theme.colors.accent_hover else theme.colors.accent) else theme.colors.send_disabled;
            g.fillRRect(sb_btn.x, sb_btn.y, sb_btn.w, sb_btn.h, self.sf(9.0), bg);
            g.drawIcon(.send, sb_btn.x + self.s(9), sb_btn.y + self.s(9), self.s(18), if (has_text) gfx.rgb(255, 255, 255) else theme.colors.text_dim);
        }
    }

    fn paintModelMenu(self: *App) void {
        if (!self.model_menu_open) return;
        const g = self.g orelse return;
        const w = @max(self.s(176), self.r_model_btn.w + self.s(24));
        const h = @as(i32, @intCast(MODELS.len)) * self.s(36) + self.s(12);
        const x = self.r_model_btn.x + self.r_model_btn.w - w;
        const y = self.r_model_btn.y + self.r_model_btn.h + self.s(6);
        self.r_model_menu = .{ .x = x, .y = y, .w = w, .h = h };

        g.fillRRect(x, y, w, h, self.sf(10.0), theme.colors.menu);
        g.strokeRRect(x, y, w, h, self.sf(10.0), theme.colors.border);

        for (MODELS, 0..) |m, i| {
            const ir: gfx.Rect = .{ .x = x + self.s(6), .y = y + self.s(6) + @as(i32, @intCast(i)) * self.s(36), .w = w - self.s(12), .h = self.s(32) };
            self.r_model_items[i] = ir;
            const hov = ir.contains(self.mouse_x, self.mouse_y);
            const sel = (i == self.model_idx);
            if (hov or sel) {
                g.fillRRect(ir.x, ir.y, ir.w, ir.h, self.sf(6.0), if (hov) theme.colors.card_hover else theme.colors.selected);
            }
            _ = g.drawText(ir.x + self.s(10), ir.y + self.s(21), .mono, self.s(12), if (sel) theme.colors.text else theme.colors.text_sub, m);
            if (sel) {
                g.drawIcon(.check, ir.x + ir.w - self.s(22), ir.y + self.s(9), self.s(14), theme.colors.accent);
            }
        }
    }

    fn paintKeyModal(self: *App) void {
        if (!self.key_modal_open) return;
        const g = self.g orelse return;

        g.fillRect(0, 0, self.win_w, self.win_h, COL_SCRIM);

        const mw = @min(self.s(460), self.win_w - self.s(32));
        const mh = self.s(232);
        const mx = @divTrunc(self.win_w - mw, 2);
        const my = @divTrunc(self.win_h - mh, 2);
        self.r_modal_box = .{ .x = mx, .y = my, .w = mw, .h = mh };

        g.fillRRect(mx, my, mw, mh, self.sf(14.0), theme.colors.modal);
        g.strokeRRect(mx, my, mw, mh, self.sf(14.0), theme.colors.border);

        g.drawIcon(.key, mx + self.s(24), my + self.s(24), self.s(20), theme.colors.accent);
        _ = g.drawText(mx + self.s(52), my + self.s(40), .bold, self.s(17), theme.colors.text, "Connect to Cerebras");

        const d1 = "Stored encrypted for your Windows account (DPAPI).";
        const d2 = "Sent directly to api.cerebras.ai and nowhere else.";
        _ = g.drawText(mx + self.s(24), my + self.s(70), .regular, self.s(13), theme.colors.text_sub, d1);
        _ = g.drawText(mx + self.s(24), my + self.s(90), .regular, self.s(13), theme.colors.text_sub, d2);

        // Key input box
        self.r_modal_input = .{ .x = mx + self.s(24), .y = my + self.s(112), .w = mw - self.s(48), .h = self.s(42) };
        g.fillRRect(self.r_modal_input.x, self.r_modal_input.y, self.r_modal_input.w, self.r_modal_input.h, self.sf(8.0), theme.colors.input_bg);
        g.strokeRRect(self.r_modal_input.x, self.r_modal_input.y, self.r_modal_input.w, self.r_modal_input.h, self.sf(8.0), theme.colors.accent);

        self.r_modal_peek = .{
            .x = self.r_modal_input.x + self.r_modal_input.w - self.s(36),
            .y = self.r_modal_input.y + self.s(5),
            .w = self.s(32),
            .h = self.s(32),
        };
        if (self.r_modal_peek.contains(self.mouse_x, self.mouse_y)) {
            g.fillRRect(self.r_modal_peek.x, self.r_modal_peek.y, self.r_modal_peek.w, self.r_modal_peek.h, self.sf(6.0), theme.colors.card_hover);
        }
        g.drawIcon(.eye, self.r_modal_peek.x + self.s(7), self.r_modal_peek.y + self.s(7), self.s(18), if (self.key_peek) theme.colors.accent else theme.colors.text_sub);

        const text_clip: gfx.Rect = .{
            .x = self.r_modal_input.x + self.s(12),
            .y = self.r_modal_input.y + self.s(4),
            .w = self.r_modal_input.w - self.s(52),
            .h = self.s(34),
        };
        g.clipPush(text_clip);
        const baseline = self.r_modal_input.y + self.s(26);
        const font13 = self.s(13);
        const ktxt = self.key_input.text.slice();
        if (ktxt.len == 0) {
            const ph = if (self.has_api_key) "Enter new key to replace saved key..." else "csk-...";
            _ = g.drawText(text_clip.x, baseline, .mono, font13, theme.colors.text_dim, ph);
            if (self.caret_visible) {
                g.fillRect(text_clip.x, self.r_modal_input.y + self.s(10), @max(2, self.s(2)), self.s(22), theme.colors.accent);
            }
        } else {
            var disp = str.Str.initCap(self.alloc, ktxt.len * 3 + 4);
            defer disp.deinit(self.alloc);
            var caret_disp_bytes: usize = 0;
            var p: usize = 0;
            while (p < ktxt.len) {
                if (p == self.key_input.caret) caret_disp_bytes = disp.len();
                const nx = str.utf8NextIndex(ktxt, p);
                if (self.key_peek) {
                    disp.append(self.alloc, ktxt[p..nx]) catch {};
                } else {
                    disp.append(self.alloc, "\xE2\x80\xA2") catch {};
                }
                p = nx;
            }
            if (self.key_input.caret >= ktxt.len) caret_disp_bytes = disp.len();

            const caret_px = g.textWidth(.mono, font13, disp.slice()[0..caret_disp_bytes]);
            const scroll_x = if (caret_px > text_clip.w - self.s(10)) (caret_px - text_clip.w + self.s(10)) else 0;
            _ = g.drawText(text_clip.x - scroll_x, baseline, .mono, font13, theme.colors.text, disp.slice());
            if (self.caret_visible) {
                g.fillRect(text_clip.x + caret_px - scroll_x, self.r_modal_input.y + self.s(10), @max(2, self.s(2)), self.s(22), theme.colors.accent);
            }
        }
        g.clipPop();

        // Action buttons
        const by = my + mh - self.s(56);
        const bh = self.s(36);
        self.r_modal_save = .{ .x = mx + mw - self.s(124), .y = by, .w = self.s(100), .h = bh };
        self.r_modal_cancel = .{ .x = self.r_modal_save.x - self.s(94), .y = by, .w = self.s(84), .h = bh };
        self.r_modal_clear = if (self.has_api_key) .{ .x = mx + self.s(24), .y = by, .w = self.s(96), .h = bh } else .{};

        if (self.has_api_key) {
            const hc = self.r_modal_clear.contains(self.mouse_x, self.mouse_y);
            g.fillRRect(self.r_modal_clear.x, self.r_modal_clear.y, self.r_modal_clear.w, bh, self.sf(8.0), if (hc) COL_DANGER_SOFT else theme.colors.card);
            g.strokeRRect(self.r_modal_clear.x, self.r_modal_clear.y, self.r_modal_clear.w, bh, self.sf(8.0), if (hc) theme.colors.danger else theme.colors.border);
            const rw = g.textWidth(.regular, font13, "Remove");
            _ = g.drawText(self.r_modal_clear.x + @divTrunc(self.r_modal_clear.w - rw, 2), by + self.s(23), .regular, font13, theme.colors.danger, "Remove");
        }

        const hcan = self.r_modal_cancel.contains(self.mouse_x, self.mouse_y);
        g.fillRRect(self.r_modal_cancel.x, self.r_modal_cancel.y, self.r_modal_cancel.w, bh, self.sf(8.0), if (hcan) theme.colors.card_hover else theme.colors.card);
        g.strokeRRect(self.r_modal_cancel.x, self.r_modal_cancel.y, self.r_modal_cancel.w, bh, self.sf(8.0), theme.colors.border);
        const cw_c = g.textWidth(.regular, font13, "Cancel");
        _ = g.drawText(self.r_modal_cancel.x + @divTrunc(self.r_modal_cancel.w - cw_c, 2), by + self.s(23), .regular, font13, theme.colors.text_sub, "Cancel");

        const hsav = self.r_modal_save.contains(self.mouse_x, self.mouse_y);
        g.fillRRect(self.r_modal_save.x, self.r_modal_save.y, self.r_modal_save.w, bh, self.sf(8.0), if (hsav) theme.colors.accent_hover else theme.colors.accent);
        const sw_s = g.textWidth(.bold, font13, "Save Key");
        _ = g.drawText(self.r_modal_save.x + @divTrunc(self.r_modal_save.w - sw_s, 2), by + self.s(23), .bold, font13, gfx.rgb(255, 255, 255), "Save Key");
    }

    fn paintToast(self: *App) void {
        if (self.toast_len == 0 or win.nowMs() >= self.toast_until_ms) return;
        const g = self.g orelse return;
        const msg = self.toast_buf[0..self.toast_len];
        const font13 = self.s(13);
        const tw = g.textWidth(.regular, font13, msg) + self.s(32);
        const tx = self.r_chat_viewport.x + @divTrunc(self.r_chat_viewport.w - tw, 2);
        const ty = self.s(TOPBAR_HEIGHT_DIP + 12);
        const th = self.s(34);
        g.fillRRect(tx, ty, tw, th, self.sf(17.0), theme.colors.toast);
        g.strokeRRect(tx, ty, tw, th, self.sf(17.0), theme.colors.border);
        _ = g.drawText(tx + self.s(16), ty + self.s(22), .regular, font13, theme.colors.text, msg);
    }

    fn renderFrame(self: *App, target_dc: win.HDC) void {
        const g = self.g orelse return;
        self.relayoutMessages();
        g.clear(theme.colors.bg);

        const sb_w: i32 = if (!self.sidebar_collapsed and self.sidebar_open) self.s(SIDEBAR_WIDTH_DIP) else 0;
        const main_x = sb_w;
        const main_w = @max(1, self.win_w - sb_w);

        self.paintTopbar(main_x, main_w);
        self.paintMessages();
        self.paintComposer();

        self.paintSidebar();
        self.paintModelMenu();
        self.paintToast();
        self.paintKeyModal();

        g.present(target_dc);
        self.last_paint_ms = win.nowMs();
        self.needs_render = false;
    }

    // ---- Input Handling ----
    fn handleMouseMove(self: *App, x: i32, y: i32) void {
        self.mouse_x = x;
        self.mouse_y = y;

        if (self.dragging_scrollbar and self.chat_content_h > self.r_chat_viewport.h) {
            const track_h = self.r_chat_viewport.h - self.s(16);
            const thumb_h = self.r_chat_scrollbar.h;
            const max_scroll = self.chat_content_h - self.r_chat_viewport.h;
            const rel = y - (self.r_chat_viewport.y + self.s(8)) - self.scroll_drag_offset;
            if (track_h > thumb_h) {
                const sc: i32 = @intCast(@divTrunc(@as(i64, rel) * max_scroll, track_h - thumb_h));
                self.chat_scroll_y = std.math.clamp(sc, 0, max_scroll);
                self.auto_scroll = (self.chat_scroll_y >= max_scroll - self.s(8));
            }
            self.requestRedraw();
            return;
        }

        if (self.dragging_msg_sel and self.sel_msg_idx >= 0 and @as(usize, @intCast(self.sel_msg_idx)) < self.msgs.items.len) {
            const g = self.g orelse return;
            const m = &self.msgs.items[@intCast(self.sel_msg_idx)];
            const card_y = self.r_chat_viewport.y + m.card_y - self.chat_scroll_y;
            if (layout.hitTest(g, &m.lay, m.doc, m.stream_display.slice(), x - m.content_x, y - (card_y + self.s(34)), self.dpi)) |hit| {
                self.sel_caret = hit.byte_offset;
                self.requestRedraw();
            }
            return;
        }

        if (self.key_modal_open) {
            if (self.r_modal_input.contains(x, y) and !self.r_modal_peek.contains(x, y)) {
                self.setCursor(self.cur_ibeam);
            } else if (self.r_modal_save.contains(x, y) or self.r_modal_cancel.contains(x, y) or
                self.r_modal_peek.contains(x, y) or self.r_modal_clear.contains(x, y))
            {
                self.setCursor(self.cur_hand);
            } else {
                self.setCursor(self.cur_default);
            }
            self.requestRedraw();
            return;
        }

        var desired = self.cur_default;
        if (self.r_composer_text.contains(x, y)) {
            desired = self.cur_ibeam;
        } else if (self.r_send_btn.contains(x, y) or self.r_sidebar_toggle.contains(x, y) or
            self.r_model_btn.contains(x, y) or self.r_key_btn.contains(x, y) or
            self.r_del_btn.contains(x, y) or
            (self.sidebar_open and (self.r_new_chat.contains(x, y) or
                self.theme_buttons[0].contains(x, y) or self.theme_buttons[1].contains(x, y) or
                self.theme_buttons[2].contains(x, y) or
                (self.r_hist_viewport.contains(x, y) and self.history.items.items.len > 0))))
        {
            desired = self.cur_hand;
        } else if (self.r_chat_viewport.contains(x, y)) {
            if (self.msgs.items.len == 0) {
                for (self.r_starter) |r| {
                    if (r.contains(x, y)) desired = self.cur_hand;
                }
            } else if (self.g) |g| {
                const hdr34 = self.s(34);
                for (self.msgs.items) |*m| {
                    const card_y = self.r_chat_viewport.y + m.card_y - self.chat_scroll_y;
                    if (y < card_y or y > card_y + m.card_h) continue;
                    const cb: gfx.Rect = .{ .x = m.copy_btn.x, .y = card_y + self.s(7), .w = self.s(28), .h = self.s(24) };
                    if (cb.contains(x, y)) {
                        desired = self.cur_hand;
                        break;
                    }
                    if (x >= m.content_x and x <= m.content_x + m.content_w and y >= card_y + hdr34) {
                        const hit = layout.hitTest(g, &m.lay, m.doc, m.stream_display.slice(), x - m.content_x, y - (card_y + hdr34), self.dpi);
                        desired = if (hit != null and hit.?.url != null) self.cur_hand else self.cur_ibeam;
                        break;
                    }
                }
            }
        }
        self.setCursor(desired);
        self.requestRedraw();
    }

    fn handleMouseWheel(self: *App, x: i32, y: i32, wheel_delta: i32) void {
        const notches = @divTrunc(wheel_delta, win.WHEEL_DELTA);
        const delta = -notches * self.s(54);
        if (delta == 0) return;

        if (self.sidebar_open and self.r_hist_viewport.contains(x, y)) {
            self.history_scroll_y = @max(0, self.history_scroll_y + delta);
        } else if (!self.key_modal_open and self.r_chat_viewport.contains(x, y)) {
            const max_sc = @max(0, self.chat_content_h - self.r_chat_viewport.h);
            self.chat_scroll_y = std.math.clamp(self.chat_scroll_y + delta, 0, max_sc);
            self.auto_scroll = (self.chat_scroll_y >= max_sc - self.s(8));
        }
        self.requestRedraw();
    }

    fn handleLeftButtonDown(self: *App, x: i32, y: i32) void {
        self.mouse_x = x;
        self.mouse_y = y;

        // 1. API Key Modal
        if (self.key_modal_open) {
            if (self.r_modal_save.contains(x, y)) {
                self.actionSaveKey();
                return;
            }
            if (self.r_modal_cancel.contains(x, y)) {
                self.key_modal_open = false;
                self.requestRedraw();
                return;
            }
            if (self.has_api_key and self.r_modal_clear.contains(x, y)) {
                self.actionClearKey();
                return;
            }
            if (self.r_modal_peek.contains(x, y)) {
                self.key_peek = !self.key_peek;
                self.requestRedraw();
                return;
            }
            if (!self.r_modal_box.contains(x, y)) {
                self.key_modal_open = false;
                self.requestRedraw();
            }
            return;
        }

        // 2. Model dropdown popup
        if (self.model_menu_open) {
            for (MODELS, 0..) |mname, i| {
                if (self.r_model_items[i].contains(x, y)) {
                    self.model_idx = i;
                    self.model_menu_open = false;
                    if (self.current_chat) |chat| {
                        if (!self.generating) {
                            chat.setModel(self.alloc, mname) catch {};
                            self.st.saveChatAsync(chat);
                        }
                    }
                    self.requestRedraw();
                    return;
                }
            }
            self.model_menu_open = false;
            self.requestRedraw();
            if (self.r_model_btn.contains(x, y)) return;
        }

        // 3. Sidebar interactions
        if (self.sidebar_open) {
            const sb_w = self.s(SIDEBAR_WIDTH_DIP);
            if (self.sidebar_collapsed and x >= sb_w) {
                self.sidebar_open = false;
                self.requestRedraw();
                return;
            }
            if (x < sb_w) {
                for (self.theme_buttons, 0..) |r, i| {
                    if (r.contains(x, y)) {
                        self.mode = @enumFromInt(i);
                        theme.apply(self.hwnd orelse return, self.mode);
                        if (!theme.save(self.mode)) self.showToast("Could not save theme");
                        self.requestRedraw();
                        return;
                    }
                }
                if (self.r_new_chat.contains(x, y)) {
                    self.actionNewChat();
                    return;
                }
                const count = self.history.items.items.len;
                if (self.r_hist_viewport.contains(x, y) and count > 0) {
                    const item_h = self.s(54);
                    const rel_y = y - self.r_hist_viewport.y + self.history_scroll_y;
                    if (rel_y >= 0) {
                        const row: usize = @intCast(@divTrunc(rel_y, item_h));
                        if (row < count) {
                            const idx = count - 1 - row;
                            const iy = self.r_hist_viewport.y + @as(i32, @intCast(row)) * item_h - self.history_scroll_y;
                            const ir: gfx.Rect = .{ .x = self.s(10), .y = iy + self.s(2), .w = sb_w - self.s(22), .h = item_h - self.s(4) };
                            const dr: gfx.Rect = .{ .x = ir.x + ir.w - self.s(30), .y = ir.y + self.s(12), .w = self.s(24), .h = self.s(24) };
                            if (!self.generating and dr.contains(x, y)) {
                                const id_copy = self.alloc.dupe(u8, self.history.items.items[idx].id) catch return;
                                defer self.alloc.free(id_copy);
                                self.actionDeleteChatById(id_copy);
                                return;
                            }
                            if (ir.contains(x, y)) {
                                if (self.generating) {
                                    self.showToast("Stop the current response before switching chats");
                                    return;
                                }
                                const id = self.history.items.items[idx].id;
                                if (self.st.loadChat(id)) |chat| {
                                    self.loadChatIntoUi(chat);
                                    if (self.sidebar_collapsed) self.sidebar_open = false;
                                } else {
                                    self.showToast("Could not load conversation");
                                }
                                return;
                            }
                        }
                    }
                }
                return;
            }
        }

        // 4. Topbar buttons
        if (self.r_sidebar_toggle.contains(x, y)) {
            self.sidebar_open = !self.sidebar_open;
            self.requestRedraw();
            return;
        }
        if (self.r_model_btn.contains(x, y) and !self.generating) {
            self.model_menu_open = !self.model_menu_open;
            self.requestRedraw();
            return;
        }
        if (self.r_key_btn.contains(x, y)) {
            self.openKeyModal();
            return;
        }
        if (self.r_del_btn.contains(x, y) and self.current_chat != null and !self.generating) {
            const id_copy = self.alloc.dupe(u8, self.current_chat.?.id) catch return;
            defer self.alloc.free(id_copy);
            self.actionDeleteChatById(id_copy);
            return;
        }

        // 5. Composer / Send / Stop
        if (self.r_send_btn.contains(x, y)) {
            if (self.generating) self.actionStopGeneration() else self.beginSendPrompt(self.composer.text.slice());
            return;
        }
        if (self.r_composer_box.contains(x, y)) {
            self.composer_focused = true;
            self.sel_msg_idx = -1;
            self.caret_visible = true;
            self.requestRedraw();
            return;
        }

        // 6. Scrollbar drag
        if (self.r_chat_scrollbar.w > 0 and self.r_chat_scrollbar.contains(x, y)) {
            self.dragging_scrollbar = true;
            self.scroll_drag_offset = y - self.r_chat_scrollbar.y;
            if (self.hwnd) |hwnd| _ = win.SetCapture(hwnd);
            return;
        }

        // 7. Empty state starter cards
        if (self.msgs.items.len == 0) {
            for (0..3) |i| {
                if (self.r_starter[i].contains(x, y)) {
                    self.beginSendPrompt(STARTER_PROMPTS[i]);
                    return;
                }
            }
        }

        // 8. Message cards (copy, link, text selection)
        if (self.r_chat_viewport.contains(x, y)) {
            self.sel_msg_idx = -1;
            const hdr34 = self.s(34);
            const g = self.g orelse return;
            for (self.msgs.items, 0..) |*m, i| {
                const card_y = self.r_chat_viewport.y + m.card_y - self.chat_scroll_y;
                if (y < card_y or y > card_y + m.card_h) continue;

                const cb: gfx.Rect = .{ .x = m.copy_btn.x, .y = card_y + self.s(7), .w = self.s(28), .h = self.s(24) };
                if (cb.contains(x, y)) {
                    self.clipboardSet(m.raw.slice());
                    m.copied_until_ms = win.nowMs() + 1800;
                    self.showToast("Copied message to clipboard");
                    return;
                }

                if (layout.hitTest(g, &m.lay, m.doc, m.stream_display.slice(), x - m.content_x, y - (card_y + hdr34), self.dpi)) |hit| {
                    if (hit.url) |url| {
                        win.openUrlExternal(url);
                        return;
                    }
                    self.sel_msg_idx = @intCast(i);
                    self.sel_anchor = hit.byte_offset;
                    self.sel_caret = hit.byte_offset;
                    self.dragging_msg_sel = true;
                    self.composer_focused = false;
                    if (self.hwnd) |hwnd| _ = win.SetCapture(hwnd);
                    self.requestRedraw();
                    return;
                }
            }
        }
    }

    fn handleKeyDown(self: *App, vk: win.WPARAM) void {
        const ctrl = win.isKeyDown(win.VK_CONTROL);
        const shift = win.isKeyDown(win.VK_SHIFT);

        // Global shortcuts
        if (ctrl and vk == 'Q') {
            if (self.hwnd) |hwnd| _ = win.PostMessageW(hwnd, win.WM_CLOSE, 0, 0);
            return;
        }
        if (vk == win.VK_ESCAPE) {
            if (self.key_modal_open) {
                self.key_modal_open = false;
                self.requestRedraw();
                return;
            }
            if (self.model_menu_open) {
                self.model_menu_open = false;
                self.requestRedraw();
                return;
            }
            if (self.generating) {
                self.actionStopGeneration();
                return;
            }
            if (self.sel_msg_idx >= 0) {
                self.sel_msg_idx = -1;
                self.composer_focused = true;
                self.requestRedraw();
                return;
            }
            return;
        }

        if (!self.key_modal_open) {
            if (ctrl and vk == 'N') {
                self.actionNewChat();
                return;
            }
            if (ctrl and vk == 'B') {
                self.sidebar_open = !self.sidebar_open;
                self.requestRedraw();
                return;
            }
            if (ctrl and vk == 'K') {
                self.openKeyModal();
                return;
            }

            // Copy selected message text with Ctrl+C
            if (ctrl and vk == 'C' and self.sel_msg_idx >= 0 and
                @as(usize, @intCast(self.sel_msg_idx)) < self.msgs.items.len and
                self.sel_anchor != self.sel_caret)
            {
                const m = &self.msgs.items[@intCast(self.sel_msg_idx)];
                const txt = if (m.doc) |d| d.text else m.stream_display.slice();
                const a = @min(self.sel_anchor, self.sel_caret);
                const b = @min(txt.len, @max(self.sel_anchor, self.sel_caret));
                if (a < b) {
                    self.clipboardSet(txt[a..b]);
                    self.showToast("Copied selection");
                }
                return;
            }

            // PageUp / PageDown
            if (vk == win.VK_PRIOR or vk == win.VK_NEXT) {
                const step = @divTrunc(self.r_chat_viewport.h * 3, 4);
                const max_sc = @max(0, self.chat_content_h - self.r_chat_viewport.h);
                const delta = if (vk == win.VK_PRIOR) -step else step;
                self.chat_scroll_y = std.math.clamp(self.chat_scroll_y + delta, 0, max_sc);
                self.auto_scroll = (self.chat_scroll_y >= max_sc - self.s(8));
                self.requestRedraw();
                return;
            }
        }

        // Active text input
        const ti = if (self.key_modal_open) &self.key_input else &self.composer;
        if (!self.key_modal_open and self.generating) return;

        self.caret_visible = true;
        if (!self.key_modal_open) self.composer_focused = true;

        if (ctrl and vk == 'A') {
            ti.sel_anchor = 0;
            ti.caret = ti.text.len();
            self.requestRedraw();
            return;
        }
        if (ctrl and vk == 'C') {
            if (ti.hasSel() and !ti.masked) {
                const b = ti.selBounds();
                self.clipboardSet(ti.text.slice()[b.a..b.b]);
            }
            return;
        }
        if (ctrl and vk == 'X') {
            if (ti.hasSel() and !ti.masked) {
                const b = ti.selBounds();
                self.clipboardSet(ti.text.slice()[b.a..b.b]);
                ti.deleteSel();
                self.requestRedraw();
            }
            return;
        }
        if (ctrl and vk == 'V') {
            self.clipboardPaste();
            return;
        }

        switch (vk) {
            win.VK_RETURN => {
                if (self.key_modal_open) {
                    self.actionSaveKey();
                } else if (shift) {
                    ti.insert(self.alloc, "\n");
                    self.requestRedraw();
                } else {
                    self.beginSendPrompt(self.composer.text.slice());
                }
            },
            win.VK_BACK => {
                ti.backspace(ctrl);
                self.requestRedraw();
            },
            win.VK_DELETE => {
                ti.deleteFwd();
                self.requestRedraw();
            },
            win.VK_LEFT => {
                ti.moveLeft(shift, ctrl);
                self.requestRedraw();
            },
            win.VK_RIGHT => {
                ti.moveRight(shift, ctrl);
                self.requestRedraw();
            },
            win.VK_HOME => {
                ti.caret = 0;
                if (!shift) ti.sel_anchor = 0;
                self.requestRedraw();
            },
            win.VK_END => {
                ti.caret = ti.text.len();
                if (!shift) ti.sel_anchor = ti.caret;
                self.requestRedraw();
            },
            else => {},
        }
    }

    fn handleChar(self: *App, wch: u16) void {
        if (!self.key_modal_open and self.generating) return;
        if (wch < 0x20 or wch == 0x7F) return; // control chars handled by WM_KEYDOWN

        var cp: u32 = wch;
        if (wch >= 0xD800 and wch <= 0xDBFF) {
            self.pending_high_surrogate = wch;
            return;
        } else if (wch >= 0xDC00 and wch <= 0xDFFF) {
            if (self.pending_high_surrogate != 0) {
                cp = 0x10000 + ((@as(u32, self.pending_high_surrogate) - 0xD800) << 10) + (@as(u32, wch) - 0xDC00);
                self.pending_high_surrogate = 0;
            } else return;
        } else {
            self.pending_high_surrogate = 0;
        }

        var enc: [4]u8 = undefined;
        const n = str.utf8Encode(cp, &enc);
        const ti = if (self.key_modal_open) &self.key_input else &self.composer;
        self.caret_visible = true;
        if (!self.key_modal_open) self.composer_focused = true;
        ti.insert(self.alloc, enc[0..n]);
        self.requestRedraw();
    }

    fn handleMessage(self: *App, hwnd: win.HWND, msg: win.UINT, wParam: win.WPARAM, lParam: win.LPARAM) win.LRESULT {
        switch (msg) {
            win.WM_CREATE => {
                self.hwnd = hwnd;
                self.dpi = win.getWindowDpi(hwnd);
                self.mode = theme.load();
                theme.apply(hwnd, self.mode);

                var rc: win.RECT = .{ .left = 0, .top = 0, .right = 1100, .bottom = 760 };
                _ = win.GetClientRect(hwnd, &rc);
                self.win_w = @max(1, rc.right - rc.left);
                self.win_h = @max(1, rc.bottom - rc.top);

                self.g = gfx.Gfx.create(self.alloc, self.win_w, self.win_h) catch null;
                self.st.init(self.alloc);
                self.st.migrateLegacyIfNeeded();
                self.net_client = net.NetClient.create(self.alloc, hwnd, WM_APP_NET_WAKE) catch null;

                self.reloadHistory();
                self.updateSidebarCollapse();

                if (secret.hasEnvApiKey()) {
                    self.has_api_key = true;
                    self.key_checked = true;
                } else if (secret.hasSavedCredentialsFile(self.alloc)) {
                    self.startAsyncKeyLookup(false);
                } else {
                    self.has_api_key = false;
                    self.key_checked = true;
                }

                _ = win.SetTimer(hwnd, TIMER_BLINK, 530, null);
                return 0;
            },
            win.WM_SETTINGCHANGE, win.WM_THEMECHANGED => {
                if (self.mode == .system) {
                    theme.apply(hwnd, self.mode);
                    self.requestRedraw();
                }
                return win.DefWindowProcW(hwnd, msg, wParam, lParam);
            },
            win.WM_GETMINMAXINFO => {
                const mmi: *win.MINMAXINFO = @ptrFromInt(@as(usize, @bitCast(lParam)));
                mmi.ptMinTrackSize.x = self.s(480);
                mmi.ptMinTrackSize.y = self.s(420);
                return 0;
            },
            win.WM_DPICHANGED => {
                self.dpi = win.hiword(wParam);
                const suggested: *const win.RECT = @ptrFromInt(@as(usize, @bitCast(lParam)));
                _ = win.SetWindowPos(
                    hwnd,
                    null,
                    suggested.left,
                    suggested.top,
                    suggested.right - suggested.left,
                    suggested.bottom - suggested.top,
                    win.SWP_NOZORDER | win.SWP_NOACTIVATE,
                );
                self.updateSidebarCollapse();
                self.requestRedraw();
                return 0;
            },
            win.WM_SIZE => {
                const nw: i32 = @intCast(win.loword(lParam));
                const nh: i32 = @intCast(win.hiword(lParam));
                if (nw > 0 and nh > 0 and (nw != self.win_w or nh != self.win_h)) {
                    self.win_w = nw;
                    self.win_h = nh;
                    if (self.g) |g| _ = g.resize(nw, nh);
                    self.updateSidebarCollapse();
                    self.requestRedraw();
                }
                return 0;
            },
            win.WM_ERASEBKGND => return 1,
            win.WM_PAINT => {
                var ps: win.PAINTSTRUCT = undefined;
                if (win.BeginPaint(hwnd, &ps)) |dc| {
                    self.renderFrame(dc);
                    _ = win.EndPaint(hwnd, &ps);
                }
                return 0;
            },
            win.WM_SETCURSOR => {
                if (win.loword(lParam) == win.HTCLIENT) {
                    _ = win.SetCursor(self.cur_active orelse self.cur_default);
                    return 1;
                }
                return win.DefWindowProcW(hwnd, msg, wParam, lParam);
            },
            win.WM_MOUSEMOVE => {
                self.handleMouseMove(win.getXLparam(lParam), win.getYLparam(lParam));
                return 0;
            },
            win.WM_LBUTTONDOWN => {
                self.handleLeftButtonDown(win.getXLparam(lParam), win.getYLparam(lParam));
                return 0;
            },
            win.WM_LBUTTONUP => {
                if (self.dragging_scrollbar or self.dragging_msg_sel) {
                    self.dragging_scrollbar = false;
                    self.dragging_msg_sel = false;
                    _ = win.ReleaseCapture();
                }
                return 0;
            },
            win.WM_CAPTURECHANGED => {
                self.dragging_scrollbar = false;
                self.dragging_msg_sel = false;
                return 0;
            },
            win.WM_MOUSEWHEEL => {
                var pt: win.POINT = .{ .x = win.getXLparam(lParam), .y = win.getYLparam(lParam) };
                _ = win.ScreenToClient(hwnd, &pt);
                const wheel_delta: i32 = @as(i16, @bitCast(win.hiword(wParam)));
                self.handleMouseWheel(pt.x, pt.y, wheel_delta);
                return 0;
            },
            win.WM_KEYDOWN => {
                self.handleKeyDown(wParam);
                return 0;
            },
            win.WM_CHAR => {
                self.handleChar(@truncate(wParam));
                return 0;
            },
            win.WM_SETFOCUS => {
                self.window_focused = true;
                self.caret_visible = true;
                _ = win.SetTimer(hwnd, TIMER_BLINK, 530, null);
                self.requestRedraw();
                return 0;
            },
            win.WM_KILLFOCUS => {
                self.window_focused = false;
                _ = win.KillTimer(hwnd, TIMER_BLINK);
                self.requestRedraw();
                return 0;
            },
            win.WM_TIMER => {
                switch (wParam) {
                    TIMER_BLINK => {
                        if (self.composer_focused or self.key_modal_open or self.generating) {
                            self.caret_visible = !self.caret_visible;
                            self.requestRedraw();
                        }
                    },
                    TIMER_FRAME => {
                        _ = win.KillTimer(hwnd, TIMER_FRAME);
                        self.frame_timer_armed = false;
                        if (self.needs_render) {
                            _ = win.InvalidateRect(hwnd, null, win.FALSE);
                        }
                    },
                    TIMER_TOAST => {
                        _ = win.KillTimer(hwnd, TIMER_TOAST);
                        if (self.toast_len > 0 and win.nowMs() >= self.toast_until_ms) {
                            self.toast_len = 0;
                            self.requestRedraw();
                        }
                    },
                    else => {},
                }
                return 0;
            },
            WM_APP_NET_WAKE => {
                self.pollNetworkStream();
                return 0;
            },
            WM_APP_KEY_DONE => {
                self.handleKeyLookupDone();
                return 0;
            },
            win.WM_CLOSE => {
                self.cleanupResources();
                _ = win.DestroyWindow(hwnd);
                return 0;
            },
            win.WM_DESTROY => {
                self.hwnd = null;
                win.PostQuitMessage(0);
                return 0;
            },
            else => return win.DefWindowProcW(hwnd, msg, wParam, lParam),
        }
    }

    fn cleanupResources(self: *App) void {
        if (self.hwnd) |hwnd| {
            _ = win.KillTimer(hwnd, TIMER_BLINK);
            _ = win.KillTimer(hwnd, TIMER_FRAME);
            _ = win.KillTimer(hwnd, TIMER_TOAST);
        }
        if (self.net_client) |nc| {
            nc.destroy();
            self.net_client = null;
        }
        if (self.key_thread) |th| {
            _ = win.WaitForSingleObject(th, win.INFINITE);
            _ = win.CloseHandle(th);
            self.key_thread = null;
        }
        if (self.fetched_key) |k| {
            secret.freeKey(self.alloc, k);
            self.fetched_key = null;
        }
        self.st.shutdown();

        if (self.pending_prompt) |p| {
            self.alloc.free(p);
            self.pending_prompt = null;
        }
        self.clearUiMsgs();
        self.msgs.deinit(self.alloc);
        if (self.current_chat) |c| {
            c.deinit(self.alloc);
            self.current_chat = null;
        }
        self.history.deinit(self.alloc);
        self.composer.deinit(self.alloc);
        self.key_input.deinit(self.alloc);

        if (self.g) |g| {
            g.destroy();
            self.g = null;
        }
    }
};

fn wndProc(hwnd: win.HWND, msg: win.UINT, wParam: win.WPARAM, lParam: win.LPARAM) callconv(.winapi) win.LRESULT {
    if (msg == win.WM_NCCREATE) {
        const cs: *const win.CREATESTRUCTW = @ptrFromInt(@as(usize, @bitCast(lParam)));
        const self_ptr: isize = @intCast(@intFromPtr(cs.lpCreateParams));
        _ = win.SetWindowLongPtrW(hwnd, win.GWLP_USERDATA, self_ptr);
    }
    const raw = win.GetWindowLongPtrW(hwnd, win.GWLP_USERDATA);
    if (raw != 0) {
        const app: *App = @ptrFromInt(@as(usize, @bitCast(raw)));
        return app.handleMessage(hwnd, msg, wParam, lParam);
    }
    return win.DefWindowProcW(hwnd, msg, wParam, lParam);
}

fn createBrandIcon() ?win.HICON {
    var bmi: win.BITMAPINFO = .{};
    bmi.bmiHeader.biWidth = 32;
    bmi.bmiHeader.biHeight = -32;
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = win.BI_RGB;
    var bits: ?*anyopaque = null;
    const dib = win.CreateDIBSection(null, &bmi, win.DIB_RGB_COLORS, &bits, null, 0) orelse return null;
    defer _ = win.DeleteObject(dib);
    const pix: [*]u32 = @ptrCast(@alignCast(bits orelse return null));
    @memset(pix[0 .. 32 * 32], 0);

    var g: gfx.Gfx = .{
        .alloc = undefined,
        .w = 32,
        .h = 32,
        .pixels = pix,
        .glyphs = &.{},
    };
    g.clip_stack[0] = .{ .x = 0, .y = 0, .w = 32, .h = 32 };
    g.fillRRect(1, 1, 30, 30, 7.0, theme.colors.sidebar_bg);
    g.strokeRRect(1, 1, 30, 30, 7.0, theme.colors.border);
    g.drawIcon(.brand, 6, 6, 20, theme.colors.accent);

    const mask = win.CreateBitmap(32, 32, 1, 1, null) orelse return null;
    defer _ = win.DeleteObject(mask);
    const ii: win.ICONINFO = .{
        .fIcon = win.TRUE,
        .hbmMask = mask,
        .hbmColor = dib,
    };
    return win.CreateIconIndirect(&ii);
}

pub fn run(hInstance: ?win.HINSTANCE, nCmdShow: win.INT) win.INT {
    var heap = win.HeapAllocator.init();
    const alloc = heap.allocator();

    const brand_icon = createBrandIcon();
    defer if (brand_icon) |ic| {
        _ = win.DestroyIcon(ic);
    };

    const app = alloc.create(App) catch return 1;
    defer alloc.destroy(app);
    app.* = .{
        .alloc = alloc,
        .st = .{ .alloc = alloc },
        .cur_default = win.LoadCursorW(null, win.IDC_ARROW),
        .cur_ibeam = win.LoadCursorW(null, win.IDC_IBEAM),
        .cur_hand = win.LoadCursorW(null, win.IDC_HAND),
    };
    app.cur_active = app.cur_default;

    const wc: win.WNDCLASSEXW = .{
        .style = win.CS_HREDRAW | win.CS_VREDRAW,
        .lpfnWndProc = wndProc,
        .hInstance = hInstance,
        .hIcon = brand_icon orelse win.LoadIconW(null, win.IDI_APPLICATION),
        .hIconSm = brand_icon orelse win.LoadIconW(null, win.IDI_APPLICATION),
        .hCursor = app.cur_default,
        .hbrBackground = null,
        .lpszClassName = WND_CLASS_NAME.ptr,
    };
    if (win.RegisterClassExW(&wc) == 0) {
        app.cleanupResources();
        return 1;
    }

    // Scale initial window size for primary monitor DPI
    var init_dpi: i32 = 96;
    if (win.GetDC(null)) |sdc| {
        const d = win.GetDeviceCaps(sdc, win.LOGPIXELSX);
        if (d >= 48 and d <= 960) init_dpi = d;
        _ = win.ReleaseDC(null, sdc);
    }
    var wr: win.RECT = .{
        .left = 0,
        .top = 0,
        .right = @divTrunc(1100 * init_dpi + 48, 96),
        .bottom = @divTrunc(760 * init_dpi + 48, 96),
    };
    _ = win.AdjustWindowRectEx(&wr, win.WS_OVERLAPPEDWINDOW, win.FALSE, win.WS_EX_APPWINDOW);

    const hwnd = win.CreateWindowExW(
        win.WS_EX_APPWINDOW,
        WND_CLASS_NAME.ptr,
        WND_TITLE.ptr,
        win.WS_OVERLAPPEDWINDOW,
        win.CW_USEDEFAULT,
        win.CW_USEDEFAULT,
        wr.right - wr.left,
        wr.bottom - wr.top,
        null,
        null,
        hInstance,
        app,
    ) orelse {
        app.cleanupResources();
        return 1;
    };

    _ = win.ShowWindow(hwnd, if (nCmdShow == 0) win.SW_SHOW else nCmdShow);
    _ = win.UpdateWindow(hwnd);

    var message: win.MSG = undefined;
    while (win.GetMessageW(&message, null, 0, 0) > 0) {
        _ = win.TranslateMessage(&message);
        _ = win.DispatchMessageW(&message);
    }
    return @intCast(message.wParam);
}
