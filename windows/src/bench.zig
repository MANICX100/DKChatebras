const std = @import("std");
const win = @import("win32.zig");
const md = @import("markdown.zig");
const gfx = @import("gfx.zig");
const layout = @import("layout.zig");

const SAMPLE_DOC =
    \\# Native Markdown Benchmark
    \\
    \\**DKChatebras** renders *nested **bold italic***, ~~strikethrough~~, `inline_code()`, and [clickable links](https://cerebras.ai/).
    \\
    \\> Blockquotes render with a coral accent bar and italic styling.
    \\
    \\- Unordered item with **bold** text
    \\- Second item with keycap 1️⃣ and 2️⃣
    \\1. Ordered item one
    \\2. Ordered item two
    \\
    \\| Algorithm | Time (Avg) | Space | Notes |
    \\| --- | --- | --- | --- |
    \\| **Quicksort** | O(n log n) | O(log n) | In-place<br>Cache-friendly |
    \\| **Mergesort** | O(n log n) | O(n) | Stable<br/>Predictable |
    \\
    \\Break-even: \(\frac{149}{50} = 2.98\) months, with \[\underbrace{C_{r}\times N}_{\text{total rent}} \;<\; \underbrace{P - R}_{\text{net loss}}\] and \(\alpha + \beta \le \Omega\).
    \\
    \\```zig
    \\pub fn fastAdd(a: u64, b: u64) u64 {
    \\    return a +% b;
    \\}
    \\```
    \\
    \\---
    \\
    \\Windows path stays intact: C:\Users\Dan and code `a \times b`.
;

pub fn main() !void {
    var heap = win.HeapAllocator.init();
    const alloc = heap.allocator();

    var freq: i64 = 1;
    _ = win.QueryPerformanceFrequency(&freq);

    const iters: usize = 2000;

    // 1. Markdown parse only
    var t0: i64 = 0;
    var t1: i64 = 0;
    _ = win.QueryPerformanceCounter(&t0);
    var total_blocks: usize = 0;
    for (0..iters) |_| {
        const doc = try md.parse(alloc, SAMPLE_DOC);
        total_blocks +%= doc.blocks.len;
        doc.deinit(alloc);
    }
    _ = win.QueryPerformanceCounter(&t1);
    const parse_sec = @as(f64, @floatFromInt(t1 - t0)) / @as(f64, @floatFromInt(freq));
    const parse_us = (parse_sec * 1_000_000.0) / @as(f64, @floatFromInt(iters));
    const parse_mb_s = (@as(f64, @floatFromInt(SAMPLE_DOC.len * iters)) / (1024.0 * 1024.0)) / parse_sec;

    // 2. Markdown parse + full wrap/table layout
    const g = try gfx.Gfx.create(alloc, 820, 600);
    defer g.destroy();
    var lay: layout.MsgLayout = .{};
    defer lay.deinit(alloc);

    // Warm glyph cache once (steady-state like Linux benchmark)
    {
        const warm = try md.parse(alloc, SAMPLE_DOC);
        layout.build(alloc, &lay, g, warm, "", 760, 96);
        warm.deinit(alloc);
    }

    _ = win.QueryPerformanceCounter(&t0);
    var total_lines: usize = 0;
    for (0..iters) |_| {
        const doc = try md.parse(alloc, SAMPLE_DOC);
        layout.build(alloc, &lay, g, doc, "", 760, 96);
        total_lines +%= lay.lines.items.len;
        doc.deinit(alloc);
    }
    _ = win.QueryPerformanceCounter(&t1);
    const full_sec = @as(f64, @floatFromInt(t1 - t0)) / @as(f64, @floatFromInt(freq));
    const full_us = (full_sec * 1_000_000.0) / @as(f64, @floatFromInt(iters));
    const full_mb_s = (@as(f64, @floatFromInt(SAMPLE_DOC.len * iters)) / (1024.0 * 1024.0)) / full_sec;

    var buf: [512]u8 = undefined;
    const msg = try std.fmt.bufPrint(
        &buf,
        "Doc size: {d} bytes | Iters: {d} (blocks={d}, lines={d})\n" ++
            "Markdown parse only:       {d:.2} us/iter ({d:.1} MB/s)\n" ++
            "Markdown parse + layout:   {d:.2} us/iter ({d:.1} MB/s)\n",
        .{ SAMPLE_DOC.len, iters, total_blocks, total_lines, parse_us, parse_mb_s, full_us, full_mb_s },
    );
    _ = std.fs.File.stdout().writeAll(msg) catch {};
}
