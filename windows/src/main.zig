const win = @import("win32.zig");
const ui = @import("ui.zig");

pub export fn wWinMain(
    hInstance: ?win.HINSTANCE,
    _: ?win.HINSTANCE,
    _: [*:0]u16,
    nCmdShow: win.INT,
) callconv(.winapi) win.INT {
    return ui.run(hInstance, nCmdShow);
}
