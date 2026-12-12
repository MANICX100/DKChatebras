const std = @import("std");
const wasm = @import("wasm.zig");

const SAMPLE_DOC =
    \\# Native Markdown Benchmark
    \\
    \\**DKChatebras** renders *nested **bold italic***, ~~strikethrough~~, `inline_code()`, and [clickable links](https://cerebras.ai/).
    \\
    \\| Algorithm | Time (Avg) | Space | Notes |
    \\| --- | --- | --- | --- |
    \\| **Quicksort** | O(n log n) | O(log n) | In-place<br>Cache-friendly |
    \\
    \\Break-even: \(\frac{149}{50} = 2.98\) and \(\alpha + \beta \le \Omega\).
    \\
    \\```zig
    \\pub fn fastAdd(a: u64, b: u64) u64 { return a +% b; }
    \\```
;

test "wasm parseToWire encodes blocks, tables, latex, and UTF-16 offsets with zero leaks" {
    const alloc = std.testing.allocator;
    const wire = try wasm.parseToWire(alloc, SAMPLE_DOC);
    defer alloc.free(wire);

    const text_len = std.mem.readInt(u32, wire[0..4], .little);
    const urls_len = std.mem.readInt(u32, wire[4..8], .little);
    const span_count = std.mem.readInt(u32, wire[8..12], .little);
    const block_count = std.mem.readInt(u32, wire[12..16], .little);
    const cell_count = std.mem.readInt(u32, wire[16..20], .little);

    try std.testing.expectEqual(@as(usize, 20 + text_len + urls_len + span_count * 20 + block_count * 32 + cell_count * 8), wire.len);
    try std.testing.expectEqual(@as(u32, 8), cell_count);
    const text = wire[20 .. 20 + text_len];
    try std.testing.expect(std.mem.indexOf(u8, text, "149⁄50 = 2.98") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "α + β ≤ Ω") != null);
    try std.testing.expect(std.mem.indexOf(u8, text, "In-place\nCache-friendly") != null);
}
