const std = @import("std");
const str = @import("str.zig");
const md = @import("markdown.zig");

const jsize = i32;
const jbyte = i8;
const jclass = ?*anyopaque;
const jbyteArray = ?*anyopaque;
const JNIEnv = *const [*]const ?*const anyopaque;

const FnGetArrayLength = *const fn (JNIEnv, jbyteArray) callconv(.c) jsize;
const FnNewByteArray = *const fn (JNIEnv, jsize) callconv(.c) jbyteArray;
const FnGetByteArrayRegion = *const fn (JNIEnv, jbyteArray, jsize, jsize, [*]jbyte) callconv(.c) void;
const FnSetByteArrayRegion = *const fn (JNIEnv, jbyteArray, jsize, jsize, [*]const jbyte) callconv(.c) void;

inline fn jniGetArrayLength(env: JNIEnv, arr: jbyteArray) jsize {
    const f: FnGetArrayLength = @ptrCast(@alignCast(env.*[171].?));
    return f(env, arr);
}

inline fn jniNewByteArray(env: JNIEnv, len: jsize) jbyteArray {
    const f: FnNewByteArray = @ptrCast(@alignCast(env.*[176].?));
    return f(env, len);
}

inline fn jniGetByteArrayRegion(env: JNIEnv, arr: jbyteArray, start: jsize, len: jsize, buf: [*]jbyte) void {
    const f: FnGetByteArrayRegion = @ptrCast(@alignCast(env.*[200].?));
    f(env, arr, start, len, buf);
}

inline fn jniSetByteArrayRegion(env: JNIEnv, arr: jbyteArray, start: jsize, len: jsize, buf: [*]const jbyte) void {
    const f: FnSetByteArrayRegion = @ptrCast(@alignCast(env.*[208].?));
    f(env, arr, start, len, buf);
}

inline fn writeU32Le(dst: [*]u8, v: u32) void {
    std.mem.writeInt(u32, dst[0..4], v, .little);
}

/// Serializes a parsed Doc into a compact little-endian binary blob whose
/// span/block/cell offsets are pre-mapped to UTF-16 code unit indices for
/// zero-overhead Android SpannableStringBuilder rendering.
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

    // Build UTF-8 byte offset -> UTF-16 code unit offset table in one pass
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

const linux = std.os.linux;

/// Minimal zero-dependency Linux mmap/munmap allocator aligned to 16 KiB
/// (valid on both 4 KiB and 16 KiB Android kernels, zero libc/getauxval symbols).
const MmapAllocator = struct {
    const GRANULE: usize = 16384;
    const vtable: std.mem.Allocator.VTable = .{
        .alloc = allocFn,
        .resize = resizeFn,
        .remap = remapFn,
        .free = freeFn,
    };

    fn allocator() std.mem.Allocator {
        return .{ .ptr = undefined, .vtable = &vtable };
    }

    fn allocFn(_: *anyopaque, len: usize, _: std.mem.Alignment, _: usize) ?[*]u8 {
        if (len == 0) return null;
        const n = std.mem.alignForward(usize, len, GRANULE);
        const rc = linux.mmap(
            null,
            n,
            .{ .READ = true, .WRITE = true },
            .{ .TYPE = .PRIVATE, .ANONYMOUS = true },
            -1,
            0,
        );
        if (linux.errno(rc) != .SUCCESS) return null;
        return @ptrFromInt(rc);
    }

    fn resizeFn(_: *anyopaque, memory: []u8, _: std.mem.Alignment, new_len: usize, _: usize) bool {
        const cur_aligned = std.mem.alignForward(usize, memory.len, GRANULE);
        const new_aligned = std.mem.alignForward(usize, new_len, GRANULE);
        return new_aligned <= cur_aligned;
    }

    fn remapFn(_: *anyopaque, _: []u8, _: std.mem.Alignment, _: usize, _: usize) ?[*]u8 {
        return null;
    }

    fn freeFn(_: *anyopaque, memory: []u8, _: std.mem.Alignment, _: usize) void {
        if (memory.len == 0) return;
        const n = std.mem.alignForward(usize, memory.len, GRANULE);
        _ = linux.munmap(@alignCast(memory.ptr), n);
    }
};

export fn Java_ai_cerebras_dkchatebras_NativeMarkdown_parse(
    env: JNIEnv,
    _: jclass,
    input_arr: jbyteArray,
) callconv(.c) jbyteArray {
    if (input_arr == null) return null;
    const len_raw = jniGetArrayLength(env, input_arr);
    if (len_raw < 0) return null;
    const len: usize = @intCast(len_raw);

    var stack_fb = std.heap.stackFallback(64 * 1024, MmapAllocator.allocator());
    var arena = std.heap.ArenaAllocator.init(stack_fb.get());
    defer arena.deinit();
    const alloc = arena.allocator();

    const in_buf = alloc.alloc(u8, len) catch return null;
    if (len > 0) {
        jniGetByteArrayRegion(env, input_arr, 0, len_raw, @ptrCast(in_buf.ptr));
    }

    const wire = parseToWire(alloc, in_buf) catch return null;
    if (wire.len > @as(usize, @intCast(std.math.maxInt(jsize)))) return null;
    const out_len: jsize = @intCast(wire.len);
    const out_arr = jniNewByteArray(env, out_len) orelse return null;
    if (wire.len > 0) {
        jniSetByteArrayRegion(env, out_arr, 0, out_len, @ptrCast(wire.ptr));
    }
    return out_arr;
}

export fn Java_ai_cerebras_dkchatebras_NativeMarkdown_filterStream(
    env: JNIEnv,
    _: jclass,
    input_arr: jbyteArray,
) callconv(.c) jbyteArray {
    if (input_arr == null) return null;
    const len_raw = jniGetArrayLength(env, input_arr);
    if (len_raw < 0) return null;
    const len: usize = @intCast(len_raw);

    var stack_fb = std.heap.stackFallback(16 * 1024, MmapAllocator.allocator());
    var arena = std.heap.ArenaAllocator.init(stack_fb.get());
    defer arena.deinit();
    const alloc = arena.allocator();

    const in_buf = alloc.alloc(u8, len) catch return null;
    if (len > 0) {
        jniGetByteArrayRegion(env, input_arr, 0, len_raw, @ptrCast(in_buf.ptr));
    }

    var filtered = str.Str.initCap(alloc, len);
    str.utf8FilterProblemGlyphs(alloc, &filtered, in_buf) catch return null;
    const slice = filtered.slice();
    if (slice.len > @as(usize, @intCast(std.math.maxInt(jsize)))) return null;
    const out_len: jsize = @intCast(slice.len);
    const out_arr = jniNewByteArray(env, out_len) orelse return null;
    if (slice.len > 0) {
        jniSetByteArrayRegion(env, out_arr, 0, out_len, @ptrCast(slice.ptr));
    }
    return out_arr;
}
