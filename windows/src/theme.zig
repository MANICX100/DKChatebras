const std = @import("std");
const win = @import("win32.zig");

const Palette = struct {
    accent: u32,
    accent_hover: u32,
    bg: u32,
    border: u32,
    border_soft: u32,
    button_border_hover: u32,
    card: u32,
    card_hover: u32,
    code_blk_bd: u32,
    code_blk_bg: u32,
    code_pill_bd: u32,
    code_pill_bg: u32,
    composer: u32,
    danger: u32,
    danger_hover: u32,
    disabled: u32,
    history_active: u32,
    history_hover: u32,
    hr_line: u32,
    input_bg: u32,
    menu: u32,
    modal: u32,
    scroll_hover: u32,
    scroll_thumb: u32,
    selected: u32,
    send_disabled: u32,
    sidebar_bg: u32,
    success: u32,
    suggestion_border_hover: u32,
    tbl_bg: u32,
    tbl_hdr: u32,
    tbl_line: u32,
    text: u32,
    text_body: u32,
    text_code: u32,
    text_code_blk: u32,
    text_dim: u32,
    text_heading: u32,
    text_lang: u32,
    text_link: u32,
    text_quote: u32,
    text_sub: u32,
    toast: u32,
    topbar_bg: u32,
    user_border: u32,
    user_card: u32,
};

const dark = Palette{
    .accent = 0xffff5b38,
    .accent_hover = 0xffff7152,
    .bg = 0xff080b0f,
    .border = 0xff1e2630,
    .border_soft = 0xff161c24,
    .button_border_hover = 0xff384452,
    .card = 0xff11161d,
    .card_hover = 0xff171e27,
    .code_blk_bd = 0xff1e2630,
    .code_blk_bg = 0xff090d11,
    .code_pill_bd = 0xff26303c,
    .code_pill_bg = 0xff161d26,
    .composer = 0xff0f141b,
    .danger = 0xffe04f4f,
    .danger_hover = 0xfff05c5c,
    .disabled = 0xff38404a,
    .history_active = 0xff161d26,
    .history_hover = 0xff11171e,
    .hr_line = 0xff28313c,
    .input_bg = 0xff0a0e13,
    .menu = 0xff121820,
    .modal = 0xff10151c,
    .scroll_hover = 0xff485666,
    .scroll_thumb = 0xff303a46,
    .selected = 0xff181f29,
    .send_disabled = 0xff1c232c,
    .sidebar_bg = 0xff0c1015,
    .success = 0xff64d795,
    .suggestion_border_hover = 0xff3e4a58,
    .tbl_bg = 0xff0c1016,
    .tbl_hdr = 0xff161c25,
    .tbl_line = 0xff242d38,
    .text = 0xfff1f4f7,
    .text_body = 0xffdce2e9,
    .text_code = 0xfff2c0b5,
    .text_code_blk = 0xffd8e0e8,
    .text_dim = 0xff5c6876,
    .text_heading = 0xfff4f7fa,
    .text_lang = 0xff7a8898,
    .text_link = 0xffff8a70,
    .text_quote = 0xff98a4b3,
    .text_sub = 0xff8e9aa8,
    .toast = 0xff19212c,
    .topbar_bg = 0xff0a0e13,
    .user_border = 0xff3a2524,
    .user_card = 0xff181418,
};

const light = Palette{
    .accent = 0xffc63716,
    .accent_hover = 0xffa82b0d,
    .bg = 0xfffafbfc,
    .border = 0xffcbd4df,
    .border_soft = 0xffdfe5ec,
    .button_border_hover = 0xff99aabd,
    .card = 0xffffffff,
    .card_hover = 0xffe7edf4,
    .code_blk_bd = 0xffcbd4df,
    .code_blk_bg = 0xfff3f6fa,
    .code_pill_bd = 0xffcfd9e5,
    .code_pill_bg = 0xffeef2f7,
    .composer = 0xffffffff,
    .danger = 0xffbb3038,
    .danger_hover = 0xff9f2029,
    .disabled = 0xff97a4b4,
    .history_active = 0xffdbe4ef,
    .history_hover = 0xffe6ecf3,
    .hr_line = 0xffc7d1dd,
    .input_bg = 0xfff6f8fb,
    .menu = 0xffffffff,
    .modal = 0xffffffff,
    .scroll_hover = 0xff7b8da2,
    .scroll_thumb = 0xffa7b4c4,
    .selected = 0xffe1e9f3,
    .send_disabled = 0xffe1e7ef,
    .sidebar_bg = 0xfff0f3f7,
    .success = 0xff147546,
    .suggestion_border_hover = 0xff97a8bd,
    .tbl_bg = 0xffffffff,
    .tbl_hdr = 0xffeaf0f6,
    .tbl_line = 0xffcdd7e3,
    .text = 0xff182231,
    .text_body = 0xff253347,
    .text_code = 0xff943218,
    .text_code_blk = 0xff253347,
    .text_dim = 0xff596a7e,
    .text_heading = 0xff111b29,
    .text_lang = 0xff54657a,
    .text_link = 0xffad3012,
    .text_quote = 0xff46596e,
    .text_sub = 0xff47586b,
    .toast = 0xffe4ebf4,
    .topbar_bg = 0xffffffff,
    .user_border = 0xfff2c4b6,
    .user_card = 0xfffff2ed,
};

pub var colors: *const Palette = &dark;

const wide = std.unicode.utf8ToUtf16LeStringLiteral;
const hkcu: usize = 0xffffffff80000001;
const app_key = wide("Software\\DKChatebras");
const personalize = wide("Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize");

extern "advapi32" fn RegGetValueW(usize, win.LPCWSTR, win.LPCWSTR, u32, ?*u32, *u32, *u32) callconv(.winapi) i32;
extern "advapi32" fn RegSetKeyValueW(usize, win.LPCWSTR, win.LPCWSTR, u32, *const u32, u32) callconv(.winapi) i32;

pub const Mode = enum(u32) {
    light,
    dark,
    system,

    pub fn usesLight(self: Mode, system_light: bool) bool {
        return self == .light or (self == .system and system_light);
    }
};

fn read(key: win.LPCWSTR, name: win.LPCWSTR) ?u32 {
    var value: u32 = 0;
    var size: u32 = @sizeOf(u32);
    if (RegGetValueW(hkcu, key, name, 0x10, null, &value, &size) != 0 or size != 4) return null;
    return value;
}

pub fn load() Mode {
    return std.enums.fromInt(Mode, read(app_key, wide("Theme")) orelse return .system) orelse .system;
}

pub fn save(mode: Mode) bool {
    const value = @intFromEnum(mode);
    return RegSetKeyValueW(hkcu, app_key, wide("Theme"), 4, &value, 4) == 0;
}

pub fn apply(hwnd: win.HWND, mode: Mode) void {
    const system_light = mode == .system and (read(personalize, wide("AppsUseLightTheme")) orelse 0) == 1;
    const use_light = mode.usesLight(system_light);
    colors = if (use_light) &light else &dark;
    win.setWindowTheme(hwnd, use_light);
}
