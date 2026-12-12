const std = @import("std");
const win = @import("win32.zig");
const str = @import("str.zig");

pub const FontStyle = enum(u4) {
    regular = 0,
    bold = 1,
    italic = 2,
    bold_italic = 3,
    mono = 4,
    mono_bold = 5,
};

pub const Icon = enum {
    brand,
    sidebar,
    plus,
    trash,
    key,
    send,
    stop,
    copy,
    check,
    chevron_down,
    close,
    eye,
};

pub const Rect = struct {
    x: i32 = 0,
    y: i32 = 0,
    w: i32 = 0,
    h: i32 = 0,

    pub inline fn contains(self: Rect, px: i32, py: i32) bool {
        return px >= self.x and px < self.x + self.w and py >= self.y and py < self.y + self.h;
    }
};

pub const FontMetrics = struct {
    ascent: i32,
    descent: i32,
    line_height: i32,
};

pub inline fn rgba(r: u8, g: u8, b: u8, a: u8) u32 {
    return (@as(u32, a) << 24) | (@as(u32, r) << 16) | (@as(u32, g) << 8) | @as(u32, b);
}

pub inline fn rgb(r: u8, g: u8, b: u8) u32 {
    return rgba(r, g, b, 255);
}

const CLIP_STACK_MAX = 16;
const GLYPH_TABLE_SIZE = 2048;
const GLYPH_TABLE_MASK = GLYPH_TABLE_SIZE - 1;
const ARENA_BLOCK_SIZE = 16 * 1024;
const FONT_CACHE_MAX = 96;
const SCRATCH_DIM = 96;

const FALLBACK_FAMILIES = [_][:0]const u16{
    std.unicode.utf8ToUtf16LeStringLiteral("Segoe UI Symbol"),
    std.unicode.utf8ToUtf16LeStringLiteral("Cambria Math"),
    std.unicode.utf8ToUtf16LeStringLiteral("Segoe UI Emoji"),
    std.unicode.utf8ToUtf16LeStringLiteral("Nirmala UI"),
    std.unicode.utf8ToUtf16LeStringLiteral("Microsoft YaHei"),
    std.unicode.utf8ToUtf16LeStringLiteral("Arial"),
};

const SANS_FAMILY = std.unicode.utf8ToUtf16LeStringLiteral("Segoe UI");
const MONO_FAMILY = std.unicode.utf8ToUtf16LeStringLiteral("Consolas");

const GRAY64_LUT: [65]u8 = blk: {
    var lut: [65]u8 = undefined;
    for (0..65) |i| {
        lut[i] = @intCast((i * 255 + 32) / 64);
    }
    break :blk lut;
};

const ArenaBlock = struct {
    next: ?*ArenaBlock,
    data: []u8,
    used: usize,
};

const GlyphEntry = struct {
    key: u64 = 0, // 0 = empty, high bit set = occupied
    bearing_x: i16 = 0,
    bearing_y: i16 = 0,
    width: u16 = 0,
    height: u16 = 0,
    advance: i16 = 0,
    bitmap: ?[*]const u8 = null,
};

const CachedFont = struct {
    key: u32 = 0, // (family_tag << 16) | (style << 8) | size_px; 0 = empty
    hfont: ?win.HFONT = null,
    metrics: FontMetrics = .{ .ascent = 0, .descent = 0, .line_height = 0 },
};

pub const Gfx = struct {
    alloc: std.mem.Allocator,
    w: i32 = 0,
    h: i32 = 0,
    mem_dc: ?win.HDC = null,
    dib: ?win.HBITMAP = null,
    old_dib: ?win.HGDIOBJ = null,
    pixels: ?[*]u32 = null,

    font_dc: ?win.HDC = null,
    scratch_dc: ?win.HDC = null,
    scratch_dib: ?win.HBITMAP = null,
    scratch_old_dib: ?win.HGDIOBJ = null,
    scratch_pixels: ?[*]u32 = null,

    clip_stack: [CLIP_STACK_MAX]Rect = undefined,
    clip_top: usize = 0,

    fonts: [FONT_CACHE_MAX]CachedFont = [_]CachedFont{.{}} ** FONT_CACHE_MAX,
    font_count: usize = 0,

    glyphs: []GlyphEntry,
    glyph_used: usize = 0,
    arena: ?*ArenaBlock = null,
    tmp_outline_buf: std.ArrayListUnmanaged(u8) = .empty,

    pub fn create(alloc: std.mem.Allocator, w: i32, h: i32) !*Gfx {
        const g = try alloc.create(Gfx);
        errdefer alloc.destroy(g);
        const glyphs = try alloc.alloc(GlyphEntry, GLYPH_TABLE_SIZE);
        @memset(glyphs, .{});
        errdefer alloc.free(glyphs);

        g.* = .{
            .alloc = alloc,
            .glyphs = glyphs,
        };
        g.mem_dc = win.CreateCompatibleDC(null);
        g.font_dc = win.CreateCompatibleDC(null);
        if (g.mem_dc == null or g.font_dc == null) {
            g.destroy();
            return error.GdiInitFailed;
        }
        if (!g.allocSurface(w, h)) {
            g.destroy();
            return error.SurfaceAllocFailed;
        }
        return g;
    }

    pub fn destroy(self: *Gfx) void {
        self.freeSurface();
        if (self.scratch_dc) |sdc| {
            if (self.scratch_old_dib) |old| _ = win.SelectObject(sdc, old);
            if (self.scratch_dib) |bmp| _ = win.DeleteObject(bmp);
            _ = win.DeleteDC(sdc);
        }
        for (self.fonts[0..self.font_count]) |cf| {
            if (cf.hfont) |hf| _ = win.DeleteObject(hf);
        }
        if (self.font_dc) |fdc| _ = win.DeleteDC(fdc);
        if (self.mem_dc) |mdc| _ = win.DeleteDC(mdc);
        self.arenaFreeAll();
        self.tmp_outline_buf.deinit(self.alloc);
        self.alloc.free(self.glyphs);
        self.alloc.destroy(self);
    }

    fn freeSurface(self: *Gfx) void {
        if (self.mem_dc) |mdc| {
            if (self.old_dib) |old| {
                _ = win.SelectObject(mdc, old);
                self.old_dib = null;
            }
        }
        if (self.dib) |bmp| {
            _ = win.DeleteObject(bmp);
            self.dib = null;
        }
        self.pixels = null;
    }

    fn allocSurface(self: *Gfx, w_in: i32, h_in: i32) bool {
        self.freeSurface();
        const w: i32 = @max(1, w_in);
        const h: i32 = @max(1, h_in);
        self.w = w;
        self.h = h;

        var bmi: win.BITMAPINFO = .{};
        bmi.bmiHeader.biWidth = w;
        bmi.bmiHeader.biHeight = -h; // top-down DIB
        bmi.bmiHeader.biPlanes = 1;
        bmi.bmiHeader.biBitCount = 32;
        bmi.bmiHeader.biCompression = win.BI_RGB;

        var bits: ?*anyopaque = null;
        const dib = win.CreateDIBSection(self.mem_dc, &bmi, win.DIB_RGB_COLORS, &bits, null, 0) orelse return false;
        const p = bits orelse {
            _ = win.DeleteObject(dib);
            return false;
        };
        self.dib = dib;
        self.old_dib = win.SelectObject(self.mem_dc.?, dib);
        self.pixels = @ptrCast(@alignCast(p));
        self.clip_stack[0] = .{ .x = 0, .y = 0, .w = w, .h = h };
        self.clip_top = 0;
        return true;
    }

    pub fn resize(self: *Gfx, w: i32, h: i32) bool {
        if (w == self.w and h == self.h) return true;
        return self.allocSurface(w, h);
    }

    pub fn present(self: *Gfx, target_dc: win.HDC) void {
        if (self.mem_dc) |mdc| {
            _ = win.BitBlt(target_dc, 0, 0, self.w, self.h, mdc, 0, 0, win.SRCCOPY);
        }
    }

    fn arenaAlloc(self: *Gfx, n: usize) ?[*]u8 {
        if (n == 0) return null;
        if (self.arena == null or self.arena.?.used + n > self.arena.?.data.len) {
            const cap = @max(n, ARENA_BLOCK_SIZE);
            const blk = self.alloc.create(ArenaBlock) catch return null;
            const data = self.alloc.alloc(u8, cap) catch {
                self.alloc.destroy(blk);
                return null;
            };
            blk.* = .{ .next = self.arena, .data = data, .used = 0 };
            self.arena = blk;
        }
        const b = self.arena.?;
        const ptr = b.data.ptr + b.used;
        b.used += n;
        return ptr;
    }

    fn arenaFreeAll(self: *Gfx) void {
        var b = self.arena;
        while (b) |cur| {
            const next = cur.next;
            self.alloc.free(cur.data);
            self.alloc.destroy(cur);
            b = next;
        }
        self.arena = null;
    }

    fn getOrCreateFont(self: *Gfx, family_tag: u8, style: FontStyle, size_px_in: i32) ?*const CachedFont {
        const size_px: i32 = std.math.clamp(size_px_in, 6, 96);
        const key: u32 = (@as(u32, family_tag) << 16) | (@as(u32, @intFromEnum(style)) << 8) | @as(u32, @intCast(size_px));
        for (self.fonts[0..self.font_count]) |*cf| {
            if (cf.key == key) return cf;
        }
        if (self.font_count >= FONT_CACHE_MAX) {
            // Evict least-needed fallback fonts or reset font cache cleanly
            for (self.fonts[0..self.font_count]) |cf| {
                if (cf.hfont) |hf| _ = win.DeleteObject(hf);
            }
            self.font_count = 0;
        }

        const weight: win.INT = switch (style) {
            .bold, .bold_italic, .mono_bold => win.FW_BOLD,
            else => win.FW_NORMAL,
        };
        const italic: win.DWORD = switch (style) {
            .italic, .bold_italic => 1,
            else => 0,
        };
        const face_name: win.LPCWSTR = if (family_tag == 0)
            switch (style) {
                .mono, .mono_bold => MONO_FAMILY.ptr,
                else => SANS_FAMILY.ptr,
            }
        else
            FALLBACK_FAMILIES[family_tag - 1].ptr;

        const hf = win.CreateFontW(
            -size_px,
            0,
            0,
            0,
            weight,
            italic,
            0,
            0,
            win.DEFAULT_CHARSET,
            win.OUT_TT_PRECIS,
            win.CLIP_DEFAULT_PRECIS,
            win.ANTIALIASED_QUALITY,
            win.DEFAULT_PITCH,
            face_name,
        ) orelse return null;

        var metrics: FontMetrics = .{
            .ascent = size_px,
            .descent = @divTrunc(size_px, 4),
            .line_height = @intFromFloat(@as(f32, @floatFromInt(size_px)) * 1.45),
        };
        if (self.font_dc) |fdc| {
            const old = win.SelectObject(fdc, hf);
            var tm: win.TEXTMETRICW = .{};
            if (win.GetTextMetricsW(fdc, &tm) != 0) {
                if (tm.tmAscent > 0) metrics.ascent = tm.tmAscent;
                if (tm.tmDescent >= 0) metrics.descent = tm.tmDescent;
                if (tm.tmHeight > metrics.ascent + metrics.descent) {
                    metrics.line_height = tm.tmHeight;
                } else {
                    metrics.line_height = metrics.ascent + metrics.descent + 3;
                }
            }
            if (old) |o| _ = win.SelectObject(fdc, o);
        }

        const slot = &self.fonts[self.font_count];
        slot.* = .{ .key = key, .hfont = hf, .metrics = metrics };
        self.font_count += 1;
        return slot;
    }

    fn ensureScratchSurface(self: *Gfx) bool {
        if (self.scratch_pixels != null) return true;
        self.scratch_dc = win.CreateCompatibleDC(null);
        if (self.scratch_dc == null) return false;
        var bmi: win.BITMAPINFO = .{};
        bmi.bmiHeader.biWidth = SCRATCH_DIM;
        bmi.bmiHeader.biHeight = -SCRATCH_DIM;
        bmi.bmiHeader.biPlanes = 1;
        bmi.bmiHeader.biBitCount = 32;
        bmi.bmiHeader.biCompression = win.BI_RGB;
        var bits: ?*anyopaque = null;
        self.scratch_dib = win.CreateDIBSection(self.scratch_dc, &bmi, win.DIB_RGB_COLORS, &bits, null, 0) orelse return false;
        self.scratch_pixels = @ptrCast(@alignCast(bits orelse return false));
        self.scratch_old_dib = win.SelectObject(self.scratch_dc.?, self.scratch_dib.?);
        _ = win.SetBkMode(self.scratch_dc.?, win.TRANSPARENT);
        _ = win.SetTextColor(self.scratch_dc.?, 0x00FFFFFF);
        return true;
    }

    fn rasterizeViaScratch(self: *Gfx, hfont: win.HFONT, metrics: FontMetrics, cp: u32, out_entry: *GlyphEntry) bool {
        if (!self.ensureScratchSurface()) return false;
        const sdc = self.scratch_dc.?;
        const spix = self.scratch_pixels.?;

        var utf16: [2]u16 = undefined;
        var u16_len: win.UINT = 0;
        if (cp <= 0xFFFF) {
            utf16[0] = @intCast(cp);
            u16_len = 1;
        } else {
            const v = cp - 0x10000;
            utf16[0] = @intCast(0xD800 + (v >> 10));
            utf16[1] = @intCast(0xDC00 + (v & 0x3FF));
            u16_len = 2;
        }

        const old = win.SelectObject(sdc, hfont);
        defer if (old) |o| {
            _ = win.SelectObject(sdc, o);
        };

        var sz: win.SIZE = .{ .cx = 0, .cy = 0 };
        _ = win.GetTextExtentPoint32W(sdc, &utf16, @intCast(u16_len), &sz);
        out_entry.advance = @intCast(@max(1, sz.cx));

        @memset(spix[0 .. SCRATCH_DIM * SCRATCH_DIM], 0);
        const pad_x: i32 = 12;
        const pad_y: i32 = 8;
        _ = win.ExtTextOutW(sdc, pad_x, pad_y, 0, null, &utf16, u16_len, null);

        var min_x: i32 = SCRATCH_DIM;
        var max_x: i32 = -1;
        var min_y: i32 = SCRATCH_DIM;
        var max_y: i32 = -1;
        for (0..SCRATCH_DIM) |y| {
            const row = spix[y * SCRATCH_DIM .. (y + 1) * SCRATCH_DIM];
            for (0..SCRATCH_DIM) |x| {
                const cov = (row[x] >> 8) & 0xFF;
                if (cov != 0) {
                    const xi: i32 = @intCast(x);
                    const yi: i32 = @intCast(y);
                    if (xi < min_x) min_x = xi;
                    if (xi > max_x) max_x = xi;
                    if (yi < min_y) min_y = yi;
                    if (yi > max_y) max_y = yi;
                }
            }
        }
        if (max_x < min_x or max_y < min_y) return true;

        const bw: usize = @intCast(max_x - min_x + 1);
        const bh: usize = @intCast(max_y - min_y + 1);
        const dst = self.arenaAlloc(bw * bh) orelse return true;
        for (0..bh) |ry| {
            const sy: usize = @intCast(min_y + @as(i32, @intCast(ry)));
            for (0..bw) |rx| {
                const sx: usize = @intCast(min_x + @as(i32, @intCast(rx)));
                dst[ry * bw + rx] = @truncate((spix[sy * SCRATCH_DIM + sx] >> 8) & 0xFF);
            }
        }
        out_entry.bearing_x = @intCast(min_x - pad_x);
        out_entry.bearing_y = @intCast((pad_y + metrics.ascent) - min_y);
        out_entry.width = @intCast(bw);
        out_entry.height = @intCast(bh);
        out_entry.bitmap = dst;
        return true;
    }

    inline fn glyphKey(style: FontStyle, size_px: i32, cp: u32) u64 {
        return (@as(u64, 1) << 63) |
            (@as(u64, @intFromEnum(style)) << 40) |
            (@as(u64, @as(u32, @intCast(size_px)) & 0xFF) << 32) |
            @as(u64, cp);
    }

    inline fn hashU64(x_in: u64) u32 {
        var x = x_in;
        x ^= x >> 30;
        x *%= 0xbf58476d1ce4e5b9;
        x ^= x >> 27;
        x *%= 0x94d049bb133111eb;
        x ^= x >> 31;
        return @truncate(x);
    }

    fn fontHasBmpChar(fdc: win.HDC, ch: u16) bool {
        var gi: [1]u16 = .{0xFFFF};
        const chars = [1]u16{ch};
        const r = win.GetGlyphIndicesW(fdc, &chars, 1, &gi, win.GGI_MARK_NONEXISTING_GLYPHS);
        return r != win.GDI_ERROR and gi[0] != 0xFFFF;
    }

    fn getGlyph(self: *Gfx, style: FontStyle, size_px_in: i32, cp: u32) ?*const GlyphEntry {
        const size_px = std.math.clamp(size_px_in, 6, 96);
        const key = glyphKey(style, size_px, cp);
        const idx = hashU64(key) & GLYPH_TABLE_MASK;

        var probe: u32 = 0;
        while (probe < GLYPH_TABLE_SIZE) : (probe += 1) {
            var e = &self.glyphs[(idx + probe) & GLYPH_TABLE_MASK];
            if (e.key == key) return e;
            if (e.key == 0) {
                if (self.glyph_used >= (GLYPH_TABLE_SIZE * 3) / 4) {
                    @memset(self.glyphs, .{});
                    self.arenaFreeAll();
                    self.glyph_used = 0;
                    e = &self.glyphs[idx];
                }

                e.* = .{ .key = key, .advance = @intCast(@divTrunc(size_px, 2)) };
                self.glyph_used += 1;

                const fdc = self.font_dc orelse return e;
                const primary = self.getOrCreateFont(0, style, size_px) orelse return e;
                var chosen = primary;

                if (cp > 0xFFFF) {
                    // Supplementary plane (emoji etc.) -> rasterize via scratch DIB with emoji/symbol fallback
                    const fb = self.getOrCreateFont(3, .regular, size_px) orelse
                        self.getOrCreateFont(1, .regular, size_px) orelse primary;
                    _ = self.rasterizeViaScratch(fb.hfont.?, fb.metrics, cp, e);
                    return e;
                }

                const ch16: u16 = @intCast(cp);
                const old_obj = win.SelectObject(fdc, chosen.hfont.?);
                defer if (old_obj) |o| {
                    _ = win.SelectObject(fdc, o);
                };

                if (!fontHasBmpChar(fdc, ch16)) {
                    for (0..FALLBACK_FAMILIES.len) |fi| {
                        const fb = self.getOrCreateFont(@intCast(fi + 1), style, size_px) orelse continue;
                        _ = win.SelectObject(fdc, fb.hfont.?);
                        if (fontHasBmpChar(fdc, ch16)) {
                            chosen = fb;
                            break;
                        }
                    } else {
                        _ = win.SelectObject(fdc, primary.hfont.?);
                    }
                }

                const mat2: win.MAT2 = .{};
                var gm: win.GLYPHMETRICS = .{};
                const needed = win.GetGlyphOutlineW(fdc, cp, win.GGO_GRAY8_BITMAP, &gm, 0, null, &mat2);
                if (needed == win.GDI_ERROR) {
                    _ = self.rasterizeViaScratch(chosen.hfont.?, chosen.metrics, cp, e);
                    return e;
                }

                e.bearing_x = @intCast(gm.gmptGlyphOrigin.x);
                e.bearing_y = @intCast(gm.gmptGlyphOrigin.y);
                e.width = @intCast(gm.gmBlackBoxX);
                e.height = @intCast(gm.gmBlackBoxY);
                e.advance = gm.gmCellIncX;
                if (cp == 0x2044 and gm.gmBlackBoxX > 0 and (e.bearing_x < 0 or e.advance < @as(i16, @intCast(gm.gmBlackBoxX)) + 1)) {
                    e.bearing_x = 1;
                    e.advance = @intCast(gm.gmBlackBoxX + 2);
                }

                if (needed > 0 and gm.gmBlackBoxX > 0 and gm.gmBlackBoxY > 0) {
                    self.tmp_outline_buf.resize(self.alloc, needed) catch return e;
                    const got = win.GetGlyphOutlineW(fdc, cp, win.GGO_GRAY8_BITMAP, &gm, needed, self.tmp_outline_buf.items.ptr, &mat2);
                    if (got != win.GDI_ERROR) {
                        const bw: usize = gm.gmBlackBoxX;
                        const bh: usize = gm.gmBlackBoxY;
                        const stride: usize = (bw + 3) & ~@as(usize, 3);
                        if (self.arenaAlloc(bw * bh)) |dst| {
                            const src = self.tmp_outline_buf.items;
                            for (0..bh) |row| {
                                const src_row = src[row * stride .. row * stride + bw];
                                const dst_row = dst[row * bw .. (row + 1) * bw];
                                for (0..bw) |col| {
                                    const v = @min(src_row[col], 64);
                                    dst_row[col] = GRAY64_LUT[v];
                                }
                            }
                            e.bitmap = dst;
                        }
                    }
                }
                return e;
            }
        }
        return null;
    }

    // ---- Clipping ----
    pub fn clipPush(self: *Gfx, r: Rect) void {
        if (self.clip_top + 1 >= CLIP_STACK_MAX) return;
        const prev = self.clip_stack[self.clip_top];
        const x0 = @max(r.x, prev.x);
        const y0 = @max(r.y, prev.y);
        const x1 = @max(x0, @min(r.x + r.w, prev.x + prev.w));
        const y1 = @max(y0, @min(r.y + r.h, prev.y + prev.h));
        self.clip_top += 1;
        self.clip_stack[self.clip_top] = .{ .x = x0, .y = y0, .w = x1 - x0, .h = y1 - y0 };
    }

    pub fn clipPop(self: *Gfx) void {
        if (self.clip_top > 0) self.clip_top -= 1;
    }

    // ---- Pixel blending ----
    inline fn blendPixel(dst: u32, src: u32, a: u32) u32 {
        if (a == 0) return dst;
        if (a >= 255) return src | 0xFF000000;
        const inv = 255 - a;
        const rb = (((src & 0x00FF00FF) * a + (dst & 0x00FF00FF) * inv + 0x00800080) >> 8) & 0x00FF00FF;
        const g = (((src & 0x0000FF00) * a + (dst & 0x0000FF00) * inv + 0x00008000) >> 8) & 0x0000FF00;
        return 0xFF000000 | rb | g;
    }

    inline fn putPixelAlpha(self: *Gfx, x: i32, y: i32, color: u32, alpha: u32) void {
        const c = self.clip_stack[self.clip_top];
        if (x < c.x or x >= c.x + c.w or y < c.y or y >= c.y + c.h) return;
        const ca = (color >> 24) & 0xFF;
        const a = (alpha * ca + 127) / 255;
        if (a == 0) return;
        const idx: usize = @as(usize, @intCast(y)) * @as(usize, @intCast(self.w)) + @as(usize, @intCast(x));
        self.pixels.?[idx] = blendPixel(self.pixels.?[idx], color, a);
    }

    // ---- Shapes ----
    pub fn clear(self: *Gfx, color: u32) void {
        const pix = self.pixels orelse return;
        const n: usize = @as(usize, @intCast(self.w)) * @as(usize, @intCast(self.h));
        @memset(pix[0..n], color | 0xFF000000);
    }

    pub fn fillRect(self: *Gfx, x: i32, y: i32, w: i32, h: i32, color: u32) void {
        const pix = self.pixels orelse return;
        if (w <= 0 or h <= 0) return;
        const c = self.clip_stack[self.clip_top];
        const x0 = @max(x, c.x);
        const y0 = @max(y, c.y);
        const x1 = @min(x + w, c.x + c.w);
        const y1 = @min(y + h, c.y + c.h);
        if (x0 >= x1 or y0 >= y1) return;

        const a = (color >> 24) & 0xFF;
        if (a == 0) return;
        const stride: usize = @intCast(self.w);
        const ux0: usize = @intCast(x0);
        const ux1: usize = @intCast(x1);
        var py = y0;
        if (a == 255) {
            const solid = color | 0xFF000000;
            while (py < y1) : (py += 1) {
                const row = pix + @as(usize, @intCast(py)) * stride;
                @memset(row[ux0..ux1], solid);
            }
        } else {
            while (py < y1) : (py += 1) {
                const row = pix + @as(usize, @intCast(py)) * stride;
                for (ux0..ux1) |px| {
                    row[px] = blendPixel(row[px], color, a);
                }
            }
        }
    }

    pub fn fillRRect(self: *Gfx, x: i32, y: i32, w: i32, h: i32, radius_in: f32, color: u32) void {
        if (self.pixels == null or w <= 0 or h <= 0) return;
        if (radius_in <= 0.5) {
            self.fillRect(x, y, w, h, color);
            return;
        }
        const max_r: f32 = 0.5 * @as(f32, @floatFromInt(@min(w, h)));
        const radius = @min(radius_in, max_r);
        const ri: i32 = @intFromFloat(@ceil(radius));

        self.fillRect(x + ri, y, w - 2 * ri, ri, color);
        self.fillRect(x, y + ri, w, h - 2 * ri, color);
        self.fillRect(x + ri, y + h - ri, w - 2 * ri, ri, color);

        const cx = [2]f32{ @as(f32, @floatFromInt(x)) + radius, @as(f32, @floatFromInt(x + w)) - radius };
        const cy = [2]f32{ @as(f32, @floatFromInt(y)) + radius, @as(f32, @floatFromInt(y + h)) - radius };

        for (0..4) |corner| {
            const right = (corner & 1) != 0;
            const bottom = (corner & 2) != 0;
            const sx = if (right) (x + w - ri) else x;
            const ex = if (right) (x + w) else (x + ri);
            const sy = if (bottom) (y + h - ri) else y;
            const ey = if (bottom) (y + h) else (y + ri);
            const ox = cx[corner & 1];
            const oy = cy[(corner >> 1) & 1];

            var py = sy;
            while (py < ey) : (py += 1) {
                const dy = (@as(f32, @floatFromInt(py)) + 0.5) - oy;
                var px = sx;
                while (px < ex) : (px += 1) {
                    const dx = (@as(f32, @floatFromInt(px)) + 0.5) - ox;
                    const dist = @sqrt(dx * dx + dy * dy) - radius;
                    if (dist <= -0.5) {
                        self.putPixelAlpha(px, py, color, 255);
                    } else if (dist < 0.5) {
                        const cov: u32 = @intFromFloat((0.5 - dist) * 255.0 + 0.5);
                        self.putPixelAlpha(px, py, color, cov);
                    }
                }
            }
        }
    }

    pub fn strokeRRect(self: *Gfx, x: i32, y: i32, w: i32, h: i32, radius_in: f32, color: u32) void {
        if (self.pixels == null or w <= 1 or h <= 1) return;
        if (radius_in <= 0.5) {
            self.fillRect(x, y, w, 1, color);
            self.fillRect(x, y + h - 1, w, 1, color);
            self.fillRect(x, y + 1, 1, h - 2, color);
            self.fillRect(x + w - 1, y + 1, 1, h - 2, color);
            return;
        }
        const max_r: f32 = 0.5 * @as(f32, @floatFromInt(@min(w, h)));
        const radius = @min(radius_in, max_r);
        const ri: i32 = @intFromFloat(@ceil(radius));

        self.fillRect(x + ri, y, w - 2 * ri, 1, color);
        self.fillRect(x + ri, y + h - 1, w - 2 * ri, 1, color);
        self.fillRect(x, y + ri, 1, h - 2 * ri, color);
        self.fillRect(x + w - 1, y + ri, 1, h - 2 * ri, color);

        const cx = [2]f32{ @as(f32, @floatFromInt(x)) + radius, @as(f32, @floatFromInt(x + w)) - radius };
        const cy = [2]f32{ @as(f32, @floatFromInt(y)) + radius, @as(f32, @floatFromInt(y + h)) - radius };
        const r_mid = radius - 0.5;

        for (0..4) |corner| {
            const right = (corner & 1) != 0;
            const bottom = (corner & 2) != 0;
            const sx = if (right) (x + w - ri) else x;
            const ex = if (right) (x + w) else (x + ri);
            const sy = if (bottom) (y + h - ri) else y;
            const ey = if (bottom) (y + h) else (y + ri);
            const ox = cx[corner & 1];
            const oy = cy[(corner >> 1) & 1];

            var py = sy;
            while (py < ey) : (py += 1) {
                const dy = (@as(f32, @floatFromInt(py)) + 0.5) - oy;
                var px = sx;
                while (px < ex) : (px += 1) {
                    const dx = (@as(f32, @floatFromInt(px)) + 0.5) - ox;
                    const d = @abs(@sqrt(dx * dx + dy * dy) - r_mid);
                    if (d < 1.0) {
                        const cov: u32 = @intFromFloat((1.0 - d) * 255.0 + 0.5);
                        self.putPixelAlpha(px, py, color, cov);
                    }
                }
            }
        }
    }

    pub fn fillCircle(self: *Gfx, cx: f32, cy: f32, radius: f32, color: u32) void {
        if (self.pixels == null or radius <= 0.0) return;
        const x0: i32 = @intFromFloat(@floor(cx - radius - 1.0));
        const x1: i32 = @intFromFloat(@ceil(cx + radius + 1.0));
        const y0: i32 = @intFromFloat(@floor(cy - radius - 1.0));
        const y1: i32 = @intFromFloat(@ceil(cy + radius + 1.0));
        var py = y0;
        while (py <= y1) : (py += 1) {
            const dy = (@as(f32, @floatFromInt(py)) + 0.5) - cy;
            var px = x0;
            while (px <= x1) : (px += 1) {
                const dx = (@as(f32, @floatFromInt(px)) + 0.5) - cx;
                const dist = @sqrt(dx * dx + dy * dy) - radius;
                if (dist <= -0.5) {
                    self.putPixelAlpha(px, py, color, 255);
                } else if (dist < 0.5) {
                    const cov: u32 = @intFromFloat((0.5 - dist) * 255.0 + 0.5);
                    self.putPixelAlpha(px, py, color, cov);
                }
            }
        }
    }

    pub fn drawLine(self: *Gfx, x0: f32, y0: f32, x1: f32, y1: f32, thickness: f32, color: u32) void {
        if (self.pixels == null) return;
        const half = thickness * 0.5;
        const pad = half + 1.2;
        const minx: i32 = @intFromFloat(@floor(@min(x0, x1) - pad));
        const maxx: i32 = @intFromFloat(@ceil(@max(x0, x1) + pad));
        const miny: i32 = @intFromFloat(@floor(@min(y0, y1) - pad));
        const maxy: i32 = @intFromFloat(@ceil(@max(y0, y1) + pad));

        const vx = x1 - x0;
        const vy = y1 - y0;
        const v2 = vx * vx + vy * vy;

        var py = miny;
        while (py <= maxy) : (py += 1) {
            const ppy = @as(f32, @floatFromInt(py)) + 0.5;
            var px = minx;
            while (px <= maxx) : (px += 1) {
                const ppx = @as(f32, @floatFromInt(px)) + 0.5;
                var t: f32 = if (v2 > 1e-6) ((ppx - x0) * vx + (ppy - y0) * vy) / v2 else 0.0;
                t = std.math.clamp(t, 0.0, 1.0);
                const dx = ppx - (x0 + t * vx);
                const dy = ppy - (y0 + t * vy);
                const dist = @sqrt(dx * dx + dy * dy) - half;
                if (dist <= -0.5) {
                    self.putPixelAlpha(px, py, color, 255);
                } else if (dist < 0.5) {
                    const cov: u32 = @intFromFloat((0.5 - dist) * 255.0 + 0.5);
                    self.putPixelAlpha(px, py, color, cov);
                }
            }
        }
    }

    pub fn drawIcon(self: *Gfx, icon: Icon, x: i32, y: i32, size: i32, color: u32) void {
        const s: f32 = @floatFromInt(size);
        const fx: f32 = @floatFromInt(x);
        const fy: f32 = @floatFromInt(y);
        const t: f32 = @max(1.4, s * 0.11);

        switch (icon) {
            .brand => {
                const bw = s * 0.19;
                const gap = s * 0.28;
                const skew = s * 0.12;
                const cx = fx + s * 0.5;
                const cy = fy + s * 0.5;
                self.drawLine(cx - gap + skew * 0.5, cy - s * 0.22, cx - gap - skew * 0.5, cy + s * 0.22, bw, color);
                self.drawLine(cx + skew, cy - s * 0.42, cx - skew, cy + s * 0.42, bw, color);
                self.drawLine(cx + gap + skew * 0.7, cy - s * 0.30, cx + gap - skew * 0.7, cy + s * 0.30, bw, color);
            },
            .sidebar => {
                self.strokeRRect(x + 1, y + 2, size - 2, size - 4, 2.5, color);
                const div_x = x + @as(i32, @intFromFloat(s * 0.36));
                self.fillRect(div_x, y + 3, 1, size - 6, color);
            },
            .plus => {
                const m = s * 0.22;
                self.drawLine(fx + s * 0.5, fy + m, fx + s * 0.5, fy + s - m, t, color);
                self.drawLine(fx + m, fy + s * 0.5, fx + s - m, fy + s * 0.5, t, color);
            },
            .trash => {
                self.drawLine(fx + s * 0.18, fy + s * 0.26, fx + s * 0.82, fy + s * 0.26, t, color);
                self.drawLine(fx + s * 0.38, fy + s * 0.16, fx + s * 0.62, fy + s * 0.16, t, color);
                self.drawLine(fx + s * 0.26, fy + s * 0.28, fx + s * 0.30, fy + s * 0.84, t, color);
                self.drawLine(fx + s * 0.74, fy + s * 0.28, fx + s * 0.70, fy + s * 0.84, t, color);
                self.drawLine(fx + s * 0.30, fy + s * 0.84, fx + s * 0.70, fy + s * 0.84, t, color);
                self.drawLine(fx + s * 0.43, fy + s * 0.42, fx + s * 0.44, fy + s * 0.70, t * 0.85, color);
                self.drawLine(fx + s * 0.57, fy + s * 0.42, fx + s * 0.56, fy + s * 0.70, t * 0.85, color);
            },
            .key => {
                const cx = fx + s * 0.34;
                const cy = fy + s * 0.5;
                const r = s * 0.20;
                for (0..12) |i| {
                    const a0 = @as(f32, @floatFromInt(i)) * (6.283185 / 12.0);
                    const a1 = @as(f32, @floatFromInt(i + 1)) * (6.283185 / 12.0);
                    self.drawLine(cx + @cos(a0) * r, cy + @sin(a0) * r, cx + @cos(a1) * r, cy + @sin(a1) * r, t * 0.9, color);
                }
                self.drawLine(cx + r, cy, fx + s * 0.88, cy, t, color);
                self.drawLine(fx + s * 0.72, cy, fx + s * 0.72, cy + s * 0.16, t, color);
                self.drawLine(fx + s * 0.86, cy, fx + s * 0.86, cy + s * 0.14, t, color);
            },
            .send => {
                const cx = fx + s * 0.5;
                self.drawLine(cx, fy + s * 0.22, cx, fy + s * 0.78, t * 1.15, color);
                self.drawLine(cx, fy + s * 0.22, fx + s * 0.26, fy + s * 0.46, t * 1.15, color);
                self.drawLine(cx, fy + s * 0.22, fx + s * 0.74, fy + s * 0.46, t * 1.15, color);
            },
            .stop => {
                const p: i32 = @intFromFloat(s * 0.26);
                self.fillRRect(x + p, y + p, size - 2 * p, size - 2 * p, 2.5, color);
            },
            .copy => {
                const d: i32 = @intFromFloat(s * 0.16);
                const bw: i32 = @intFromFloat(s * 0.56);
                const bh: i32 = @intFromFloat(s * 0.62);
                self.strokeRRect(x + d + @as(i32, @intFromFloat(s * 0.14)), y + @as(i32, @intFromFloat(s * 0.12)), bw, bh, 2.0, color);
                self.strokeRRect(x + @as(i32, @intFromFloat(s * 0.14)), y + d + @as(i32, @intFromFloat(s * 0.14)), bw, bh, 2.0, color);
            },
            .check => {
                self.drawLine(fx + s * 0.20, fy + s * 0.52, fx + s * 0.42, fy + s * 0.74, t * 1.1, color);
                self.drawLine(fx + s * 0.42, fy + s * 0.74, fx + s * 0.82, fy + s * 0.28, t * 1.1, color);
            },
            .chevron_down => {
                self.drawLine(fx + s * 0.24, fy + s * 0.38, fx + s * 0.50, fy + s * 0.64, t, color);
                self.drawLine(fx + s * 0.50, fy + s * 0.64, fx + s * 0.76, fy + s * 0.38, t, color);
            },
            .close => {
                const m = s * 0.26;
                self.drawLine(fx + m, fy + m, fx + s - m, fy + s - m, t, color);
                self.drawLine(fx + s - m, fy + m, fx + m, fy + s - m, t, color);
            },
            .eye => {
                const cy = fy + s * 0.5;
                self.drawLine(fx + s * 0.14, cy, fx + s * 0.50, fy + s * 0.26, t * 0.9, color);
                self.drawLine(fx + s * 0.50, fy + s * 0.26, fx + s * 0.86, cy, t * 0.9, color);
                self.drawLine(fx + s * 0.14, cy, fx + s * 0.50, fy + s * 0.74, t * 0.9, color);
                self.drawLine(fx + s * 0.50, fy + s * 0.74, fx + s * 0.86, cy, t * 0.9, color);
                self.fillCircle(fx + s * 0.50, cy, s * 0.12, color);
            },
        }
    }

    // ---- Text ----
    pub fn fontMetrics(self: *Gfx, style: FontStyle, size_px: i32) FontMetrics {
        if (self.getOrCreateFont(0, style, size_px)) |cf| return cf.metrics;
        return .{
            .ascent = size_px,
            .descent = @divTrunc(size_px, 4),
            .line_height = @intFromFloat(@as(f32, @floatFromInt(size_px)) * 1.45),
        };
    }

    pub fn charAdvance(self: *Gfx, style: FontStyle, size_px: i32, cp: u32) i32 {
        if (cp == '\t') {
            const sp = self.getGlyph(style, size_px, ' ');
            const adv: i32 = if (sp) |g| g.advance else @divTrunc(size_px, 2);
            return adv * 4;
        }
        const ge = self.getGlyph(style, size_px, cp);
        return if (ge) |g| g.advance else @divTrunc(size_px, 2);
    }

    pub fn textWidth(self: *Gfx, style: FontStyle, size_px: i32, s: []const u8) i32 {
        var pos: usize = 0;
        var w: i32 = 0;
        while (pos < s.len) {
            const d = str.utf8Decode(s[pos..]);
            pos += d.len;
            if (d.cp == '\n' or d.cp == '\r') continue;
            w += self.charAdvance(style, size_px, d.cp);
        }
        return w;
    }

    pub fn drawText(self: *Gfx, x: i32, baseline_y: i32, style: FontStyle, size_px: i32, color: u32, s: []const u8) i32 {
        const pix = self.pixels orelse return 0;
        if (s.len == 0) return 0;
        const c = self.clip_stack[self.clip_top];
        const ca = (color >> 24) & 0xFF;
        if (ca == 0) return self.textWidth(style, size_px, s);

        var pen_x = x;
        const clip_x1 = c.x + c.w;
        const clip_y1 = c.y + c.h;
        const stride: usize = @intCast(self.w);

        var pos: usize = 0;
        while (pos < s.len) {
            const d = str.utf8Decode(s[pos..]);
            pos += d.len;
            if (d.cp == '\n' or d.cp == '\r') continue;
            if (d.cp == '\t') {
                pen_x += self.charAdvance(style, size_px, '\t');
                continue;
            }
            const ge = self.getGlyph(style, size_px, d.cp) orelse continue;

            if (ge.bitmap) |bm| {
                if (ge.width > 0 and ge.height > 0) {
                    const gx0 = pen_x + ge.bearing_x;
                    const gy0 = baseline_y - ge.bearing_y;
                    const gx1 = gx0 + @as(i32, ge.width);
                    const gy1 = gy0 + @as(i32, ge.height);

                    const sx0 = @max(gx0, c.x);
                    const sy0 = @max(gy0, c.y);
                    const sx1 = @min(gx1, clip_x1);
                    const sy1 = @min(gy1, clip_y1);

                    if (sx0 < sx1 and sy0 < sy1) {
                        const count: usize = @intCast(sx1 - sx0);
                        const gw: usize = ge.width;
                        const x_off: usize = @intCast(sx0 - gx0);
                        var py = sy0;
                        while (py < sy1) : (py += 1) {
                            const src = bm + @as(usize, @intCast(py - gy0)) * gw + x_off;
                            const dst = pix + @as(usize, @intCast(py)) * stride + @as(usize, @intCast(sx0));
                            if (ca == 255) {
                                for (0..count) |i| {
                                    const a: u32 = src[i];
                                    if (a != 0) dst[i] = blendPixel(dst[i], color, a);
                                }
                            } else {
                                for (0..count) |i| {
                                    const a: u32 = (@as(u32, src[i]) * ca + 127) / 255;
                                    if (a != 0) dst[i] = blendPixel(dst[i], color, a);
                                }
                            }
                        }
                    }
                }
            }
            pen_x += ge.advance;
        }
        return pen_x - x;
    }

    pub fn drawTextEllipsize(self: *Gfx, x: i32, baseline_y: i32, max_w: i32, style: FontStyle, size_px: i32, color: u32, s: []const u8) void {
        if (s.len == 0 or max_w <= 0) return;
        const full_w = self.textWidth(style, size_px, s);
        if (full_w <= max_w) {
            _ = self.drawText(x, baseline_y, style, size_px, color, s);
            return;
        }
        const ell_w = self.charAdvance(style, size_px, 0x2026);
        const limit = max_w - ell_w;
        if (limit <= 0) return;

        var pos: usize = 0;
        var w: i32 = 0;
        while (pos < s.len) {
            const d = str.utf8Decode(s[pos..]);
            const cw = self.charAdvance(style, size_px, d.cp);
            if (w + cw > limit) break;
            w += cw;
            pos += d.len;
        }
        const drawn = self.drawText(x, baseline_y, style, size_px, color, s[0..pos]);
        _ = self.drawText(x + drawn, baseline_y, style, size_px, color, "\xE2\x80\xA6");
    }
};
