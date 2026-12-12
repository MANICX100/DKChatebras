const std = @import("std");

pub const Str = struct {
    list: std.ArrayListUnmanaged(u8) = .empty,

    pub fn initCap(alloc: std.mem.Allocator, cap: usize) Str {
        var s: Str = .{};
        if (cap > 0) s.list.ensureTotalCapacity(alloc, cap) catch {};
        return s;
    }

    pub fn deinit(self: *Str, alloc: std.mem.Allocator) void {
        self.list.deinit(alloc);
    }

    pub fn clear(self: *Str) void {
        self.list.clearRetainingCapacity();
    }

    pub fn slice(self: *const Str) []const u8 {
        return self.list.items;
    }

    pub fn len(self: *const Str) usize {
        return self.list.items.len;
    }

    pub fn push(self: *Str, alloc: std.mem.Allocator, c: u8) !void {
        try self.list.append(alloc, c);
    }

    pub fn append(self: *Str, alloc: std.mem.Allocator, src: []const u8) !void {
        if (src.len == 0) return;
        try self.list.appendSlice(alloc, src);
    }

    pub fn erase(self: *Str, pos: usize, count_in: usize) void {
        const items = self.list.items;
        if (pos >= items.len or count_in == 0) return;
        const count = @min(count_in, items.len - pos);
        const tail_len = items.len - pos - count;
        if (tail_len > 0) {
            std.mem.copyForwards(u8, items[pos .. pos + tail_len], items[pos + count ..]);
        }
        self.list.items.len -= count;
    }

    pub fn insertAt(self: *Str, alloc: std.mem.Allocator, pos: usize, src: []const u8) !void {
        if (src.len == 0) return;
        try self.list.insertSlice(alloc, pos, src);
    }

    pub fn toOwnedSlice(self: *Str, alloc: std.mem.Allocator) ![]u8 {
        return self.list.toOwnedSlice(alloc);
    }
};

pub const DecodedCp = struct {
    cp: u32,
    len: usize,
};

pub inline fn utf8Decode(s: []const u8) DecodedCp {
    if (s.len == 0) return .{ .cp = 0, .len = 0 };
    const b0 = s[0];
    if (b0 < 0x80) return .{ .cp = b0, .len = 1 };
    if ((b0 & 0xE0) == 0xC0 and s.len >= 2) {
        const b1 = s[1];
        if ((b1 & 0xC0) == 0x80) {
            const cp = (@as(u32, b0 & 0x1F) << 6) | @as(u32, b1 & 0x3F);
            if (cp >= 0x80) return .{ .cp = cp, .len = 2 };
        }
    } else if ((b0 & 0xF0) == 0xE0 and s.len >= 3) {
        const b1 = s[1];
        const b2 = s[2];
        if ((b1 & 0xC0) == 0x80 and (b2 & 0xC0) == 0x80) {
            const cp = (@as(u32, b0 & 0x0F) << 12) | (@as(u32, b1 & 0x3F) << 6) | @as(u32, b2 & 0x3F);
            if (cp >= 0x800 and !(cp >= 0xD800 and cp <= 0xDFFF)) return .{ .cp = cp, .len = 3 };
        }
    } else if ((b0 & 0xF8) == 0xF0 and s.len >= 4) {
        const b1 = s[1];
        const b2 = s[2];
        const b3 = s[3];
        if ((b1 & 0xC0) == 0x80 and (b2 & 0xC0) == 0x80 and (b3 & 0xC0) == 0x80) {
            const cp = (@as(u32, b0 & 0x07) << 18) | (@as(u32, b1 & 0x3F) << 12) | (@as(u32, b2 & 0x3F) << 6) | @as(u32, b3 & 0x3F);
            if (cp >= 0x10000 and cp <= 0x10FFFF) return .{ .cp = cp, .len = 4 };
        }
    }
    return .{ .cp = 0xFFFD, .len = 1 };
}

pub fn utf8Encode(cp_in: u32, out: *[4]u8) usize {
    const cp: u32 = if (cp_in > 0x10FFFF or (cp_in >= 0xD800 and cp_in <= 0xDFFF)) 0xFFFD else cp_in;
    if (cp < 0x80) {
        out[0] = @intCast(cp);
        return 1;
    } else if (cp < 0x800) {
        out[0] = @intCast(0xC0 | (cp >> 6));
        out[1] = @intCast(0x80 | (cp & 0x3F));
        return 2;
    } else if (cp < 0x10000) {
        out[0] = @intCast(0xE0 | (cp >> 12));
        out[1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        out[2] = @intCast(0x80 | (cp & 0x3F));
        return 3;
    } else {
        out[0] = @intCast(0xF0 | (cp >> 18));
        out[1] = @intCast(0x80 | ((cp >> 12) & 0x3F));
        out[2] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        out[3] = @intCast(0x80 | (cp & 0x3F));
        return 4;
    }
}

pub inline fn utf8NextIndex(s: []const u8, pos: usize) usize {
    if (pos >= s.len) return s.len;
    return pos + utf8Decode(s[pos..]).len;
}

pub inline fn utf8PrevIndex(s: []const u8, pos: usize) ?usize {
    if (pos == 0) return null;
    var q = @min(pos, s.len) - 1;
    while (q > 0 and (s[q] & 0xC0) == 0x80) : (q -= 1) {}
    return q;
}

pub fn utf8Strlen(s: []const u8) usize {
    var pos: usize = 0;
    var n: usize = 0;
    while (pos < s.len) {
        pos += utf8Decode(s[pos..]).len;
        n += 1;
    }
    return n;
}

pub fn utf8Validate(s: []const u8) bool {
    var pos: usize = 0;
    while (pos < s.len) {
        const b0 = s[pos];
        if (b0 < 0x80) {
            pos += 1;
            continue;
        }
        const d = utf8Decode(s[pos..]);
        if (d.len == 1 and d.cp == 0xFFFD) return false;
        pos += d.len;
    }
    return true;
}

pub fn utf8Sanitize(alloc: std.mem.Allocator, s: []const u8) ![]u8 {
    if (utf8Validate(s)) return try alloc.dupe(u8, s);
    var out = Str.initCap(alloc, s.len + 16);
    errdefer out.deinit(alloc);
    var pos: usize = 0;
    while (pos < s.len) {
        const b0 = s[pos];
        if (b0 < 0x80) {
            try out.push(alloc, b0);
            pos += 1;
            continue;
        }
        const d = utf8Decode(s[pos..]);
        if (d.len == 1 and d.cp == 0xFFFD) {
            try out.append(alloc, "\xEF\xBF\xBD");
        } else {
            try out.append(alloc, s[pos .. pos + d.len]);
        }
        pos += d.len;
    }
    return out.toOwnedSlice(alloc);
}

pub fn utf8FilterProblemGlyphs(alloc: std.mem.Allocator, dst: *Str, s: []const u8) !void {
    var pos: usize = 0;
    while (pos < s.len) {
        if (s[pos] < 0x80) {
            const run = pos;
            while (pos < s.len and s[pos] < 0x80) : (pos += 1) {}
            try dst.append(alloc, s[run..pos]);
            continue;
        }
        const d = utf8Decode(s[pos..]);
        if (d.cp == 0xFE0F or d.cp == 0xFE0E or d.cp == 0x200D or d.cp == 0x200B or d.cp == 0x200C) {
            pos += d.len;
            continue;
        }
        if (d.cp == 0x20E3) {
            try dst.push(alloc, '.');
            pos += d.len;
            continue;
        }
        try dst.append(alloc, s[pos .. pos + d.len]);
        pos += d.len;
    }
}

pub fn utf8ToUtf16AllocZ(alloc: std.mem.Allocator, s: []const u8) ![:0]u16 {
    var list: std.ArrayListUnmanaged(u16) = .empty;
    errdefer list.deinit(alloc);
    try list.ensureTotalCapacity(alloc, s.len + 1);
    var pos: usize = 0;
    while (pos < s.len) {
        const d = utf8Decode(s[pos..]);
        pos += d.len;
        if (d.cp <= 0xFFFF) {
            try list.append(alloc, @intCast(d.cp));
        } else {
            const v = d.cp - 0x10000;
            try list.append(alloc, @intCast(0xD800 + (v >> 10)));
            try list.append(alloc, @intCast(0xDC00 + (v & 0x3FF)));
        }
    }
    try list.append(alloc, 0);
    const owned = try list.toOwnedSlice(alloc);
    return owned[0 .. owned.len - 1 :0];
}

pub fn utf16ToUtf8Alloc(alloc: std.mem.Allocator, w: []const u16) ![]u8 {
    var out = Str.initCap(alloc, w.len);
    errdefer out.deinit(alloc);
    var i: usize = 0;
    while (i < w.len) : (i += 1) {
        var cp: u32 = w[i];
        if (cp >= 0xD800 and cp <= 0xDBFF and i + 1 < w.len) {
            const low: u32 = w[i + 1];
            if (low >= 0xDC00 and low <= 0xDFFF) {
                cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00);
                i += 1;
            } else {
                cp = 0xFFFD;
            }
        } else if (cp >= 0xDC00 and cp <= 0xDFFF) {
            cp = 0xFFFD;
        }
        var enc: [4]u8 = undefined;
        const n = utf8Encode(cp, &enc);
        try out.append(alloc, enc[0..n]);
    }
    return out.toOwnedSlice(alloc);
}

pub inline fn cpIsSpace(cp: u32) bool {
    return cp == ' ' or cp == '\t' or cp == '\n' or cp == '\r' or
        cp == 0x0B or cp == 0x0C or cp == 0x00A0 or
        (cp >= 0x2000 and cp <= 0x200A) or cp == 0x3000;
}

pub inline fn cpIsAlnum(cp: u32) bool {
    if ((cp >= 'a' and cp <= 'z') or (cp >= 'A' and cp <= 'Z') or (cp >= '0' and cp <= '9'))
        return true;
    if ((cp >= 0x00C0 and cp <= 0x024F and cp != 0x00D7 and cp != 0x00F7) or
        (cp >= 0x0370 and cp <= 0x052F) or
        (cp >= 0x4E00 and cp <= 0x9FFF))
        return true;
    return false;
}

pub inline fn asciiIsPunct(c: u8) bool {
    return (c >= '!' and c <= '/') or (c >= ':' and c <= '@') or
        (c >= '[' and c <= '`') or (c >= '{' and c <= '~');
}

pub inline fn asciiIsAlpha(c: u8) bool {
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z');
}

pub inline fn asciiIsDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

pub fn asciiEqlIgnoreCase(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |ca_raw, cb_raw| {
        const ca = if (ca_raw >= 'A' and ca_raw <= 'Z') ca_raw + 32 else ca_raw;
        const cb = if (cb_raw >= 'A' and cb_raw <= 'Z') cb_raw + 32 else cb_raw;
        if (ca != cb) return false;
    }
    return true;
}
