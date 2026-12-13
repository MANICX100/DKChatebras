const std = @import("std");
const win = @import("win32.zig");
const str = @import("str.zig");
const json = @import("json.zig");
const md = @import("markdown.zig");
const store = @import("store.zig");
const secret = @import("secret.zig");

test "only system mode follows app color changes" {
    const Mode = @import("theme.zig").Mode;
    for ([_]bool{ true, false }) |system_light| {
        try std.testing.expect(Mode.light.usesLight(system_light));
        try std.testing.expect(!Mode.dark.usesLight(system_light));
        try std.testing.expectEqual(system_light, Mode.system.usesLight(system_light));
    }
}

fn findOffset(haystack: []const u8, needle: []const u8) !usize {
    return std.mem.indexOf(u8, haystack, needle) orelse error.NeedleNotFound;
}

test "basic markdown parsing and span flags" {
    const alloc = std.testing.allocator;
    const input =
        "# Heading\n\n" ++
        "**bold** and *italic* with `code` and [link](https://example.com).\n\n" ++
        "- item\n\n" ++
        "```c\n" ++
        "int x = 1;\n" ++
        "```";
    const expected =
        "Heading\n\n" ++
        "bold and italic with code and link.\n\n" ++
        "\xE2\x80\xA2 item\n\n" ++
        "int x = 1;";

    const doc = try md.parse(alloc, input);
    defer doc.deinit(alloc);

    try std.testing.expectEqualStrings(expected, doc.text);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "Heading")) & md.SPAN_H1) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "bold")) & md.SPAN_STRONG) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "italic")) & md.SPAN_EMPHASIS) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "code")) & md.SPAN_CODE) != 0);

    const link_off = try findOffset(doc.text, "link");
    try std.testing.expect((doc.flagsAt(link_off) & md.SPAN_LINK) != 0);
    const url = doc.linkAt(link_off) orelse return error.MissingLinkUrl;
    try std.testing.expectEqualStrings("https://example.com", url);

    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "\xE2\x80\xA2 item")) & md.SPAN_LIST) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "int x")) & md.SPAN_CODE_BLOCK) != 0);
}

test "GFM table and HTML breaks" {
    const alloc = std.testing.allocator;
    const input =
        "| # | Category | Details |\n" ++
        "|---|----------|---------|\n" ++
        "| 1 | Varieties | \xE2\x80\xA2 Navel <br>\xE2\x80\xA2 Valencia |\n" ++
        "| 2 | Nutrients | **Vitamin C**<br/>Fiber<br />Potassium |";
    const expected =
        "#  \xE2\x94\x82  Category  \xE2\x94\x82  Details\n" ++
        "1  \xE2\x94\x82  Varieties  \xE2\x94\x82  \xE2\x80\xA2 Navel \n\xE2\x80\xA2 Valencia\n" ++
        "2  \xE2\x94\x82  Nutrients  \xE2\x94\x82  Vitamin C\nFiber\nPotassium";

    const doc = try md.parse(alloc, input);
    defer doc.deinit(alloc);

    try std.testing.expectEqualStrings(expected, doc.text);
    try std.testing.expect(std.mem.indexOf(u8, doc.text, "<br") == null);
    try std.testing.expect(std.mem.indexOfScalar(u8, doc.text, '|') == null);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "Category")) & md.SPAN_TABLE_HEADER) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "Varieties")) & md.SPAN_TABLE) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "Varieties")) & md.SPAN_TABLE_HEADER) == 0);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "Vitamin C")) & md.SPAN_STRONG) != 0);
    try std.testing.expectEqual(@as(usize, 1), doc.blocks.len);
    try std.testing.expectEqual(md.BlockType.table, doc.blocks[0].kind);
    try std.testing.expectEqual(@as(u16, 3), doc.blocks[0].num_rows);
    try std.testing.expectEqual(@as(u16, 3), doc.blocks[0].num_cols);
}

test "LaTeX and emoji regression suite (27 assertions)" {
    const alloc = std.testing.allocator;
    const input =
        "plain first\n\nplain after breaks\n\n**bold only** and normal text\n\n" ++
        "| Name | Value |\n| :--- | ---: |\n| Alpha | **Yes** |\n| Beta | risk one<br>risk two |\n\n" ++
        "Break-even: \\(\\frac{149}{50}=2.98\\) months\n\n" ++
        "\\[ \\underbrace{C_{r}\\times N}_{\\text{total rent}} \\;<\\; \\underbrace{P - R}_{\\text{net loss}} \\]\n\n" ++
        "Path stays: C:\\Users\\Dan and code stays: `a \\times b`\n\n" ++
        "1\xEF\xB8\x8F\xE2\x83\xA3 First keycap and 2\xEF\xB8\x8F\xE2\x83\xA3 second";

    const doc = try md.parse(alloc, input);
    defer doc.deinit(alloc);
    const r = doc.text;

    try std.testing.expect(std.mem.indexOf(u8, r, "**") == null);
    try std.testing.expect(std.mem.indexOfScalar(u8, r, '|') == null);
    try std.testing.expect(std.mem.indexOf(u8, r, ":---") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, "<br") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, "\\frac") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, "\\(") == null and std.mem.indexOf(u8, r, "\\[") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, "149\xE2\x81\x84" ++ "50") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "risk one") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "risk two") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "underbrace") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, "_{") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, ";<;") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, "Cr\xC3\x97 N") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "(total rent)") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "(net loss)") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "C:\\Users\\Dan") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "a \\times b") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "\xEF\xB8\x8F") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, "\xE2\x83\xA3") == null);
    try std.testing.expect(std.mem.indexOf(u8, r, "1. First keycap") != null);
    try std.testing.expect(std.mem.indexOf(u8, r, "2. second") != null);

    try std.testing.expect((doc.flagsAt(try findOffset(r, "bold only")) & md.SPAN_STRONG) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(r, "Name")) & md.SPAN_TABLE_HEADER) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(r, "Yes")) & md.SPAN_STRONG) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(r, "plain after breaks")) & md.SPAN_STRONG) == 0);
    try std.testing.expect((doc.flagsAt(try findOffset(r, "normal text")) & md.SPAN_STRONG) == 0);
    try std.testing.expect((doc.flagsAt(try findOffset(r, "Alpha")) & (md.SPAN_STRONG | md.SPAN_TABLE_HEADER)) == 0);
    try std.testing.expect((doc.flagsAt(try findOffset(r, "risk one")) & (md.SPAN_STRONG | md.SPAN_TABLE_HEADER)) == 0);
}

test "invalid UTF-8 sanitization" {
    const alloc = std.testing.allocator;
    const raw = [_]u8{ 'O', 'K', ' ', 0xFF };
    const doc = try md.parse(alloc, &raw);
    defer doc.deinit(alloc);

    try std.testing.expect(str.utf8Validate(doc.text));
    try std.testing.expect(std.mem.startsWith(u8, doc.text, "OK "));
    try std.testing.expectEqual(@as(usize, 4), str.utf8Strlen(doc.text));
}

test "extra markdown constructs: quotes, strike, lists, Greek" {
    const alloc = std.testing.allocator;
    const input =
        "> quoted *text*\n\n" ++
        "~~struck~~ and foo_bar_baz and \\*escaped\\*\n\n" ++
        "---\n\n" ++
        "1. First\n" ++
        "2. Second\n\n" ++
        "Greek: \\alpha + \\beta \\le \\Omega";
    const doc = try md.parse(alloc, input);
    defer doc.deinit(alloc);

    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "quoted")) & md.SPAN_QUOTE) != 0);
    try std.testing.expect((doc.flagsAt(try findOffset(doc.text, "struck")) & md.SPAN_STRIKE) != 0);
    try std.testing.expect(std.mem.indexOf(u8, doc.text, "foo_bar_baz") != null);
    try std.testing.expect(std.mem.indexOf(u8, doc.text, "*escaped*") != null);
    try std.testing.expect(std.mem.indexOf(u8, doc.text, "1. First") != null);
    try std.testing.expect(std.mem.indexOf(u8, doc.text, "2. Second") != null);
    try std.testing.expect(std.mem.indexOf(u8, doc.text, "\xCE\xB1 + \xCE\xB2 \xE2\x89\xA4 \xCE\xA9") != null);
}

test "JSON parse and write roundtrip with UTF-16 surrogates" {
    const alloc = std.testing.allocator;
    const sample = "{\"id\":\"abc\",\"count\":42,\"ok\":true,\"text\":\"hello\\n\\u00d7\\uD83D\\uDE00\",\"arr\":[1,null,false]}";
    const j = (try json.parse(alloc, sample)) orelse return error.JsonParseFailed;
    defer j.deinit(alloc);

    try std.testing.expect(j.* == .object);
    try std.testing.expectEqualStrings("abc", j.getStr("id", ""));
    try std.testing.expectEqual(@as(i64, 42), j.getInt("count", 0));
    try std.testing.expect(std.mem.indexOf(u8, j.getStr("text", ""), "\xC3\x97\xF0\x9F\x98\x80") != null);

    var out = str.Str.initCap(alloc, 128);
    defer out.deinit(alloc);
    try json.write(alloc, j, &out, false);

    const j2 = (try json.parse(alloc, out.slice())) orelse return error.JsonReParseFailed;
    defer j2.deinit(alloc);
    try std.testing.expectEqualStrings("abc", j2.getStr("id", ""));
}

extern "kernel32" fn SetEnvironmentVariableW(lpName: win.LPCWSTR, lpValue: ?win.LPCWSTR) callconv(.winapi) win.BOOL;

test "store sync, async flush, delete, and DPAPI secret roundtrip" {
    const alloc = std.testing.allocator;

    var tmp_w: [512]u16 = undefined;
    const tlen = win.GetTempPathW(tmp_w.len, &tmp_w);
    try std.testing.expect(tlen > 0);
    const tmp_utf8 = try str.utf16ToUtf8Alloc(alloc, tmp_w[0..tlen]);
    defer alloc.free(tmp_utf8);

    const test_dir = try std.fmt.allocPrint(alloc, "{s}dk-store-test-{d}-{d}", .{
        tmp_utf8,
        win.GetCurrentProcessId(),
        win.nowMs(),
    });
    defer alloc.free(test_dir);
    const wdir = try str.utf8ToUtf16AllocZ(alloc, test_dir);
    defer alloc.free(wdir);

    const env_name = std.unicode.utf8ToUtf16LeStringLiteral("DKCHATEBRAS_DATA_DIR");
    try std.testing.expect(SetEnvironmentVariableW(env_name, wdir.ptr) != 0);
    defer _ = SetEnvironmentVariableW(env_name, null);

    // Clear CEREBRAS_API_KEY env if set during DPAPI test
    const key_env = std.unicode.utf8ToUtf16LeStringLiteral("CEREBRAS_API_KEY");
    _ = SetEnvironmentVariableW(key_env, null);

    var st: store.Store = .{ .alloc = alloc };
    st.init(alloc);
    defer st.shutdown();

    const c = try store.Chat.createNew(alloc, "gpt-oss-120b");
    defer c.deinit(alloc);
    try std.testing.expect(c.id.len == 36);
    try c.setTitle(alloc, "Test Conversation");
    try c.appendMessage(alloc, "user", "Hello world");
    try c.appendMessage(alloc, "assistant", "**Hi** there!");

    try std.testing.expect(st.saveChatSync(c));

    var list: store.MetaList = .{};
    defer list.deinit(alloc);
    try std.testing.expect(st.loadIndex(&list));
    try std.testing.expectEqual(@as(usize, 1), list.items.items.len);
    try std.testing.expectEqualStrings(c.id, list.items.items[0].id);
    try std.testing.expectEqualStrings("Test Conversation", list.items.items[0].title);

    const loaded = st.loadChat(c.id) orelse return error.LoadChatFailed;
    defer loaded.deinit(alloc);
    try std.testing.expectEqual(@as(usize, 2), loaded.messages.items.len);
    try std.testing.expectEqualStrings("**Hi** there!", loaded.messages.items[1].content);

    // Async save + clean shutdown flush
    try loaded.appendMessage(alloc, "user", "Follow up");
    st.saveChatAsync(loaded);
    st.shutdown();

    st.init(alloc);
    const reloaded = st.loadChat(c.id) orelse return error.ReloadChatFailed;
    defer reloaded.deinit(alloc);
    try std.testing.expectEqual(@as(usize, 3), reloaded.messages.items.len);
    try std.testing.expectEqualStrings("Follow up", reloaded.messages.items[2].content);

    try std.testing.expect(st.deleteChat(c.id));
    try std.testing.expect(st.loadIndex(&list));
    try std.testing.expectEqual(@as(usize, 0), list.items.items.len);

    // DPAPI secret roundtrip
    try std.testing.expect(secret.save(alloc, "csk-test-1234567890"));
    const fetched = secret.lookup(alloc) orelse return error.SecretLookupFailed;
    defer secret.freeKey(alloc, fetched);
    try std.testing.expectEqualStrings("csk-test-1234567890", fetched);
    try std.testing.expect(secret.clear(alloc));
    try std.testing.expect(secret.lookup(alloc) == null);

    // Cleanup temp directory files
    const idx_path = try std.fmt.allocPrint(alloc, "{s}\\chats\\index.json", .{test_dir});
    defer alloc.free(idx_path);
    const widx = try str.utf8ToUtf16AllocZ(alloc, idx_path);
    defer alloc.free(widx);
    _ = win.DeleteFileW(widx.ptr);

    const chats_dir = try std.fmt.allocPrint(alloc, "{s}\\chats", .{test_dir});
    defer alloc.free(chats_dir);
    const wchats = try str.utf8ToUtf16AllocZ(alloc, chats_dir);
    defer alloc.free(wchats);
    _ = win.RemoveDirectoryW(wchats.ptr);
    _ = win.RemoveDirectoryW(wdir.ptr);
}
