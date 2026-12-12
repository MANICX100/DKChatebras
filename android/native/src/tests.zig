const std = @import("std");
const md = @import("markdown.zig");
const jni = @import("jni.zig");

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

test "parseToWire encodes header, text, tables, latex, and UTF-16 offsets without leaks" {
    const alloc = std.testing.allocator;
    const wire = try jni.parseToWire(alloc, SAMPLE_DOC);
    defer alloc.free(wire);

    try std.testing.expect(wire.len > 20);
    const text_len = std.mem.readInt(u32, wire[0..4], .little);
    const urls_len = std.mem.readInt(u32, wire[4..8], .little);
    const span_count = std.mem.readInt(u32, wire[8..12], .little);
    const block_count = std.mem.readInt(u32, wire[12..16], .little);
    const cell_count = std.mem.readInt(u32, wire[16..20], .little);

    try std.testing.expect(text_len > 100);
    try std.testing.expect(urls_len > 10);
    try std.testing.expect(span_count > 10);
    try std.testing.expect(block_count > 10);
    try std.testing.expectEqual(@as(u32, 12), cell_count); // 3 rows x 4 cols

    const expected_len = 20 + text_len + urls_len + span_count * 20 + block_count * 32 + cell_count * 8;
    try std.testing.expectEqual(@as(usize, expected_len), wire.len);

    const text = wire[20 .. 20 + text_len];
    try std.testing.expect(std.mem.indexOf(u8, text, "149⁄50 = 2.98") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "α + β ≤ Ω") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "In-place\nCache-friendly") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "C:\\Users\\Dan") != null);
}

test "UTF-16 offset mapping handles multi-byte symbols and surrogate pairs" {
    const alloc = std.testing.allocator;
    const input = "α **🚀** β";
    const wire = try jni.parseToWire(alloc, input);
    defer alloc.free(wire);

    const text_len = std.mem.readInt(u32, wire[0..4], .little);
    const urls_len = std.mem.readInt(u32, wire[4..8], .little);
    const span_count = std.mem.readInt(u32, wire[8..12], .little);
    try std.testing.expectEqual(@as(u32, 1), span_count);

    const sp_off: usize = 20 + text_len + urls_len;
    const u16_start = std.mem.readInt(u32, wire[sp_off..][0..4], .little);
    const u16_end = std.mem.readInt(u32, wire[sp_off + 4 ..][0..4], .little);
    const flags = std.mem.readInt(u32, wire[sp_off + 8 ..][0..4], .little);

    // "α " = 2 UTF-16 code units; "🚀" = 2 UTF-16 code units (surrogate pair) -> [2, 4)
    try std.testing.expectEqual(@as(u32, 2), u16_start);
    try std.testing.expectEqual(@as(u32, 4), u16_end);
    try std.testing.expectEqual(md.SPAN_STRONG, flags);
}
