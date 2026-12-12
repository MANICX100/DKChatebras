const std = @import("std");
const gfx = @import("gfx.zig");
const md = @import("markdown.zig");
const str = @import("str.zig");

const BODY_FONT_PX: i32 = 15;
const CODE_FONT_PX: i32 = 13;
const TABLE_FONT_PX: i32 = 13;

const COL_TEXT_BODY = gfx.rgb(220, 226, 233);
const COL_TEXT_HEADING = gfx.rgb(244, 247, 250);
const COL_TEXT_QUOTE = gfx.rgb(152, 164, 179);
const COL_TEXT_LINK = gfx.rgb(255, 138, 112);
const COL_TEXT_CODE = gfx.rgb(242, 192, 181);
const COL_TEXT_CODE_BLK = gfx.rgb(216, 224, 232);
const COL_TEXT_LANG = gfx.rgb(122, 136, 152);
const COL_CODE_PILL_BG = gfx.rgb(22, 29, 38);
const COL_CODE_PILL_BD = gfx.rgb(38, 48, 60);
const COL_CODE_BLK_BG = gfx.rgb(9, 13, 17);
const COL_CODE_BLK_BD = gfx.rgb(30, 38, 48);
const COL_QUOTE_BAR = gfx.rgb(255, 91, 56);
const COL_HR_LINE = gfx.rgb(40, 49, 60);
const COL_TBL_BG = gfx.rgb(12, 16, 22);
const COL_TBL_HDR_BG = gfx.rgb(22, 28, 37);
const COL_TBL_LINE = gfx.rgb(36, 45, 56);
const COL_SEL_BG = gfx.rgba(255, 91, 56, 78);
const COL_ACCENT = gfx.rgb(255, 91, 56);

pub const BoxKind = enum {
    code_bg,
    quote_bar,
    hr,
    table_bg,
    table_header,
    table_hline,
    table_vline,
};

pub const VisBox = struct {
    kind: BoxKind,
    x: i32,
    y: i32,
    w: i32,
    h: i32,
    lang_off: u32 = 0,
    lang_len: u32 = 0,
};

pub const VisLine = struct {
    x: i32,
    y: i32,
    w: i32,
    h: i32,
    baseline: i32,
    start: u32,
    end: u32,
    font_size: u16,
    base_flags: u32,
};

pub const MsgLayout = struct {
    cached_width: i32 = 0,
    cached_dpi: u32 = 0,
    total_height: i32 = 0,
    lines: std.ArrayListUnmanaged(VisLine) = .empty,
    boxes: std.ArrayListUnmanaged(VisBox) = .empty,

    pub fn clear(self: *MsgLayout) void {
        self.lines.clearRetainingCapacity();
        self.boxes.clearRetainingCapacity();
        self.total_height = 0;
        self.cached_width = 0;
    }

    pub fn deinit(self: *MsgLayout, alloc: std.mem.Allocator) void {
        self.lines.deinit(alloc);
        self.boxes.deinit(alloc);
    }
};

inline fn sc(v: i32, dpi: u32) i32 {
    return @divTrunc(v * @as(i32, @intCast(dpi)) + 48, 96);
}

fn styleForFlags(flags: u32) gfx.FontStyle {
    const bold = (flags & (md.SPAN_STRONG | md.SPAN_H1 | md.SPAN_H2 | md.SPAN_H3 |
        md.SPAN_H4 | md.SPAN_H5 | md.SPAN_H6 | md.SPAN_TABLE_HEADER)) != 0;
    const italic = (flags & (md.SPAN_EMPHASIS | md.SPAN_QUOTE)) != 0;
    const mono = (flags & (md.SPAN_CODE | md.SPAN_CODE_BLOCK)) != 0;
    if (mono) return if (bold) .mono_bold else .mono;
    if (bold and italic) return .bold_italic;
    if (bold) return .bold;
    if (italic) return .italic;
    return .regular;
}

fn fontSizeForFlags(flags: u32, base_size_dip: i32, dpi: u32) i32 {
    const dip: i32 = if ((flags & md.SPAN_H1) != 0)
        23
    else if ((flags & md.SPAN_H2) != 0)
        20
    else if ((flags & md.SPAN_H3) != 0)
        18
    else if ((flags & md.SPAN_H4) != 0)
        16
    else if ((flags & md.SPAN_H5) != 0)
        15
    else if ((flags & md.SPAN_H6) != 0)
        14
    else if ((flags & (md.SPAN_CODE | md.SPAN_CODE_BLOCK)) != 0)
        if (base_size_dip > 14) CODE_FONT_PX else base_size_dip - 1
    else
        base_size_dip;
    return sc(dip, dpi);
}

fn colorForFlags(flags: u32) u32 {
    if ((flags & md.SPAN_LINK) != 0) return COL_TEXT_LINK;
    if ((flags & md.SPAN_CODE) != 0) return COL_TEXT_CODE;
    if ((flags & md.SPAN_CODE_BLOCK) != 0) return COL_TEXT_CODE_BLK;
    if ((flags & (md.SPAN_H1 | md.SPAN_H2 | md.SPAN_H3 | md.SPAN_H4 | md.SPAN_H5 | md.SPAN_H6 | md.SPAN_TABLE_HEADER)) != 0)
        return COL_TEXT_HEADING;
    if ((flags & md.SPAN_QUOTE) != 0) return COL_TEXT_QUOTE;
    return COL_TEXT_BODY;
}

fn wrapRange(
    alloc: std.mem.Allocator,
    lay: *MsgLayout,
    g: *gfx.Gfx,
    doc: ?*const md.Doc,
    text: []const u8,
    start: u32,
    end: u32,
    x: i32,
    hang_x: i32,
    max_w_in: i32,
    base_font_dip: i32,
    base_flags: u32,
    dpi: u32,
    io_y: *i32,
) void {
    const max_w = @max(sc(32, dpi), max_w_in);
    const base_style = styleForFlags(base_flags);
    const fpx = fontSizeForFlags(base_flags, base_font_dip, dpi);
    const fm = g.fontMetrics(base_style, fpx);
    const lh = fm.line_height + sc(4, dpi);
    const pad_pill = sc(4, dpi);

    if (start >= end) {
        lay.lines.append(alloc, .{
            .x = x,
            .y = io_y.*,
            .w = 0,
            .h = lh,
            .baseline = fm.ascent + sc(2, dpi),
            .start = start,
            .end = start,
            .font_size = @intCast(base_font_dip),
            .base_flags = base_flags,
        }) catch {};
        io_y.* += lh;
        return;
    }

    var pos = start;
    var first_line = true;

    while (pos < end) {
        const lx = if (first_line) x else hang_x;
        const avail = @max(sc(32, dpi), max_w - (lx - x));

        const line_start = pos;
        var last_break: u32 = std.math.maxInt(u32);
        var last_break_w: i32 = 0;
        var cur_w: i32 = 0;
        var forced_nl = false;

        while (pos < end) {
            if (text[pos] == '\n') {
                forced_nl = true;
                break;
            }
            const d = str.utf8Decode(text[pos..end]);
            const fl = base_flags | (if (doc) |dd| dd.flagsAt(pos) else 0);
            const st = styleForFlags(fl);
            const csz = fontSizeForFlags(fl, base_font_dip, dpi);
            var cw = g.charAdvance(st, csz, d.cp);
            if ((fl & md.SPAN_CODE) != 0 and (fl & md.SPAN_CODE_BLOCK) == 0) {
                const prev_code = (pos > line_start) and (doc != null) and ((doc.?.flagsAt(pos - 1) & md.SPAN_CODE) != 0);
                const next_code = (pos + d.len < end) and (doc != null) and ((doc.?.flagsAt(pos + d.len) & md.SPAN_CODE) != 0);
                if (!prev_code) cw += pad_pill;
                if (!next_code) cw += pad_pill;
            }

            if (cur_w > 0 and cur_w + cw > avail) {
                if (last_break != std.math.maxInt(u32)) {
                    pos = last_break;
                    cur_w = last_break_w;
                }
                break;
            }
            cur_w += cw;
            pos += @intCast(d.len);
            if (d.cp == ' ' or d.cp == '\t') {
                last_break = pos;
                last_break_w = cur_w;
            }
        }

        var line_end = pos;
        if (line_end == line_start and pos < end and !forced_nl) {
            const d = str.utf8Decode(text[pos..end]);
            pos += @intCast(d.len);
            line_end = pos;
        }

        lay.lines.append(alloc, .{
            .x = lx,
            .y = io_y.*,
            .w = cur_w,
            .h = lh,
            .baseline = fm.ascent + sc(2, dpi),
            .start = line_start,
            .end = line_end,
            .font_size = @intCast(base_font_dip),
            .base_flags = base_flags,
        }) catch {};
        io_y.* += lh;
        first_line = false;

        if (forced_nl) {
            pos += 1;
        } else {
            while (pos < end and text[pos] == ' ') : (pos += 1) {}
        }
    }
}

fn layoutTable(
    alloc: std.mem.Allocator,
    lay: *MsgLayout,
    g: *gfx.Gfx,
    doc: *const md.Doc,
    blk: *const md.Block,
    max_w: i32,
    dpi: u32,
    io_y: *i32,
) void {
    const ncols: usize = @min(blk.num_cols, 32);
    const nrows: usize = blk.num_rows;
    if (ncols == 0 or nrows == 0) return;

    const pad_x = sc(10, dpi);
    const pad_y = sc(7, dpi);
    const tbl_font_px = sc(TABLE_FONT_PX, dpi);
    var col_w: [32]i32 = .{0} ** 32;
    var desired: [32]i32 = .{0} ** 32;
    var total_desired: i32 = 0;

    for (0..ncols) |c| {
        var max_cw = sc(48, dpi);
        for (0..nrows) |r| {
            const cell = doc.cells[blk.cell_start + r * blk.num_cols + c];
            const st: gfx.FontStyle = if (r == 0) .bold else .regular;
            var p: usize = cell.start;
            while (p <= cell.end) {
                const nl = if (p < cell.end) std.mem.indexOfScalarPos(u8, doc.text, p, '\n') else null;
                const le = if (nl) |n| @min(n, cell.end) else cell.end;
                const lw = g.textWidth(st, tbl_font_px, doc.text[p..le]) + pad_x * 2 + sc(4, dpi);
                if (lw > max_cw) max_cw = lw;
                if (nl == null or nl.? >= cell.end) break;
                p = nl.? + 1;
            }
        }
        desired[c] = max_cw;
        total_desired += max_cw;
    }

    var tbl_w = @min(total_desired, max_w);
    if (tbl_w < sc(120, dpi)) tbl_w = max_w;

    var sum_w: i32 = 0;
    for (0..ncols) |c| {
        if (total_desired <= max_w) {
            col_w[c] = desired[c];
        } else {
            const w: i32 = @intCast(@divTrunc(@as(i64, desired[c]) * tbl_w, total_desired));
            col_w[c] = @max(sc(44, dpi), w);
        }
        sum_w += col_w[c];
    }
    if (sum_w > max_w) {
        var rem = max_w;
        for (0..ncols) |c| {
            const w: i32 = if (c + 1 == ncols) rem else @divTrunc(col_w[c] * max_w, sum_w);
            col_w[c] = @max(sc(36, dpi), w);
            rem -= col_w[c];
        }
        tbl_w = max_w;
    } else {
        tbl_w = sum_w;
    }

    io_y.* += sc(6, dpi);
    const tbl_y0 = io_y.*;
    const bg_box_idx = lay.boxes.items.len;
    lay.boxes.append(alloc, .{ .kind = .table_bg, .x = 0, .y = tbl_y0, .w = tbl_w, .h = 0 }) catch return;

    var cur_y = tbl_y0;
    for (0..nrows) |r| {
        const row_y0 = cur_y;
        var max_row_y = row_y0 + pad_y;
        var cx: i32 = 0;
        var hdr_box_idx: usize = 0;
        if (r == 0) {
            hdr_box_idx = lay.boxes.items.len;
            lay.boxes.append(alloc, .{ .kind = .table_header, .x = 1, .y = row_y0 + 1, .w = tbl_w - 2, .h = 0 }) catch {};
        }
        const row_flags = md.SPAN_TABLE | (if (r == 0) md.SPAN_TABLE_HEADER else 0);
        for (0..ncols) |c| {
            const cell = doc.cells[blk.cell_start + r * blk.num_cols + c];
            var cy = row_y0 + pad_y;
            wrapRange(alloc, lay, g, doc, doc.text, cell.start, cell.end, cx + pad_x, cx + pad_x, col_w[c] - pad_x * 2, TABLE_FONT_PX, row_flags, dpi, &cy);
            if (cy > max_row_y) max_row_y = cy;
            cx += col_w[c];
        }
        cur_y = max_row_y + pad_y - sc(2, dpi);
        if (r == 0 and hdr_box_idx < lay.boxes.items.len) {
            lay.boxes.items[hdr_box_idx].h = cur_y - row_y0 - 1;
        }
        if (r + 1 < nrows) {
            lay.boxes.append(alloc, .{ .kind = .table_hline, .x = 1, .y = cur_y, .w = tbl_w - 2, .h = 1 }) catch {};
        }
    }

    const tbl_h = cur_y - tbl_y0;
    lay.boxes.items[bg_box_idx].h = tbl_h;

    var vx: i32 = 0;
    for (0..ncols - 1) |c| {
        vx += col_w[c];
        lay.boxes.append(alloc, .{ .kind = .table_vline, .x = vx, .y = tbl_y0 + 1, .w = 1, .h = tbl_h - 2 }) catch {};
    }

    io_y.* = cur_y + sc(8, dpi);
}

pub fn build(
    alloc: std.mem.Allocator,
    lay: *MsgLayout,
    g: *gfx.Gfx,
    doc_opt: ?*const md.Doc,
    plain_text: []const u8,
    max_width_in: i32,
    dpi: u32,
) void {
    lay.clear();
    const max_width = @max(sc(80, dpi), max_width_in);
    lay.cached_width = max_width;
    lay.cached_dpi = dpi;

    var y: i32 = 0;

    const doc = doc_opt orelse {
        wrapRange(alloc, lay, g, null, plain_text, 0, @intCast(plain_text.len), 0, 0, max_width, BODY_FONT_PX, 0, dpi, &y);
        lay.total_height = y;
        return;
    };

    for (doc.blocks) |*blk| {
        switch (blk.kind) {
            .empty => {
                if (y > 0) y += sc(8, dpi);
            },
            .heading => {
                const hflags = [6]u32{ md.SPAN_H1, md.SPAN_H2, md.SPAN_H3, md.SPAN_H4, md.SPAN_H5, md.SPAN_H6 };
                const lv: u8 = if (blk.level >= 1 and blk.level <= 6) blk.level else 1;
                if (y > 0) y += sc(if (lv <= 2) 12 else 8, dpi);
                wrapRange(alloc, lay, g, doc, doc.text, blk.start, blk.end, 0, 0, max_width, BODY_FONT_PX, hflags[lv - 1], dpi, &y);
                y += sc(4, dpi);
            },
            .code => {
                y += sc(6, dpi);
                const pad_x = sc(14, dpi);
                const pad_top = sc(if (blk.lang_len > 0) 28 else 11, dpi);
                const pad_bot = sc(11, dpi);
                const box_y0 = y;
                const box_idx = lay.boxes.items.len;
                lay.boxes.append(alloc, .{
                    .kind = .code_bg,
                    .x = 0,
                    .y = box_y0,
                    .w = max_width,
                    .h = 0,
                    .lang_off = blk.lang_off,
                    .lang_len = blk.lang_len,
                }) catch {};
                y += pad_top;
                if (blk.level > 0 and blk.end >= blk.start) {
                    wrapRange(alloc, lay, g, doc, doc.text, blk.start, blk.end, pad_x, pad_x, max_width - pad_x * 2, CODE_FONT_PX, md.SPAN_CODE_BLOCK, dpi, &y);
                } else {
                    const fm = g.fontMetrics(.mono, sc(CODE_FONT_PX, dpi));
                    y += fm.line_height + sc(2, dpi);
                }
                y += pad_bot;
                if (box_idx < lay.boxes.items.len) {
                    lay.boxes.items[box_idx].h = y - box_y0;
                }
                y += sc(6, dpi);
            },
            .quote => {
                const qy0 = y;
                const indent = sc(14 + (if (blk.level > 1) @as(i32, blk.level - 1) * 10 else 0), dpi);
                wrapRange(alloc, lay, g, doc, doc.text, blk.start, blk.end, indent, indent, max_width - indent, BODY_FONT_PX, md.SPAN_QUOTE, dpi, &y);
                lay.boxes.append(alloc, .{
                    .kind = .quote_bar,
                    .x = sc(2, dpi),
                    .y = qy0 + sc(2, dpi),
                    .w = @max(2, sc(3, dpi)),
                    .h = @max(1, (y - qy0) - sc(4, dpi)),
                }) catch {};
                y += sc(2, dpi);
            },
            .list => {
                const base_indent = sc(8 + @as(i32, blk.level) * 6, dpi);
                const hang = base_indent + sc(16, dpi);
                wrapRange(alloc, lay, g, doc, doc.text, blk.start, blk.end, base_indent, hang, max_width - base_indent, BODY_FONT_PX, md.SPAN_LIST, dpi, &y);
                y += sc(2, dpi);
            },
            .hr => {
                y += sc(10, dpi);
                lay.boxes.append(alloc, .{ .kind = .hr, .x = 0, .y = y, .w = max_width, .h = 1 }) catch {};
                y += sc(12, dpi);
            },
            .table => layoutTable(alloc, lay, g, doc, blk, max_width, dpi, &y),
            .paragraph => {
                wrapRange(alloc, lay, g, doc, doc.text, blk.start, blk.end, 0, 0, max_width, BODY_FONT_PX, 0, dpi, &y);
                y += sc(2, dpi);
            },
        }
    }

    if (y < sc(20, dpi)) y = sc(20, dpi);
    lay.total_height = y;
}

pub fn paint(
    g: *gfx.Gfx,
    lay: *const MsgLayout,
    doc: ?*const md.Doc,
    plain_text: []const u8,
    origin_x: i32,
    origin_y: i32,
    view_y0: i32,
    view_y1: i32,
    sel_start_in: usize,
    sel_end_in: usize,
    streaming_cursor: bool,
    dpi: u32,
) void {
    const text = if (doc) |d| d.text else plain_text;
    const sel_start = @min(sel_start_in, sel_end_in);
    const sel_end = @max(sel_start_in, sel_end_in);

    // 1. Container boxes
    for (lay.boxes.items) |b| {
        const by = origin_y + b.y;
        if (by + b.h < view_y0 or by > view_y1) continue;
        const bx = origin_x + b.x;
        switch (b.kind) {
            .code_bg => {
                const rad: f32 = @floatFromInt(sc(8, dpi));
                g.fillRRect(bx, by, b.w, b.h, rad, COL_CODE_BLK_BG);
                g.strokeRRect(bx, by, b.w, b.h, rad, COL_CODE_BLK_BD);
                if (doc) |d| {
                    if (b.lang_len > 0) {
                        _ = g.drawText(
                            bx + sc(14, dpi),
                            by + sc(18, dpi),
                            .mono_bold,
                            sc(11, dpi),
                            COL_TEXT_LANG,
                            d.urls[b.lang_off .. b.lang_off + b.lang_len],
                        );
                        g.fillRect(bx + 1, by + sc(23, dpi), b.w - 2, 1, gfx.rgb(22, 28, 36));
                    }
                }
            },
            .quote_bar => g.fillRRect(bx, by, b.w, b.h, 1.5, COL_QUOTE_BAR),
            .hr => g.fillRect(bx, by, b.w, 1, COL_HR_LINE),
            .table_bg => {
                const rad: f32 = @floatFromInt(sc(6, dpi));
                g.fillRRect(bx, by, b.w, b.h, rad, COL_TBL_BG);
                g.strokeRRect(bx, by, b.w, b.h, rad, COL_TBL_LINE);
            },
            .table_header => g.fillRect(bx, by, b.w, b.h, COL_TBL_HDR_BG),
            .table_hline, .table_vline => g.fillRect(bx, by, b.w, b.h, COL_TBL_LINE),
        }
    }

    // 2. Visible text lines
    var last_x = origin_x;
    var last_y = origin_y;
    var last_h = sc(18, dpi);
    const pad_pill = sc(4, dpi);

    for (lay.lines.items, 0..) |ln, i| {
        const ly = origin_y + ln.y;
        if (ly + ln.h < view_y0 or ly > view_y1) continue;

        var pen_x = origin_x + ln.x;
        const base_y = ly + ln.baseline;
        var pos: usize = ln.start;
        const end: usize = @min(ln.end, text.len);

        while (pos < end) {
            const fl = ln.base_flags | (if (doc) |d| d.flagsAt(pos) else 0);
            const in_sel = (sel_start < sel_end and pos >= sel_start and pos < sel_end);

            var run_end = pos;
            while (run_end < end) {
                const nfl = ln.base_flags | (if (doc) |d| d.flagsAt(run_end) else 0);
                const nsel = (sel_start < sel_end and run_end >= sel_start and run_end < sel_end);
                if (nfl != fl or nsel != in_sel) break;
                run_end += str.utf8Decode(text[run_end..end]).len;
            }

            const st = styleForFlags(fl);
            const fpx = fontSizeForFlags(fl, ln.font_size, dpi);
            const col = colorForFlags(fl);
            const is_inline_code = (fl & md.SPAN_CODE) != 0 and (fl & md.SPAN_CODE_BLOCK) == 0;
            const pad_l: i32 = if (is_inline_code) pad_pill else 0;
            const pad_r: i32 = if (is_inline_code) pad_pill else 0;

            const run_w = g.textWidth(st, fpx, text[pos..run_end]);

            if (in_sel) {
                g.fillRect(pen_x, ly + 1, run_w + pad_l + pad_r, ln.h - 2, COL_SEL_BG);
            } else if (is_inline_code) {
                const rad: f32 = @floatFromInt(sc(4, dpi));
                g.fillRRect(pen_x, ly + 2, run_w + pad_l + pad_r, ln.h - 4, rad, COL_CODE_PILL_BG);
                g.strokeRRect(pen_x, ly + 2, run_w + pad_l + pad_r, ln.h - 4, rad, COL_CODE_PILL_BD);
            }

            _ = g.drawText(pen_x + pad_l, base_y, st, fpx, col, text[pos..run_end]);

            if ((fl & md.SPAN_LINK) != 0) {
                g.fillRect(pen_x + pad_l, base_y + 2, run_w, 1, col);
            }
            if ((fl & md.SPAN_STRIKE) != 0) {
                const sy = base_y - @divTrunc(fpx * 3, 10);
                g.fillRect(pen_x + pad_l, sy, run_w, 1, col);
            }

            pen_x += run_w + pad_l + pad_r;
            pos = run_end;
        }

        if (i + 1 == lay.lines.items.len) {
            last_x = pen_x;
            last_y = ly;
            last_h = ln.h;
        }
    }

    if (streaming_cursor) {
        g.fillRRect(last_x + sc(3, dpi), last_y + sc(3, dpi), sc(7, dpi), @max(4, last_h - sc(6, dpi)), 2.0, COL_ACCENT);
    }
}

pub const HitResult = struct {
    byte_offset: usize,
    url: ?[]const u8,
};

pub fn hitTest(
    g: *gfx.Gfx,
    lay: *const MsgLayout,
    doc: ?*const md.Doc,
    plain_text: []const u8,
    rel_x: i32,
    rel_y: i32,
    dpi: u32,
) ?HitResult {
    if (lay.lines.items.len == 0) return null;
    const text = if (doc) |d| d.text else plain_text;

    var best: ?*const VisLine = null;
    for (lay.lines.items) |*ln| {
        if (rel_y >= ln.y and rel_y < ln.y + ln.h) {
            if (rel_x >= ln.x - sc(8, dpi) and rel_x <= ln.x + ln.w + sc(16, dpi)) {
                best = ln;
                break;
            }
            if (best == null or @abs(rel_x - ln.x) < @abs(rel_x - best.?.x)) {
                best = ln;
            }
        }
    }
    const ln = best orelse (if (rel_y < lay.lines.items[0].y) &lay.lines.items[0] else &lay.lines.items[lay.lines.items.len - 1]);

    var pen_x = ln.x;
    var pos: usize = ln.start;
    const end: usize = @min(ln.end, text.len);
    var hit: usize = pos;
    var out_url: ?[]const u8 = null;
    const pad_pill = sc(4, dpi);

    while (pos < end) {
        const d = str.utf8Decode(text[pos..end]);
        const fl = ln.base_flags | (if (doc) |dd| dd.flagsAt(pos) else 0);
        const st = styleForFlags(fl);
        const fpx = fontSizeForFlags(fl, ln.font_size, dpi);
        var cw = g.charAdvance(st, fpx, d.cp);
        if ((fl & md.SPAN_CODE) != 0 and (fl & md.SPAN_CODE_BLOCK) == 0) {
            const prev_code = (pos > ln.start) and (doc != null) and ((doc.?.flagsAt(pos - 1) & md.SPAN_CODE) != 0);
            const next_code = (pos + d.len < end) and (doc != null) and ((doc.?.flagsAt(pos + d.len) & md.SPAN_CODE) != 0);
            if (!prev_code) cw += pad_pill;
            if (!next_code) cw += pad_pill;
        }
        if (rel_x < pen_x + @divTrunc(cw, 2)) {
            hit = pos;
            if (doc) |dd| {
                if (rel_x >= pen_x and rel_y >= ln.y and rel_y < ln.y + ln.h) {
                    out_url = dd.linkAt(pos);
                }
            }
            return .{ .byte_offset = hit, .url = out_url };
        }
        if (doc) |dd| {
            if (rel_x >= pen_x and rel_x < pen_x + cw and rel_y >= ln.y and rel_y < ln.y + ln.h) {
                out_url = dd.linkAt(pos);
            }
        }
        pen_x += cw;
        pos += d.len;
        hit = pos;
    }

    return .{ .byte_offset = hit, .url = out_url };
}
