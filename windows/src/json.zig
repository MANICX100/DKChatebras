const std = @import("std");
const str = @import("str.zig");

pub const Member = struct {
    key: []u8,
    val: *Value,
};

pub const Value = union(enum) {
    null_val,
    boolean: bool,
    number: f64,
    string: []u8,
    array: std.ArrayListUnmanaged(*Value),
    object: std.ArrayListUnmanaged(Member),

    pub fn deinit(self: *Value, alloc: std.mem.Allocator) void {
        switch (self.*) {
            .string => |s| alloc.free(s),
            .array => |*arr| {
                for (arr.items) |item| item.deinit(alloc);
                arr.deinit(alloc);
            },
            .object => |*obj| {
                for (obj.items) |m| {
                    alloc.free(m.key);
                    m.val.deinit(alloc);
                }
                obj.deinit(alloc);
            },
            else => {},
        }
        alloc.destroy(self);
    }

    pub fn newNull(alloc: std.mem.Allocator) !*Value {
        const v = try alloc.create(Value);
        v.* = .null_val;
        return v;
    }

    pub fn newBool(alloc: std.mem.Allocator, b: bool) !*Value {
        const v = try alloc.create(Value);
        v.* = .{ .boolean = b };
        return v;
    }

    pub fn newInt(alloc: std.mem.Allocator, n: i64) !*Value {
        const v = try alloc.create(Value);
        v.* = .{ .number = @floatFromInt(n) };
        return v;
    }

    pub fn newString(alloc: std.mem.Allocator, s: []const u8) !*Value {
        const v = try alloc.create(Value);
        errdefer alloc.destroy(v);
        v.* = .{ .string = try alloc.dupe(u8, s) };
        return v;
    }

    pub fn newArray(alloc: std.mem.Allocator) !*Value {
        const v = try alloc.create(Value);
        v.* = .{ .array = .empty };
        return v;
    }

    pub fn newObject(alloc: std.mem.Allocator) !*Value {
        const v = try alloc.create(Value);
        v.* = .{ .object = .empty };
        return v;
    }

    pub fn arrayPush(self: *Value, alloc: std.mem.Allocator, item: *Value) !void {
        switch (self.*) {
            .array => |*arr| try arr.append(alloc, item),
            else => return error.InvalidType,
        }
    }

    pub fn objectSet(self: *Value, alloc: std.mem.Allocator, key: []const u8, val: *Value) !void {
        switch (self.*) {
            .object => |*obj| {
                for (obj.items) |*m| {
                    if (std.mem.eql(u8, m.key, key)) {
                        m.val.deinit(alloc);
                        m.val = val;
                        return;
                    }
                }
                const kcopy = try alloc.dupe(u8, key);
                errdefer alloc.free(kcopy);
                try obj.append(alloc, .{ .key = kcopy, .val = val });
            },
            else => return error.InvalidType,
        }
    }

    pub fn objectGet(self: *const Value, key: []const u8) ?*Value {
        switch (self.*) {
            .object => |obj| {
                for (obj.items) |m| {
                    if (std.mem.eql(u8, m.key, key)) return m.val;
                }
                return null;
            },
            else => return null,
        }
    }

    pub fn getStr(self: *const Value, key: []const u8, def: []const u8) []const u8 {
        const v = self.objectGet(key) orelse return def;
        return switch (v.*) {
            .string => |s| s,
            else => def,
        };
    }

    pub fn getStrOpt(self: *const Value, key: []const u8) ?[]const u8 {
        const v = self.objectGet(key) orelse return null;
        return switch (v.*) {
            .string => |s| s,
            else => null,
        };
    }

    pub fn getInt(self: *const Value, key: []const u8, def: i64) i64 {
        const v = self.objectGet(key) orelse return def;
        return switch (v.*) {
            .number => |num| @intFromFloat(num),
            else => def,
        };
    }
};

const Parser = struct {
    src: []const u8,
    pos: usize = 0,
    depth: usize = 0,
    alloc: std.mem.Allocator,

    fn skipWs(self: *Parser) void {
        while (self.pos < self.src.len) {
            switch (self.src[self.pos]) {
                ' ', '\t', '\n', '\r' => self.pos += 1,
                else => break,
            }
        }
    }

    fn hexVal(c: u8) ?u32 {
        if (c >= '0' and c <= '9') return c - '0';
        if (c >= 'a' and c <= 'f') return c - 'a' + 10;
        if (c >= 'A' and c <= 'F') return c - 'A' + 10;
        return null;
    }

    fn parseHex4(self: *Parser) ?u32 {
        if (self.src.len - self.pos < 4) return null;
        var v: u32 = 0;
        for (0..4) |i| {
            const h = hexVal(self.src[self.pos + i]) orelse return null;
            v = (v << 4) | h;
        }
        self.pos += 4;
        return v;
    }

    fn parseRawString(self: *Parser) !?[]u8 {
        if (self.pos >= self.src.len or self.src[self.pos] != '"') return null;
        self.pos += 1;

        var buf = str.Str.initCap(self.alloc, 32);
        errdefer buf.deinit(self.alloc);

        while (self.pos < self.src.len) {
            const start = self.pos;
            while (self.pos < self.src.len and self.src[self.pos] != '"' and
                self.src[self.pos] != '\\' and self.src[self.pos] >= 0x20)
            {
                self.pos += 1;
            }
            if (self.pos > start) {
                try buf.append(self.alloc, self.src[start..self.pos]);
            }
            if (self.pos >= self.src.len) {
                buf.deinit(self.alloc);
                return null;
            }
            if (self.src[self.pos] == '"') {
                self.pos += 1;
                return try buf.toOwnedSlice(self.alloc);
            }
            if (self.src[self.pos] == '\\') {
                self.pos += 1;
                if (self.pos >= self.src.len) {
                    buf.deinit(self.alloc);
                    return null;
                }
                const e = self.src[self.pos];
                self.pos += 1;
                switch (e) {
                    '"' => try buf.push(self.alloc, '"'),
                    '\\' => try buf.push(self.alloc, '\\'),
                    '/' => try buf.push(self.alloc, '/'),
                    'b' => try buf.push(self.alloc, 0x08),
                    'f' => try buf.push(self.alloc, 0x0C),
                    'n' => try buf.push(self.alloc, '\n'),
                    'r' => try buf.push(self.alloc, '\r'),
                    't' => try buf.push(self.alloc, '\t'),
                    'u' => {
                        var cp = self.parseHex4() orelse {
                            buf.deinit(self.alloc);
                            return null;
                        };
                        if (cp >= 0xD800 and cp <= 0xDBFF) {
                            if (self.src.len - self.pos >= 6 and
                                self.src[self.pos] == '\\' and self.src[self.pos + 1] == 'u')
                            {
                                self.pos += 2;
                                if (self.parseHex4()) |low| {
                                    if (low >= 0xDC00 and low <= 0xDFFF) {
                                        cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                                    } else {
                                        cp = 0xFFFD;
                                    }
                                } else {
                                    cp = 0xFFFD;
                                }
                            } else {
                                cp = 0xFFFD;
                            }
                        } else if (cp >= 0xDC00 and cp <= 0xDFFF) {
                            cp = 0xFFFD;
                        }
                        var enc: [4]u8 = undefined;
                        const n = str.utf8Encode(cp, &enc);
                        try buf.append(self.alloc, enc[0..n]);
                    },
                    else => {
                        buf.deinit(self.alloc);
                        return null;
                    },
                }
            } else {
                buf.deinit(self.alloc);
                return null;
            }
        }
        buf.deinit(self.alloc);
        return null;
    }

    fn parseArray(self: *Parser) !?*Value {
        self.pos += 1; // '['
        const arr = try Value.newArray(self.alloc);
        errdefer arr.deinit(self.alloc);

        self.skipWs();
        if (self.pos < self.src.len and self.src[self.pos] == ']') {
            self.pos += 1;
            return arr;
        }

        while (self.pos < self.src.len) {
            const item = (try self.parseValue()) orelse {
                arr.deinit(self.alloc);
                return null;
            };
            arr.arrayPush(self.alloc, item) catch |e| {
                item.deinit(self.alloc);
                return e;
            };
            self.skipWs();
            if (self.pos < self.src.len and self.src[self.pos] == ',') {
                self.pos += 1;
                continue;
            }
            if (self.pos < self.src.len and self.src[self.pos] == ']') {
                self.pos += 1;
                return arr;
            }
            break;
        }
        arr.deinit(self.alloc);
        return null;
    }

    fn parseObject(self: *Parser) !?*Value {
        self.pos += 1; // '{'
        const obj = try Value.newObject(self.alloc);
        errdefer obj.deinit(self.alloc);

        self.skipWs();
        if (self.pos < self.src.len and self.src[self.pos] == '}') {
            self.pos += 1;
            return obj;
        }

        while (self.pos < self.src.len) {
            self.skipWs();
            const key = (try self.parseRawString()) orelse {
                obj.deinit(self.alloc);
                return null;
            };
            defer self.alloc.free(key);
            self.skipWs();
            if (self.pos >= self.src.len or self.src[self.pos] != ':') {
                obj.deinit(self.alloc);
                return null;
            }
            self.pos += 1;
            const val = (try self.parseValue()) orelse {
                obj.deinit(self.alloc);
                return null;
            };
            obj.objectSet(self.alloc, key, val) catch |e| {
                val.deinit(self.alloc);
                return e;
            };
            self.skipWs();
            if (self.pos < self.src.len and self.src[self.pos] == ',') {
                self.pos += 1;
                continue;
            }
            if (self.pos < self.src.len and self.src[self.pos] == '}') {
                self.pos += 1;
                return obj;
            }
            break;
        }
        obj.deinit(self.alloc);
        return null;
    }

    fn parseNumber(self: *Parser) !?*Value {
        const start = self.pos;
        var neg = false;
        if (self.pos < self.src.len and self.src[self.pos] == '-') {
            neg = true;
            self.pos += 1;
        }
        if (self.pos >= self.src.len or !str.asciiIsDigit(self.src[self.pos])) return null;

        var int_val: f64 = 0.0;
        if (self.src[self.pos] == '0') {
            self.pos += 1;
        } else {
            while (self.pos < self.src.len and str.asciiIsDigit(self.src[self.pos])) : (self.pos += 1) {
                int_val = int_val * 10.0 + @as(f64, @floatFromInt(self.src[self.pos] - '0'));
            }
        }
        var frac_val: f64 = 0.0;
        var frac_scale: f64 = 0.1;
        if (self.pos < self.src.len and self.src[self.pos] == '.') {
            self.pos += 1;
            if (self.pos >= self.src.len or !str.asciiIsDigit(self.src[self.pos])) return null;
            while (self.pos < self.src.len and str.asciiIsDigit(self.src[self.pos])) : (self.pos += 1) {
                frac_val += @as(f64, @floatFromInt(self.src[self.pos] - '0')) * frac_scale;
                frac_scale *= 0.1;
            }
        }
        var exp_val: i32 = 0;
        var exp_neg = false;
        if (self.pos < self.src.len and (self.src[self.pos] == 'e' or self.src[self.pos] == 'E')) {
            self.pos += 1;
            if (self.pos < self.src.len and (self.src[self.pos] == '+' or self.src[self.pos] == '-')) {
                exp_neg = (self.src[self.pos] == '-');
                self.pos += 1;
            }
            if (self.pos >= self.src.len or !str.asciiIsDigit(self.src[self.pos])) return null;
            while (self.pos < self.src.len and str.asciiIsDigit(self.src[self.pos])) : (self.pos += 1) {
                if (exp_val < 1000) exp_val = exp_val * 10 + @as(i32, @intCast(self.src[self.pos] - '0'));
            }
        }
        _ = start;
        var num = int_val + frac_val;
        if (exp_val != 0) {
            const pow10 = std.math.pow(f64, 10.0, @floatFromInt(if (exp_neg) -exp_val else exp_val));
            num *= pow10;
        }
        if (neg) num = -num;
        const v = try self.alloc.create(Value);
        v.* = .{ .number = num };
        return v;
    }

    fn parseValue(self: *Parser) anyerror!?*Value {
        if (self.depth > 128) return null;
        self.skipWs();
        if (self.pos >= self.src.len) return null;
        const c = self.src[self.pos];
        switch (c) {
            '{' => {
                self.depth += 1;
                defer self.depth -= 1;
                return try self.parseObject();
            },
            '[' => {
                self.depth += 1;
                defer self.depth -= 1;
                return try self.parseArray();
            },
            '"' => {
                const s = (try self.parseRawString()) orelse return null;
                const v = self.alloc.create(Value) catch |e| {
                    self.alloc.free(s);
                    return e;
                };
                v.* = .{ .string = s };
                return v;
            },
            't' => {
                if (self.src.len - self.pos >= 4 and std.mem.eql(u8, self.src[self.pos .. self.pos + 4], "true")) {
                    self.pos += 4;
                    return try Value.newBool(self.alloc, true);
                }
                return null;
            },
            'f' => {
                if (self.src.len - self.pos >= 5 and std.mem.eql(u8, self.src[self.pos .. self.pos + 5], "false")) {
                    self.pos += 5;
                    return try Value.newBool(self.alloc, false);
                }
                return null;
            },
            'n' => {
                if (self.src.len - self.pos >= 4 and std.mem.eql(u8, self.src[self.pos .. self.pos + 4], "null")) {
                    self.pos += 4;
                    return try Value.newNull(self.alloc);
                }
                return null;
            },
            '-', '0'...'9' => return try self.parseNumber(),
            else => return null,
        }
    }
};

pub fn parse(alloc: std.mem.Allocator, src: []const u8) !?*Value {
    var ps: Parser = .{ .src = src, .alloc = alloc };
    const v = (try ps.parseValue()) orelse return null;
    ps.skipWs();
    if (ps.pos != ps.src.len) {
        v.deinit(alloc);
        return null;
    }
    return v;
}

pub fn appendEscaped(alloc: std.mem.Allocator, out: *str.Str, s: []const u8) !void {
    try out.push(alloc, '"');
    const hex = "0123456789abcdef";
    for (s) |c| {
        switch (c) {
            '"' => try out.append(alloc, "\\\""),
            '\\' => try out.append(alloc, "\\\\"),
            0x08 => try out.append(alloc, "\\b"),
            0x0C => try out.append(alloc, "\\f"),
            '\n' => try out.append(alloc, "\\n"),
            '\r' => try out.append(alloc, "\\r"),
            '\t' => try out.append(alloc, "\\t"),
            else => {
                if (c < 0x20) {
                    const esc = [6]u8{ '\\', 'u', '0', '0', hex[c >> 4], hex[c & 0xF] };
                    try out.append(alloc, &esc);
                } else {
                    try out.push(alloc, c);
                }
            },
        }
    }
    try out.push(alloc, '"');
}

fn writeIndent(alloc: std.mem.Allocator, out: *str.Str, level: usize) !void {
    for (0..level * 2) |_| try out.push(alloc, ' ');
}

fn writeRec(alloc: std.mem.Allocator, v: ?*const Value, out: *str.Str, pretty: bool, level: usize) !void {
    const val = v orelse {
        try out.append(alloc, "null");
        return;
    };
    switch (val.*) {
        .null_val => try out.append(alloc, "null"),
        .boolean => |b| try out.append(alloc, if (b) "true" else "false"),
        .number => |d| {
            if (std.math.isFinite(d) and @floor(d) == d and d >= -9007199254740992.0 and d <= 9007199254740992.0) {
                var num_buf: [32]u8 = undefined;
                const s = std.fmt.bufPrint(&num_buf, "{d}", .{@as(i64, @intFromFloat(d))}) catch "0";
                try out.append(alloc, s);
            } else if (std.math.isFinite(d)) {
                var dv = d;
                if (dv < 0) {
                    try out.push(alloc, '-');
                    dv = -dv;
                }
                const whole: u64 = @intFromFloat(@floor(dv));
                const frac: u64 = @intFromFloat(@round((dv - @as(f64, @floatFromInt(whole))) * 1_000_000.0));
                var num_buf: [64]u8 = undefined;
                const s = if (frac == 0)
                    std.fmt.bufPrint(&num_buf, "{d}", .{whole}) catch "0"
                else
                    std.fmt.bufPrint(&num_buf, "{d}.{d:0>6}", .{ whole, frac }) catch "0";
                var end = s.len;
                if (frac != 0) {
                    while (end > 1 and s[end - 1] == '0') : (end -= 1) {}
                }
                try out.append(alloc, s[0..end]);
            } else {
                try out.append(alloc, "null");
            }
        },
        .string => |s| try appendEscaped(alloc, out, s),
        .array => |arr| {
            try out.push(alloc, '[');
            for (arr.items, 0..) |item, i| {
                if (i > 0) try out.push(alloc, ',');
                if (pretty) {
                    try out.push(alloc, '\n');
                    try writeIndent(alloc, out, level + 1);
                }
                try writeRec(alloc, item, out, pretty, level + 1);
            }
            if (pretty and arr.items.len > 0) {
                try out.push(alloc, '\n');
                try writeIndent(alloc, out, level);
            }
            try out.push(alloc, ']');
        },
        .object => |obj| {
            try out.push(alloc, '{');
            for (obj.items, 0..) |m, i| {
                if (i > 0) try out.push(alloc, ',');
                if (pretty) {
                    try out.push(alloc, '\n');
                    try writeIndent(alloc, out, level + 1);
                }
                try appendEscaped(alloc, out, m.key);
                try out.append(alloc, if (pretty) ": " else ":");
                try writeRec(alloc, m.val, out, pretty, level + 1);
            }
            if (pretty and obj.items.len > 0) {
                try out.push(alloc, '\n');
                try writeIndent(alloc, out, level);
            }
            try out.push(alloc, '}');
        },
    }
}

pub fn write(alloc: std.mem.Allocator, v: ?*const Value, out: *str.Str, pretty: bool) !void {
    try writeRec(alloc, v, out, pretty, 0);
}
