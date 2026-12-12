const std = @import("std");
const str = @import("str.zig");

pub const SPAN_NONE: u32 = 0;
pub const SPAN_H1: u32 = 1 << 0;
pub const SPAN_H2: u32 = 1 << 1;
pub const SPAN_H3: u32 = 1 << 2;
pub const SPAN_H4: u32 = 1 << 3;
pub const SPAN_H5: u32 = 1 << 4;
pub const SPAN_H6: u32 = 1 << 5;
pub const SPAN_STRONG: u32 = 1 << 6;
pub const SPAN_EMPHASIS: u32 = 1 << 7;
pub const SPAN_STRIKE: u32 = 1 << 8;
pub const SPAN_CODE: u32 = 1 << 9;
pub const SPAN_CODE_BLOCK: u32 = 1 << 10;
pub const SPAN_QUOTE: u32 = 1 << 11;
pub const SPAN_LIST: u32 = 1 << 12;
pub const SPAN_LINK: u32 = 1 << 13;
pub const SPAN_HR: u32 = 1 << 14;
pub const SPAN_TABLE: u32 = 1 << 15;
pub const SPAN_TABLE_HEADER: u32 = 1 << 16;

pub const Span = struct {
    start: u32,
    end: u32,
    flags: u32,
    url_off: u32 = 0,
    url_len: u32 = 0,
};

pub const BlockType = enum {
    paragraph,
    heading,
    code,
    quote,
    list,
    hr,
    table,
    empty,
};

pub const Cell = struct {
    start: u32,
    end: u32,
};

pub const Block = struct {
    kind: BlockType,
    start: u32 = 0,
    end: u32 = 0,
    level: u8 = 0,
    lang_off: u32 = 0,
    lang_len: u32 = 0,
    cell_start: u32 = 0,
    num_rows: u16 = 0,
    num_cols: u16 = 0,
};

pub const Doc = struct {
    text: []u8,
    urls: []u8,
    spans: []Span,
    blocks: []Block,
    cells: []Cell,

    pub fn deinit(self: *Doc, alloc: std.mem.Allocator) void {
        alloc.free(self.text);
        alloc.free(self.urls);
        alloc.free(self.spans);
        alloc.free(self.blocks);
        alloc.free(self.cells);
        alloc.destroy(self);
    }

    pub fn flagsAt(self: *const Doc, byte_offset: usize) u32 {
        var flags: u32 = 0;
        for (self.spans) |sp| {
            if (byte_offset >= sp.start and byte_offset < sp.end) {
                flags |= sp.flags;
            }
        }
        return flags;
    }

    pub fn linkAt(self: *const Doc, byte_offset: usize) ?[]const u8 {
        for (self.spans) |sp| {
            if ((sp.flags & SPAN_LINK) != 0 and byte_offset >= sp.start and byte_offset < sp.end) {
                return self.urls[sp.url_off .. sp.url_off + sp.url_len];
            }
        }
        return null;
    }
};

const Renderer = struct {
    alloc: std.mem.Allocator,
    text: str.Str,
    urls: str.Str,
    spans: std.ArrayListUnmanaged(Span) = .empty,
    blocks: std.ArrayListUnmanaged(Block) = .empty,
    cells: std.ArrayListUnmanaged(Cell) = .empty,
    lines: usize = 0,

    fn deinit(self: *Renderer) void {
        self.text.deinit(self.alloc);
        self.urls.deinit(self.alloc);
        self.spans.deinit(self.alloc);
        self.blocks.deinit(self.alloc);
        self.cells.deinit(self.alloc);
    }

    fn appendText(self: *Renderer, s: []const u8) !void {
        try self.text.append(self.alloc, s);
    }

    fn poolString(self: *Renderer, s: []const u8) !u32 {
        const off: u32 = @intCast(self.urls.len());
        try self.urls.append(self.alloc, s);
        try self.urls.push(self.alloc, 0);
        return off;
    }

    fn addSpan(self: *Renderer, start: u32, end: u32, flags: u32, url_off: u32, url_len: u32) !void {
        if (start >= end) return;
        try self.spans.append(self.alloc, .{
            .start = start,
            .end = end,
            .flags = flags,
            .url_off = url_off,
            .url_len = url_len,
        });
    }

    fn addBlock(self: *Renderer, kind: BlockType, start: u32, end: u32, level: u8) !*Block {
        try self.blocks.append(self.alloc, .{
            .kind = kind,
            .start = start,
            .end = end,
            .level = level,
        });
        return &self.blocks.items[self.blocks.items.len - 1];
    }

    fn addCell(self: *Renderer, start: u32, end: u32) !void {
        try self.cells.append(self.alloc, .{ .start = start, .end = end });
    }

    fn startLine(self: *Renderer) !void {
        if (self.lines > 0) try self.text.push(self.alloc, '\n');
        self.lines += 1;
    }
};

fn prevIsSpace(src: []const u8, pos: usize) bool {
    const prev = str.utf8PrevIndex(src, pos) orelse return false;
    return str.cpIsSpace(str.utf8Decode(src[prev..pos]).cp);
}

fn nextIsSpace(src: []const u8, pos: usize) bool {
    if (pos >= src.len) return true;
    return str.cpIsSpace(str.utf8Decode(src[pos..]).cp);
}

fn prevIsAlnum(src: []const u8, pos: usize) bool {
    const prev = str.utf8PrevIndex(src, pos) orelse return false;
    return str.cpIsAlnum(str.utf8Decode(src[prev..pos]).cp);
}

fn nextIsAlnum(src: []const u8, pos: usize) bool {
    if (pos >= src.len) return false;
    return str.cpIsAlnum(str.utf8Decode(src[pos..]).cp);
}

fn markerRun(src: []const u8, pos: usize, marker: u8) usize {
    var c = pos;
    while (c < src.len and src[c] == marker) : (c += 1) {}
    return c - pos;
}

fn findCodeClose(src: []const u8, start: usize, opener_len: usize) ?usize {
    var pos = start;
    while (pos < src.len) {
        if (src[pos] == '`') {
            const len = markerRun(src, pos, '`');
            if (len == opener_len) return pos;
            pos += len;
        } else {
            pos = str.utf8NextIndex(src, pos);
        }
    }
    return null;
}

fn findEmphasisClose(src: []const u8, start: usize, marker: u8, marker_len: usize) ?usize {
    var pos = start;
    while (pos < src.len) {
        if (src[pos] == '\\' and pos + 1 < src.len) {
            pos += 2;
            continue;
        }
        if (src[pos] == '`') {
            const clen = markerRun(src, pos, '`');
            if (findCodeClose(src, pos + clen, clen)) |cend| {
                pos = cend + clen;
                continue;
            }
        }
        if (src[pos] == marker) {
            const len = markerRun(src, pos, marker);
            const after = pos + len;
            if (len >= marker_len and !prevIsSpace(src, pos)) {
                const close = after - marker_len;
                if (marker != '_' or !(prevIsAlnum(src, pos) and nextIsAlnum(src, after))) {
                    return close;
                }
            }
            pos += len;
            continue;
        }
        pos = str.utf8NextIndex(src, pos);
    }
    return null;
}

fn findLabelClose(src: []const u8, start: usize) ?usize {
    var pos = start;
    var depth: usize = 1;
    while (pos < src.len) {
        if (src[pos] == '\\' and pos + 1 < src.len) {
            pos += 2;
            continue;
        }
        if (src[pos] == '`') {
            const len = markerRun(src, pos, '`');
            if (findCodeClose(src, pos + len, len)) |close| {
                pos = close + len;
                continue;
            }
        }
        if (src[pos] == '[') {
            depth += 1;
        } else if (src[pos] == ']') {
            depth -= 1;
            if (depth == 0) return pos;
        }
        pos = str.utf8NextIndex(src, pos);
    }
    return null;
}

fn findDestinationClose(src: []const u8, start: usize) ?usize {
    var pos = start;
    var depth: usize = 1;
    while (pos < src.len) {
        if (src[pos] == '\\' and pos + 1 < src.len) {
            pos += 2;
            continue;
        }
        if (src[pos] == '(') {
            depth += 1;
        } else if (src[pos] == ')') {
            depth -= 1;
            if (depth == 0) return pos;
        }
        pos = str.utf8NextIndex(src, pos);
    }
    return null;
}

fn renderCodeSpan(r: *Renderer, raw: []const u8) !void {
    const start: u32 = @intCast(r.text.len());
    var slice = raw;
    const trim_spaces = slice.len >= 2 and slice[0] == ' ' and slice[slice.len - 1] == ' ';
    var all_spaces = true;
    for (slice) |c| {
        if (c != ' ') {
            all_spaces = false;
            break;
        }
    }
    if (trim_spaces and !all_spaces) {
        slice = slice[1 .. slice.len - 1];
    }
    try r.appendText(slice);
    try r.addSpan(start, @intCast(r.text.len()), SPAN_CODE, 0, 0);
}

fn htmlBreakLength(s: []const u8) usize {
    if (s.len >= 4 and s[0] == '<') {
        if (s.len >= 6 and str.asciiEqlIgnoreCase(s[0..6], "<br />")) return 6;
        if (s.len >= 5 and str.asciiEqlIgnoreCase(s[0..5], "<br/>")) return 5;
        if (str.asciiEqlIgnoreCase(s[0..4], "<br>")) return 4;
    }
    return 0;
}

fn renderInline(r: *Renderer, src: []const u8, depth: usize) anyerror!void {
    if (depth > 64) {
        try r.appendText(src);
        return;
    }
    var cur: usize = 0;
    while (cur < src.len) {
        const br_len = htmlBreakLength(src[cur..]);
        if (br_len > 0) {
            try r.appendText("\n");
            cur += br_len;
            continue;
        }

        if (src[cur] == '\\' and cur + 1 < src.len and src[cur + 1] < 0x80 and str.asciiIsPunct(src[cur + 1])) {
            try r.appendText(src[cur + 1 .. cur + 2]);
            cur += 2;
            continue;
        }

        if (src[cur] == '`') {
            const len = markerRun(src, cur, '`');
            if (findCodeClose(src, cur + len, len)) |close| {
                try renderCodeSpan(r, src[cur + len .. close]);
                cur = close + len;
                continue;
            }
        }

        if (src[cur] == '[') {
            if (findLabelClose(src, cur + 1)) |label_end| {
                if (label_end + 1 < src.len and src[label_end + 1] == '(') {
                    if (findDestinationClose(src, label_end + 2)) |dest_end| {
                        const start: u32 = @intCast(r.text.len());
                        try renderInline(r, src[cur + 1 .. label_end], depth + 1);
                        const url = std.mem.trim(u8, src[label_end + 2 .. dest_end], " \t");
                        const url_off = try r.poolString(url);
                        try r.addSpan(start, @intCast(r.text.len()), SPAN_LINK, url_off, @intCast(url.len));
                        cur = dest_end + 1;
                        continue;
                    }
                }
            }
        }

        if (src[cur] == '~' and markerRun(src, cur, '~') >= 2 and cur + 2 < src.len and !nextIsSpace(src, cur + 2)) {
            if (findEmphasisClose(src, cur + 2, '~', 2)) |close| {
                const start: u32 = @intCast(r.text.len());
                try renderInline(r, src[cur + 2 .. close], depth + 1);
                try r.addSpan(start, @intCast(r.text.len()), SPAN_STRIKE, 0, 0);
                cur = close + 2;
                continue;
            }
        }

        if (src[cur] == '*' or src[cur] == '_') {
            const marker = src[cur];
            const run = markerRun(src, cur, marker);
            const len: usize = if (run >= 3) 3 else if (run >= 2) 2 else 1;
            const content = cur + len;
            const can_open = content < src.len and !nextIsSpace(src, content) and
                (marker != '_' or !(prevIsAlnum(src, cur) and nextIsAlnum(src, content)));
            if (can_open) {
                if (findEmphasisClose(src, content, marker, len)) |close| {
                    const start: u32 = @intCast(r.text.len());
                    try renderInline(r, src[content..close], depth + 1);
                    var flags: u32 = 0;
                    if (len >= 2) flags |= SPAN_STRONG;
                    if (len == 1 or len == 3) flags |= SPAN_EMPHASIS;
                    try r.addSpan(start, @intCast(r.text.len()), flags, 0, 0);
                    cur = close + len;
                    continue;
                }
            }
        }

        const plain_start = cur;
        cur = str.utf8NextIndex(src, cur);
        while (cur < src.len) {
            const ch = src[cur];
            if (ch == '<' or ch == '\\' or ch == '`' or ch == '[' or ch == '~' or ch == '*' or ch == '_') break;
            if (ch < 0x80) cur += 1 else cur = str.utf8NextIndex(src, cur);
        }
        try r.appendText(src[plain_start..cur]);
    }
}

const FenceInfo = struct {
    marker: u8,
    len: usize,
    rem: []const u8,
};

fn parseFence(line: []const u8) ?FenceInfo {
    var cur: usize = 0;
    var spaces: usize = 0;
    while (cur < line.len and line[cur] == ' ' and spaces < 4) : ({
        cur += 1;
        spaces += 1;
    }) {}
    if (spaces > 3 or cur >= line.len or (line[cur] != '`' and line[cur] != '~')) return null;
    const marker = line[cur];
    const len = markerRun(line, cur, marker);
    if (len < 3) return null;
    return .{ .marker = marker, .len = len, .rem = line[cur + len ..] };
}

fn isClosingFence(line: []const u8, marker: u8, opener_len: usize) bool {
    const f = parseFence(line) orelse return false;
    if (f.marker != marker or f.len < opener_len) return false;
    for (f.rem) |c| {
        if (c != ' ' and c != '\t') return false;
    }
    return true;
}

fn isHorizontalRule(line: []const u8) bool {
    var cur: usize = 0;
    var spaces: usize = 0;
    while (cur < line.len and line[cur] == ' ' and spaces < 4) : ({
        cur += 1;
        spaces += 1;
    }) {}
    if (spaces > 3 or cur >= line.len or (line[cur] != '*' and line[cur] != '-' and line[cur] != '_')) return false;
    const marker = line[cur];
    var count: usize = 0;
    while (cur < line.len) : (cur += 1) {
        if (line[cur] == marker) count += 1 else if (line[cur] != ' ' and line[cur] != '\t') return false;
    }
    return count >= 3;
}

fn stripBlockquotes(line: []const u8, out_depth: *u8) []const u8 {
    var cur: usize = 0;
    var depth: u8 = 0;
    while (cur < line.len) {
        var cand = cur;
        var spaces: usize = 0;
        while (cand < line.len and line[cand] == ' ' and spaces < 4) : ({
            cand += 1;
            spaces += 1;
        }) {}
        if (spaces > 3 or cand >= line.len or line[cand] != '>') break;
        cur = cand + 1;
        if (cur < line.len and (line[cur] == ' ' or line[cur] == '\t')) cur += 1;
        if (depth < 255) depth += 1;
    }
    out_depth.* = depth;
    return line[cur..];
}

const HeadingInfo = struct {
    level: u8,
    content: []const u8,
};

fn parseHeading(line: []const u8) ?HeadingInfo {
    var cur: usize = 0;
    var spaces: usize = 0;
    while (cur < line.len and line[cur] == ' ' and spaces < 4) : ({
        cur += 1;
        spaces += 1;
    }) {}
    if (spaces > 3 or cur >= line.len or line[cur] != '#') return null;
    const level = markerRun(line, cur, '#');
    if (level == 0 or level > 6) return null;
    cur += level;
    if (cur < line.len and line[cur] != ' ' and line[cur] != '\t') return null;
    while (cur < line.len and (line[cur] == ' ' or line[cur] == '\t')) : (cur += 1) {}

    var end = line.len;
    while (end > cur and (line[end - 1] == ' ' or line[end - 1] == '\t')) : (end -= 1) {}

    var hashes = end;
    while (hashes > cur and line[hashes - 1] == '#') : (hashes -= 1) {}
    if (hashes < end and hashes > cur and (line[hashes - 1] == ' ' or line[hashes - 1] == '\t')) {
        end = hashes - 1;
        while (end > cur and (line[end - 1] == ' ' or line[end - 1] == '\t')) : (end -= 1) {}
    }
    return .{ .level = @intCast(level), .content = line[cur..end] };
}

fn parseTableCells(line_in: []const u8, out_cells: *[32][]const u8) ?usize {
    var line = std.mem.trim(u8, line_in, " \t\r");
    if (std.mem.indexOfScalar(u8, line, '|') == null) return null;
    if (line.len > 0 and line[0] == '|') line = line[1..];
    if (line.len > 0 and line[line.len - 1] == '|') line = line[0 .. line.len - 1];

    var n: usize = 0;
    var p: usize = 0;
    while (p <= line.len) {
        const pipe = if (p < line.len) std.mem.indexOfScalarPos(u8, line, p, '|') else null;
        const ce = pipe orelse line.len;
        const cell = std.mem.trim(u8, line[p..ce], " \t");
        if (n < 32) {
            out_cells[n] = cell;
            n += 1;
        }
        if (pipe) |pi| {
            p = pi + 1;
        } else break;
    }
    return if (n > 0) n else null;
}

fn isTableDelimiter(cells: []const []const u8) bool {
    if (cells.len == 0) return false;
    for (cells) |cell| {
        var i: usize = 0;
        var dashes: usize = 0;
        if (i < cell.len and cell[i] == ':') i += 1;
        while (i < cell.len and cell[i] == '-') : ({
            dashes += 1;
            i += 1;
        }) {}
        if (i < cell.len and cell[i] == ':') i += 1;
        if (i != cell.len or dashes < 3) return false;
    }
    return true;
}

fn renderTableRow(r: *Renderer, cells: []const []const u8, target_cols: usize, header: bool) !void {
    try r.startLine();
    const row_start: u32 = @intCast(r.text.len());
    for (0..target_cols) |i| {
        if (i > 0) try r.appendText("  \xE2\x94\x82  "); // "  │  "
        const cstart: u32 = @intCast(r.text.len());
        if (i < cells.len and cells[i].len > 0) {
            try renderInline(r, cells[i], 0);
        }
        const cend: u32 = @intCast(r.text.len());
        try r.addCell(cstart, cend);
    }
    const row_end: u32 = @intCast(r.text.len());
    try r.addSpan(row_start, row_end, SPAN_TABLE | (if (header) SPAN_TABLE_HEADER else 0), 0, 0);
}

const ListItemInfo = struct {
    indent: u8,
    content: []const u8,
    prefix: [24]u8,
    prefix_len: usize,
};

fn parseListItem(line: []const u8) ?ListItemInfo {
    var cur: usize = 0;
    var cols: usize = 0;
    while (cur < line.len and (line[cur] == ' ' or line[cur] == '\t')) : (cur += 1) {
        cols += if (line[cur] == '\t') 4 else 1;
    }
    if (cur + 1 < line.len and (line[cur] == '-' or line[cur] == '*' or line[cur] == '+') and
        (line[cur + 1] == ' ' or line[cur + 1] == '\t'))
    {
        var info: ListItemInfo = .{
            .indent = @intCast(@min(cols, 12)),
            .content = line[cur + 2 ..],
            .prefix = undefined,
            .prefix_len = 4,
        };
        @memcpy(info.prefix[0..4], "\xE2\x80\xA2 "); // "• "
        return info;
    }
    const digits_start = cur;
    while (cur < line.len and str.asciiIsDigit(line[cur]) and cur - digits_start < 9) : (cur += 1) {}
    if (cur > digits_start and cur + 1 < line.len and (line[cur] == '.' or line[cur] == ')') and
        (line[cur + 1] == ' ' or line[cur + 1] == '\t'))
    {
        const dlen = cur - digits_start;
        var info: ListItemInfo = .{
            .indent = @intCast(@min(cols, 12)),
            .content = line[cur + 2 ..],
            .prefix = undefined,
            .prefix_len = dlen + 2,
        };
        @memcpy(info.prefix[0..dlen], line[digits_start..cur]);
        info.prefix[dlen] = line[cur];
        info.prefix[dlen + 1] = ' ';
        return info;
    }
    return null;
}

const LatexEntry = struct { name: []const u8, sym: []const u8 };
const LATEX_TABLE = [_]LatexEntry{
    .{ .name = "times", .sym = "\xC3\x97" },
    .{ .name = "div", .sym = "\xC3\xB7" },
    .{ .name = "cdot", .sym = "\xC2\xB7" },
    .{ .name = "pm", .sym = "\xC2\xB1" },
    .{ .name = "mp", .sym = "\xE2\x88\x93" },
    .{ .name = "approx", .sym = "\xE2\x89\x88" },
    .{ .name = "le", .sym = "\xE2\x89\xA4" },
    .{ .name = "leq", .sym = "\xE2\x89\xA4" },
    .{ .name = "ge", .sym = "\xE2\x89\xA5" },
    .{ .name = "geq", .sym = "\xE2\x89\xA5" },
    .{ .name = "ne", .sym = "\xE2\x89\xA0" },
    .{ .name = "neq", .sym = "\xE2\x89\xA0" },
    .{ .name = "sim", .sym = "~" },
    .{ .name = "propto", .sym = "\xE2\x88\x9D" },
    .{ .name = "infty", .sym = "\xE2\x88\x9E" },
    .{ .name = "to", .sym = "\xE2\x86\x92" },
    .{ .name = "rightarrow", .sym = "\xE2\x86\x92" },
    .{ .name = "leftarrow", .sym = "\xE2\x86\x90" },
    .{ .name = "Rightarrow", .sym = "\xE2\x87\x92" },
    .{ .name = "Leftarrow", .sym = "\xE2\x87\x90" },
    .{ .name = "leftrightarrow", .sym = "\xE2\x86\x94" },
    .{ .name = "sum", .sym = "\xCE\xA3" },
    .{ .name = "prod", .sym = "\xCE\xA0" },
    .{ .name = "int", .sym = "\xE2\x88\xAB" },
    .{ .name = "sqrt", .sym = "\xE2\x88\x9A" },
    .{ .name = "ldots", .sym = "\xE2\x80\xA6" },
    .{ .name = "dots", .sym = "\xE2\x80\xA6" },
    .{ .name = "cdots", .sym = "\xE2\x8B\xAF" },
    .{ .name = "quad", .sym = " " },
    .{ .name = "qquad", .sym = "  " },
    .{ .name = "left", .sym = "" },
    .{ .name = "right", .sym = "" },
    .{ .name = "text", .sym = "" },
    .{ .name = "mathrm", .sym = "" },
    .{ .name = "mathbf", .sym = "" },
    .{ .name = "mathit", .sym = "" },
    .{ .name = "operatorname", .sym = "" },
    .{ .name = "displaystyle", .sym = "" },
    .{ .name = "boxed", .sym = "" },
    .{ .name = "alpha", .sym = "\xCE\xB1" },
    .{ .name = "beta", .sym = "\xCE\xB2" },
    .{ .name = "gamma", .sym = "\xCE\xB3" },
    .{ .name = "delta", .sym = "\xCE\xB4" },
    .{ .name = "epsilon", .sym = "\xCE\xB5" },
    .{ .name = "zeta", .sym = "\xCE\xB6" },
    .{ .name = "eta", .sym = "\xCE\xB7" },
    .{ .name = "theta", .sym = "\xCE\xB8" },
    .{ .name = "lambda", .sym = "\xCE\xBB" },
    .{ .name = "mu", .sym = "\xCE\xBC" },
    .{ .name = "nu", .sym = "\xCE\xBD" },
    .{ .name = "xi", .sym = "\xCE\xBE" },
    .{ .name = "pi", .sym = "\xCF\x80" },
    .{ .name = "rho", .sym = "\xCF\x81" },
    .{ .name = "sigma", .sym = "\xCF\x83" },
    .{ .name = "tau", .sym = "\xCF\x84" },
    .{ .name = "phi", .sym = "\xCF\x86" },
    .{ .name = "chi", .sym = "\xCF\x87" },
    .{ .name = "psi", .sym = "\xCF\x88" },
    .{ .name = "omega", .sym = "\xCF\x89" },
    .{ .name = "Gamma", .sym = "\xCE\x93" },
    .{ .name = "Delta", .sym = "\xCE\x94" },
    .{ .name = "Theta", .sym = "\xCE\x98" },
    .{ .name = "Lambda", .sym = "\xCE\x9B" },
    .{ .name = "Pi", .sym = "\xCE\xA0" },
    .{ .name = "Sigma", .sym = "\xCE\xA3" },
    .{ .name = "Phi", .sym = "\xCE\xA6" },
    .{ .name = "Psi", .sym = "\xCE\xA8" },
    .{ .name = "Omega", .sym = "\xCE\xA9" },
};

fn latexSymbol(name: []const u8) ?[]const u8 {
    if (name.len < 2 or name.len > 14) return null;
    for (LATEX_TABLE) |entry| {
        if (entry.name.len == name.len and std.mem.eql(u8, entry.name, name)) return entry.sym;
    }
    return null;
}

fn matchBrace(text: []const u8, open: usize) ?usize {
    var depth: usize = 0;
    var j = open;
    while (j < text.len) : (j += 1) {
        if (text[j] == '\\') {
            j += 1;
            continue;
        }
        if (text[j] == '{') {
            depth += 1;
        } else if (text[j] == '}') {
            depth -= 1;
            if (depth == 0) return j;
        }
    }
    return null;
}

fn needsMathOrGlyphPass(seg: []const u8) bool {
    for (seg) |c| {
        if (c == '\\' or c == '$' or c == '_' or c == '^' or c >= 0xE2) return true;
    }
    return false;
}

fn stripMathAppend(alloc: std.mem.Allocator, dst: *str.Str, seg: []const u8) !void {
    if (seg.len == 0) return;
    if (!needsMathOrGlyphPass(seg)) {
        try dst.append(alloc, seg);
        return;
    }

    var cur = str.Str.initCap(alloc, seg.len + 16);
    defer cur.deinit(alloc);
    var next_buf = str.Str.initCap(alloc, seg.len + 16);
    defer next_buf.deinit(alloc);
    try str.utf8FilterProblemGlyphs(alloc, &cur, seg);

    for (0..8) |_| {
        const text = cur.slice();
        next_buf.clear();
        var i: usize = 0;
        while (i < text.len) {
            const c = text[i];
            if (c == '\\' and i + 1 < text.len) {
                const nx = text[i + 1];
                if (str.asciiIsAlpha(nx)) {
                    var wend = i + 1;
                    while (wend < text.len and str.asciiIsAlpha(text[wend])) : (wend += 1) {}
                    const name = text[i + 1 .. wend];
                    if (wend < text.len and text[wend] == '{') {
                        if (matchBrace(text, wend)) |close| {
                            const is_frac = std.mem.eql(u8, name, "frac") or
                                std.mem.eql(u8, name, "dfrac") or
                                std.mem.eql(u8, name, "tfrac");
                            if (is_frac and close + 1 < text.len and text[close + 1] == '{') {
                                if (matchBrace(text, close + 1)) |close2| {
                                    try next_buf.append(alloc, text[wend + 1 .. close]);
                                    try next_buf.append(alloc, "\xE2\x81\x84"); // ⁄
                                    try next_buf.append(alloc, text[close + 2 .. close2]);
                                    i = close2 + 1;
                                    continue;
                                }
                            }
                            if (latexSymbol(name)) |sym| {
                                try next_buf.append(alloc, sym);
                            }
                            try next_buf.append(alloc, text[wend + 1 .. close]);
                            i = close + 1;
                            continue;
                        }
                    }
                    if (latexSymbol(name)) |sym| {
                        try next_buf.append(alloc, sym);
                        i = wend;
                        continue;
                    }
                    try next_buf.append(alloc, text[i..wend]);
                    i = wend;
                    continue;
                }
                if (nx == '[' or nx == ']' or nx == '(' or nx == ')') {
                    i += 2;
                    continue;
                }
                if (nx == ';' or nx == ',' or nx == ':' or nx == '!') {
                    try next_buf.push(alloc, ' ');
                    i += 2;
                    continue;
                }
            }
            if ((c == '_' or c == '^') and i + 1 < text.len and text[i + 1] == '{') {
                if (matchBrace(text, i + 1)) |close| {
                    const arg = text[i + 2 .. close];
                    if (arg.len <= 3) {
                        try next_buf.append(alloc, arg);
                    } else {
                        try next_buf.append(alloc, " (");
                        try next_buf.append(alloc, arg);
                        try next_buf.push(alloc, ')');
                    }
                    i = close + 1;
                    continue;
                }
            }
            if (c == '$' and i + 1 < text.len and text[i + 1] == '$') {
                i += 2;
                continue;
            }
            try next_buf.push(alloc, c);
            i += 1;
        }

        if (std.mem.eql(u8, next_buf.slice(), text)) break;
        const tmp = cur;
        cur = next_buf;
        next_buf = tmp;
    }

    if (cur.len() > 0) try dst.append(alloc, cur.slice());
}

fn normalizeMarkdown(alloc: std.mem.Allocator, src: []const u8) ![]u8 {
    var out = str.Str.initCap(alloc, src.len + 32);
    errdefer out.deinit(alloc);

    var fenced = false;
    var p: usize = 0;
    while (p <= src.len) {
        const nl = if (p < src.len) std.mem.indexOfScalarPos(u8, src, p, '\n') else null;
        const line_end = nl orelse src.len;
        const line = src[p..line_end];

        var cur: usize = 0;
        while (cur < line.len and (line[cur] == ' ' or line[cur] == '\t')) : (cur += 1) {}
        const rem = line[cur..];

        if ((rem.len >= 3 and std.mem.startsWith(u8, rem, "```")) or
            (rem.len >= 3 and std.mem.startsWith(u8, rem, "~~~")))
        {
            fenced = !fenced;
            try out.append(alloc, line);
        } else if (fenced or !needsMathOrGlyphPass(line)) {
            try out.append(alloc, line);
        } else {
            var start: usize = 0;
            var in_code = false;
            while (true) {
                const tick = if (start < line.len) std.mem.indexOfScalarPos(u8, line, start, '`') else null;
                const part = if (tick) |t| line[start..t] else line[start..];
                if (in_code) {
                    try out.append(alloc, part);
                } else {
                    try stripMathAppend(alloc, &out, part);
                }
                if (tick) |t| {
                    try out.push(alloc, '`');
                    in_code = !in_code;
                    start = t + 1;
                } else break;
            }
        }

        if (nl) |n| {
            try out.push(alloc, '\n');
            p = n + 1;
        } else break;
    }
    return out.toOwnedSlice(alloc);
}

pub fn parse(alloc: std.mem.Allocator, markdown: []const u8) !*Doc {
    const owned_valid: ?[]u8 = if (str.utf8Validate(markdown)) null else try str.utf8Sanitize(alloc, markdown);
    defer if (owned_valid) |v| alloc.free(v);
    const valid: []const u8 = owned_valid orelse markdown;
    const normalized = try normalizeMarkdown(alloc, valid);
    defer alloc.free(normalized);

    var lines: std.ArrayListUnmanaged([]const u8) = .empty;
    defer lines.deinit(alloc);
    try lines.ensureTotalCapacity(alloc, 32);

    var p: usize = 0;
    while (true) {
        const nl = if (p < normalized.len) std.mem.indexOfScalarPos(u8, normalized, p, '\n') else null;
        const le = nl orelse normalized.len;
        const trimmed_end = if (le > p and normalized[le - 1] == '\r') le - 1 else le;
        try lines.append(alloc, normalized[p..trimmed_end]);
        if (nl) |n| {
            p = n + 1;
        } else break;
    }

    var r: Renderer = .{
        .alloc = alloc,
        .text = str.Str.initCap(alloc, normalized.len + 32),
        .urls = str.Str.initCap(alloc, 64),
    };
    errdefer r.deinit();

    var in_code_block = false;
    var fence_marker: u8 = 0;
    var fence_len: usize = 0;
    var code_block_idx: usize = 0;

    var i: usize = 0;
    while (i < lines.items.len) : (i += 1) {
        const line = lines.items[i];

        if (in_code_block) {
            if (isClosingFence(line, fence_marker, fence_len)) {
                in_code_block = false;
                continue;
            }
            const blk = &r.blocks.items[code_block_idx];
            const first_in_code = (blk.start == 0 and blk.end == 0 and blk.level == 0);
            try r.startLine();
            const start: u32 = @intCast(r.text.len());
            if (first_in_code) {
                blk.start = start;
                blk.level = 1;
            }
            try r.appendText(line);
            const stop: u32 = @intCast(r.text.len());
            r.blocks.items[code_block_idx].end = stop;
            try r.addSpan(start, stop, SPAN_CODE_BLOCK, 0, 0);
            continue;
        }

        // GFM Table detection
        if (i + 1 < lines.items.len) {
            var hdr: [32][]const u8 = undefined;
            var delim: [32][]const u8 = undefined;
            if (parseTableCells(line, &hdr)) |nhdr| {
                if (parseTableCells(lines.items[i + 1], &delim)) |ndelim| {
                    if (nhdr == ndelim and isTableDelimiter(delim[0..ndelim])) {
                        const cell_start: u32 = @intCast(r.cells.items.len);
                        const tbl_text_start: u32 = @intCast(if (r.lines > 0) r.text.len() + 1 else r.text.len());
                        var num_rows: u16 = 1;
                        try renderTableRow(&r, hdr[0..nhdr], nhdr, true);
                        i += 1;

                        while (i + 1 < lines.items.len) {
                            var row: [32][]const u8 = undefined;
                            const nrow = parseTableCells(lines.items[i + 1], &row) orelse break;
                            try renderTableRow(&r, row[0..nrow], nhdr, false);
                            num_rows += 1;
                            i += 1;
                        }
                        const tb = try r.addBlock(.table, tbl_text_start, @intCast(r.text.len()), 0);
                        tb.cell_start = cell_start;
                        tb.num_rows = num_rows;
                        tb.num_cols = @intCast(nhdr);
                        continue;
                    }
                }
            }
        }

        // Fenced code block opener
        if (parseFence(line)) |f| {
            if (f.marker != '`' or std.mem.indexOfScalar(u8, f.rem, '`') == null) {
                in_code_block = true;
                fence_marker = f.marker;
                fence_len = f.len;
                const lang = std.mem.trim(u8, f.rem, " \t");
                const cb = try r.addBlock(.code, 0, 0, 0);
                if (lang.len > 0) {
                    cb.lang_off = try r.poolString(lang);
                    cb.lang_len = @intCast(lang.len);
                }
                code_block_idx = r.blocks.items.len - 1;
                continue;
            }
        }

        try r.startLine();
        const line_start: u32 = @intCast(r.text.len());
        var quote_depth: u8 = 0;
        const content = stripBlockquotes(line, &quote_depth);

        if (parseHeading(content)) |h| {
            try renderInline(&r, h.content, 0);
            const hflags = [6]u32{ SPAN_H1, SPAN_H2, SPAN_H3, SPAN_H4, SPAN_H5, SPAN_H6 };
            try r.addSpan(line_start, @intCast(r.text.len()), hflags[h.level - 1], 0, 0);
            _ = try r.addBlock(if (quote_depth > 0) .quote else .heading, line_start, @intCast(r.text.len()), h.level);
        } else if (isHorizontalRule(content)) {
            try r.appendText("\xE2\x94\x80\xE2\x94\x80\xE2\x94\x80\xE2\x94\x80" ++
                "\xE2\x94\x80\xE2\x94\x80\xE2\x94\x80\xE2\x94\x80" ++
                "\xE2\x94\x80\xE2\x94\x80\xE2\x94\x80\xE2\x94\x80");
            try r.addSpan(line_start, @intCast(r.text.len()), SPAN_HR, 0, 0);
            _ = try r.addBlock(.hr, line_start, @intCast(r.text.len()), 0);
        } else if (parseListItem(content)) |li| {
            for (0..li.indent) |_| try r.text.push(alloc, ' ');
            try r.appendText(li.prefix[0..li.prefix_len]);
            try renderInline(&r, li.content, 0);
            try r.addSpan(line_start, @intCast(r.text.len()), SPAN_LIST, 0, 0);
            _ = try r.addBlock(if (quote_depth > 0) .quote else .list, line_start, @intCast(r.text.len()), li.indent);
        } else if (content.len == 0 and quote_depth == 0) {
            _ = try r.addBlock(.empty, line_start, line_start, 0);
        } else {
            try renderInline(&r, content, 0);
            _ = try r.addBlock(if (quote_depth > 0) .quote else .paragraph, line_start, @intCast(r.text.len()), quote_depth);
        }

        if (quote_depth > 0) {
            try r.addSpan(line_start, @intCast(r.text.len()), SPAN_QUOTE, 0, 0);
        }
    }

    const doc = try alloc.create(Doc);
    errdefer alloc.destroy(doc);
    doc.* = .{
        .text = try r.text.toOwnedSlice(alloc),
        .urls = try r.urls.toOwnedSlice(alloc),
        .spans = try r.spans.toOwnedSlice(alloc),
        .blocks = try r.blocks.toOwnedSlice(alloc),
        .cells = try r.cells.toOwnedSlice(alloc),
    };
    return doc;
}
