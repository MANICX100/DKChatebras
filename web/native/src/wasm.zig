const std = @import("std");
const builtin = @import("builtin");
const str = @import("str.zig");
const md = @import("markdown.zig");

const WASM_BACKING = if (builtin.cpu.arch.isWasm()) std.heap.wasm_allocator else std.heap.page_allocator;

var g_arena: std.heap.ArenaAllocator = std.heap.ArenaAllocator.init(WASM_BACKING);
var g_in_buf: []u8 = &.{};
var g_out_len: usize = 0;

inline fn writeU32Le(dst: [*]u8, v: u32) void {
    std.mem.writeInt(u32, dst[0..4], v, .little);
}

/// Serializes a parsed Doc into a compact little-endian binary blob whose
/// span/block/cell offsets are pre-mapped to UTF-16 code unit indices so JS
/// String.slice(start, end) works directly with zero offset conversion.
///
/// Format:
///   Header (20 bytes):
///     [0..4]   u32 text_len (UTF-8 bytes)
///     [4..8]   u32 urls_len (UTF-8 bytes)
///     [8..12]  u32 span_count
///     [12..16] u32 block_count
///     [16..20] u32 cell_count
///   Body:
///     text[text_len]
///     urls[urls_len]
///     spans[span_count]:   5 x u32 = 20B (u16_start, u16_end, flags, url_off, url_len)
///     blocks[block_count]: 8 x u32 = 32B (kind, u16_start, u16_end, level, lang_off, lang_len, cell_start, rows | (cols << 16))
///     cells[cell_count]:   2 x u32 =  8B (u16_start, u16_end)
pub fn parseToWire(alloc: std.mem.Allocator, input: []const u8) ![]u8 {
    const doc = try md.parse(alloc, input);
    defer doc.deinit(alloc);

    const b2u16 = try alloc.alloc(u32, doc.text.len + 1);
    defer alloc.free(b2u16);
    {
        var pos: usize = 0;
        var u16_pos: u32 = 0;
        while (pos < doc.text.len) {
            const d = str.utf8Decode(doc.text[pos..]);
            const step_u16: u32 = if (d.cp > 0xFFFF) 2 else 1;
            const end_b = @min(doc.text.len, pos + d.len);
            var k = pos;
            while (k < end_b) : (k += 1) {
                b2u16[k] = u16_pos;
            }
            u16_pos += step_u16;
            pos = end_b;
        }
        b2u16[doc.text.len] = u16_pos;
    }

    const total_size: usize =
        20 +
        doc.text.len +
        doc.urls.len +
        doc.spans.len * 20 +
        doc.blocks.len * 32 +
        doc.cells.len * 8;

    const out = try alloc.alloc(u8, total_size);
    errdefer alloc.free(out);

    var off: usize = 0;
    writeU32Le(out.ptr + off, @intCast(doc.text.len));
    off += 4;
    writeU32Le(out.ptr + off, @intCast(doc.urls.len));
    off += 4;
    writeU32Le(out.ptr + off, @intCast(doc.spans.len));
    off += 4;
    writeU32Le(out.ptr + off, @intCast(doc.blocks.len));
    off += 4;
    writeU32Le(out.ptr + off, @intCast(doc.cells.len));
    off += 4;

    if (doc.text.len > 0) {
        @memcpy(out[off .. off + doc.text.len], doc.text);
        off += doc.text.len;
    }
    if (doc.urls.len > 0) {
        @memcpy(out[off .. off + doc.urls.len], doc.urls);
        off += doc.urls.len;
    }

    for (doc.spans) |sp| {
        const s_idx = @min(@as(usize, sp.start), doc.text.len);
        const e_idx = @min(@as(usize, sp.end), doc.text.len);
        writeU32Le(out.ptr + off, b2u16[s_idx]);
        writeU32Le(out.ptr + off + 4, b2u16[e_idx]);
        writeU32Le(out.ptr + off + 8, sp.flags);
        writeU32Le(out.ptr + off + 12, sp.url_off);
        writeU32Le(out.ptr + off + 16, sp.url_len);
        off += 20;
    }

    for (doc.blocks) |blk| {
        const s_idx = @min(@as(usize, blk.start), doc.text.len);
        const e_idx = @min(@as(usize, blk.end), doc.text.len);
        const rc: u32 = @as(u32, blk.num_rows) | (@as(u32, blk.num_cols) << 16);
        writeU32Le(out.ptr + off, @intFromEnum(blk.kind));
        writeU32Le(out.ptr + off + 4, b2u16[s_idx]);
        writeU32Le(out.ptr + off + 8, b2u16[e_idx]);
        writeU32Le(out.ptr + off + 12, blk.level);
        writeU32Le(out.ptr + off + 16, blk.lang_off);
        writeU32Le(out.ptr + off + 20, blk.lang_len);
        writeU32Le(out.ptr + off + 24, blk.cell_start);
        writeU32Le(out.ptr + off + 28, rc);
        off += 32;
    }

    for (doc.cells) |cell| {
        const s_idx = @min(@as(usize, cell.start), doc.text.len);
        const e_idx = @min(@as(usize, cell.end), doc.text.len);
        writeU32Le(out.ptr + off, b2u16[s_idx]);
        writeU32Le(out.ptr + off + 4, b2u16[e_idx]);
        off += 8;
    }

    return out;
}

export fn dk_alloc(len: usize) usize {
    if (len == 0) return 0;
    if (g_in_buf.len < len) {
        if (g_in_buf.len > 0) WASM_BACKING.free(g_in_buf);
        const cap = @max(len, 4096);
        g_in_buf = WASM_BACKING.alloc(u8, cap) catch {
            g_in_buf = &.{};
            return 0;
        };
    }
    return @intFromPtr(g_in_buf.ptr);
}

export fn dk_parse(ptr: usize, len: usize) usize {
    g_out_len = 0;
    _ = g_arena.reset(.{ .retain_with_limit = 128 * 1024 });
    const alloc = g_arena.allocator();
    const input: []const u8 = if (len == 0 or ptr == 0) &.{} else @as([*]const u8, @ptrFromInt(ptr))[0..len];
    const wire = parseToWire(alloc, input) catch return 0;
    g_out_len = wire.len;
    return @intFromPtr(wire.ptr);
}

export fn dk_filter_stream(ptr: usize, len: usize) usize {
    g_out_len = 0;
    _ = g_arena.reset(.{ .retain_with_limit = 128 * 1024 });
    const alloc = g_arena.allocator();
    const input: []const u8 = if (len == 0 or ptr == 0) &.{} else @as([*]const u8, @ptrFromInt(ptr))[0..len];
    var out = str.Str.initCap(alloc, len);
    str.utf8FilterProblemGlyphs(alloc, &out, input) catch return 0;
    const s = out.slice();
    g_out_len = s.len;
    return if (s.len == 0) 0 else @intFromPtr(s.ptr);
}

export fn dk_out_len() usize {
    return g_out_len;
}

export fn dk_reset() void {
    g_out_len = 0;
    _ = g_arena.reset(.{ .retain_with_limit = 64 * 1024 });
    if (g_in_buf.len > 64 * 1024) {
        WASM_BACKING.free(g_in_buf);
        g_in_buf = &.{};
    }
}
