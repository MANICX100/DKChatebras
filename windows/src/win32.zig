const std = @import("std");

pub const BOOL = i32;
pub const TRUE: BOOL = 1;
pub const FALSE: BOOL = 0;
pub const BYTE = u8;
pub const WORD = u16;
pub const DWORD = u32;
pub const UINT = u32;
pub const INT = i32;
pub const LONG = i32;
pub const ULONG = u32;
pub const WPARAM = usize;
pub const LPARAM = isize;
pub const LRESULT = isize;
pub const ATOM = u16;
pub const COLORREF = u32;
pub const HANDLE = *anyopaque;
pub const HINSTANCE = *anyopaque;
pub const HMODULE = *anyopaque;
pub const HWND = *anyopaque;
pub const HDC = *anyopaque;
pub const HGDIOBJ = *anyopaque;
pub const HBITMAP = *anyopaque;
pub const HFONT = *anyopaque;
pub const HBRUSH = *anyopaque;
pub const HICON = *anyopaque;
pub const HCURSOR = *anyopaque;
pub const HMENU = *anyopaque;
pub const HGLOBAL = *anyopaque;
pub const HINTERNET = *anyopaque;
pub const LPCWSTR = [*:0]const u16;
pub const LPWSTR = [*:0]u16;
pub const LPCSTR = [*:0]const u8;
pub const FARPROC = *const anyopaque;

pub const INVALID_HANDLE_VALUE: HANDLE = @ptrFromInt(@as(usize, @bitCast(@as(isize, -1))));
pub const INFINITE: DWORD = 0xFFFFFFFF;
pub const GDI_ERROR: DWORD = 0xFFFFFFFF;

// Window styles & messages
pub const CS_HREDRAW: UINT = 0x0002;
pub const CS_VREDRAW: UINT = 0x0001;
pub const CS_OWNDC: UINT = 0x0020;

pub const WS_OVERLAPPED: DWORD = 0x00000000;
pub const WS_CAPTION: DWORD = 0x00C00000;
pub const WS_SYSMENU: DWORD = 0x00080000;
pub const WS_THICKFRAME: DWORD = 0x00040000;
pub const WS_MINIMIZEBOX: DWORD = 0x00020000;
pub const WS_MAXIMIZEBOX: DWORD = 0x00010000;
pub const WS_OVERLAPPEDWINDOW: DWORD = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX;
pub const WS_EX_APPWINDOW: DWORD = 0x00040000;

pub const CW_USEDEFAULT: INT = @bitCast(@as(u32, 0x80000000));
pub const SW_SHOW: INT = 5;
pub const SW_SHOWNORMAL: INT = 1;

pub const SWP_NOZORDER: UINT = 0x0004;
pub const SWP_NOACTIVATE: UINT = 0x0010;

pub const GWLP_USERDATA: INT = -21;

pub const WM_CREATE: UINT = 0x0001;
pub const WM_DESTROY: UINT = 0x0002;
pub const WM_SIZE: UINT = 0x0005;
pub const WM_SETFOCUS: UINT = 0x0007;
pub const WM_KILLFOCUS: UINT = 0x0008;
pub const WM_PAINT: UINT = 0x000F;
pub const WM_CLOSE: UINT = 0x0010;
pub const WM_QUIT: UINT = 0x0012;
pub const WM_ERASEBKGND: UINT = 0x0014;
pub const WM_SETCURSOR: UINT = 0x0020;
pub const WM_GETMINMAXINFO: UINT = 0x0024;
pub const WM_NCCREATE: UINT = 0x0081;
pub const WM_KEYDOWN: UINT = 0x0100;
pub const WM_KEYUP: UINT = 0x0101;
pub const WM_CHAR: UINT = 0x0102;
pub const WM_SYSKEYDOWN: UINT = 0x0104;
pub const WM_TIMER: UINT = 0x0113;
pub const WM_MOUSEMOVE: UINT = 0x0200;
pub const WM_LBUTTONDOWN: UINT = 0x0201;
pub const WM_LBUTTONUP: UINT = 0x0202;
pub const WM_MOUSEWHEEL: UINT = 0x020A;
pub const WM_CAPTURECHANGED: UINT = 0x0215;
pub const WM_DPICHANGED: UINT = 0x02E0;
pub const WM_APP: UINT = 0x8000;

pub const HTCLIENT: u16 = 1;
pub const WHEEL_DELTA: i32 = 120;

// Virtual keys
pub const VK_BACK: WPARAM = 0x08;
pub const VK_TAB: WPARAM = 0x09;
pub const VK_RETURN: WPARAM = 0x0D;
pub const VK_SHIFT: WPARAM = 0x10;
pub const VK_CONTROL: WPARAM = 0x11;
pub const VK_MENU: WPARAM = 0x12;
pub const VK_ESCAPE: WPARAM = 0x1B;
pub const VK_PRIOR: WPARAM = 0x21; // PageUp
pub const VK_NEXT: WPARAM = 0x22; // PageDown
pub const VK_END: WPARAM = 0x23;
pub const VK_HOME: WPARAM = 0x24;
pub const VK_LEFT: WPARAM = 0x25;
pub const VK_UP: WPARAM = 0x26;
pub const VK_RIGHT: WPARAM = 0x27;
pub const VK_DOWN: WPARAM = 0x28;
pub const VK_DELETE: WPARAM = 0x2E;

// Cursors / Icons
pub const LPCWSTR_RES = [*:0]align(1) const u16;
pub const IDC_ARROW: LPCWSTR_RES = @ptrFromInt(32512);
pub const IDC_IBEAM: LPCWSTR_RES = @ptrFromInt(32513);
pub const IDC_HAND: LPCWSTR_RES = @ptrFromInt(32649);
pub const IDI_APPLICATION: LPCWSTR_RES = @ptrFromInt(32512);

// Clipboard / Memory
pub const CF_UNICODETEXT: UINT = 13;
pub const GMEM_MOVEABLE: UINT = 0x0002;

// GDI
pub const SRCCOPY: DWORD = 0x00CC0020;
pub const BI_RGB: DWORD = 0;
pub const DIB_RGB_COLORS: UINT = 0;
pub const LOGPIXELSX: INT = 88;
pub const TRANSPARENT: INT = 1;
pub const DEFAULT_CHARSET: DWORD = 1;
pub const OUT_TT_PRECIS: DWORD = 4;
pub const CLIP_DEFAULT_PRECIS: DWORD = 0;
pub const ANTIALIASED_QUALITY: DWORD = 4;
pub const DEFAULT_PITCH: DWORD = 0;
pub const FW_NORMAL: INT = 400;
pub const FW_BOLD: INT = 700;
pub const GGO_METRICS: UINT = 0;
pub const GGO_GRAY8_BITMAP: UINT = 6;
pub const GGI_MARK_NONEXISTING_GLYPHS: DWORD = 0x0001;
pub const ETO_OPAQUE: UINT = 0x0002;

// File / IO
pub const GENERIC_READ: DWORD = 0x80000000;
pub const GENERIC_WRITE: DWORD = 0x40000000;
pub const FILE_SHARE_READ: DWORD = 0x00000001;
pub const FILE_SHARE_WRITE: DWORD = 0x00000002;
pub const FILE_SHARE_DELETE: DWORD = 0x00000004;
pub const CREATE_ALWAYS: DWORD = 2;
pub const OPEN_EXISTING: DWORD = 3;
pub const FILE_ATTRIBUTE_NORMAL: DWORD = 0x00000080;
pub const FILE_ATTRIBUTE_DIRECTORY: DWORD = 0x00000010;
pub const MOVEFILE_REPLACE_EXISTING: DWORD = 0x00000001;
pub const MOVEFILE_WRITE_THROUGH: DWORD = 0x00000008;
pub const ERROR_FILE_NOT_FOUND: DWORD = 2;
pub const ERROR_PATH_NOT_FOUND: DWORD = 3;
pub const ERROR_ALREADY_EXISTS: DWORD = 183;
pub const CP_UTF8: UINT = 65001;

// Heap
pub const HEAP_ZERO_MEMORY: DWORD = 0x00000008;

// DPAPI
pub const CRYPTPROTECT_UI_FORBIDDEN: DWORD = 0x1;

// WinHTTP
pub const WINHTTP_ACCESS_TYPE_DEFAULT_PROXY: DWORD = 0;
pub const WINHTTP_FLAG_SECURE: DWORD = 0x00800000;
pub const INTERNET_DEFAULT_HTTPS_PORT: u16 = 443;
pub const WINHTTP_OPTION_SECURE_PROTOCOLS: DWORD = 84;
pub const WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2: DWORD = 0x00000800;
pub const WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3: DWORD = 0x00002000;
pub const WINHTTP_QUERY_STATUS_CODE: DWORD = 19;
pub const WINHTTP_QUERY_FLAG_NUMBER: DWORD = 0x20000000;
pub const WINHTTP_NO_ADDITIONAL_HEADERS: ?LPCWSTR = null;
pub const WINHTTP_NO_HEADER_INDEX: ?*DWORD = null;

// Structs
pub const POINT = extern struct {
    x: LONG,
    y: LONG,
};

pub const SIZE = extern struct {
    cx: LONG,
    cy: LONG,
};

pub const RECT = extern struct {
    left: LONG,
    top: LONG,
    right: LONG,
    bottom: LONG,
};

pub const MINMAXINFO = extern struct {
    ptReserved: POINT,
    ptMaxSize: POINT,
    ptMaxPosition: POINT,
    ptMinTrackSize: POINT,
    ptMaxTrackSize: POINT,
};

pub const MSG = extern struct {
    hwnd: ?HWND,
    message: UINT,
    wParam: WPARAM,
    lParam: LPARAM,
    time: DWORD,
    pt: POINT,
};

pub const PAINTSTRUCT = extern struct {
    hdc: ?HDC,
    fErase: BOOL,
    rcPaint: RECT,
    fRestore: BOOL,
    fIncUpdate: BOOL,
    rgbReserved: [32]BYTE,
};

pub const WNDPROC = *const fn (HWND, UINT, WPARAM, LPARAM) callconv(.winapi) LRESULT;

pub const WNDCLASSEXW = extern struct {
    cbSize: UINT = @sizeOf(WNDCLASSEXW),
    style: UINT = 0,
    lpfnWndProc: WNDPROC,
    cbClsExtra: INT = 0,
    cbWndExtra: INT = 0,
    hInstance: ?HINSTANCE = null,
    hIcon: ?HICON = null,
    hCursor: ?HCURSOR = null,
    hbrBackground: ?HBRUSH = null,
    lpszMenuName: ?LPCWSTR = null,
    lpszClassName: LPCWSTR,
    hIconSm: ?HICON = null,
};

pub const CREATESTRUCTW = extern struct {
    lpCreateParams: ?*anyopaque,
    hInstance: ?HINSTANCE,
    hMenu: ?HMENU,
    hwndParent: ?HWND,
    cy: INT,
    cx: INT,
    y: INT,
    x: INT,
    style: LONG,
    lpszName: ?LPCWSTR,
    lpszClass: ?LPCWSTR,
    dwExStyle: DWORD,
};

pub const BITMAPINFOHEADER = extern struct {
    biSize: DWORD = @sizeOf(BITMAPINFOHEADER),
    biWidth: LONG = 0,
    biHeight: LONG = 0,
    biPlanes: WORD = 1,
    biBitCount: WORD = 32,
    biCompression: DWORD = BI_RGB,
    biSizeImage: DWORD = 0,
    biXPelsPerMeter: LONG = 0,
    biYPelsPerMeter: LONG = 0,
    biClrUsed: DWORD = 0,
    biClrImportant: DWORD = 0,
};

pub const BITMAPINFO = extern struct {
    bmiHeader: BITMAPINFOHEADER = .{},
    bmiColors: [1]DWORD = .{0},
};

pub const FIXED = extern struct {
    fract: WORD = 0,
    value: i16 = 0,
};

pub const MAT2 = extern struct {
    eM11: FIXED = .{ .fract = 0, .value = 1 },
    eM12: FIXED = .{},
    eM21: FIXED = .{},
    eM22: FIXED = .{ .fract = 0, .value = 1 },
};

pub const GLYPHMETRICS = extern struct {
    gmBlackBoxX: UINT = 0,
    gmBlackBoxY: UINT = 0,
    gmptGlyphOrigin: POINT = .{ .x = 0, .y = 0 },
    gmCellIncX: i16 = 0,
    gmCellIncY: i16 = 0,
};

pub const TEXTMETRICW = extern struct {
    tmHeight: LONG = 0,
    tmAscent: LONG = 0,
    tmDescent: LONG = 0,
    tmInternalLeading: LONG = 0,
    tmExternalLeading: LONG = 0,
    tmAveCharWidth: LONG = 0,
    tmMaxCharWidth: LONG = 0,
    tmWeight: LONG = 0,
    tmOverhang: LONG = 0,
    tmDigitizedAspectX: LONG = 0,
    tmDigitizedAspectY: LONG = 0,
    tmFirstChar: u16 = 0,
    tmLastChar: u16 = 0,
    tmDefaultChar: u16 = 0,
    tmBreakChar: u16 = 0,
    tmItalic: BYTE = 0,
    tmUnderlined: BYTE = 0,
    tmStruckOut: BYTE = 0,
    tmPitchAndFamily: BYTE = 0,
    tmCharSet: BYTE = 0,
};

pub const FILETIME = extern struct {
    dwLowDateTime: DWORD = 0,
    dwHighDateTime: DWORD = 0,
};

pub const SYSTEMTIME = extern struct {
    wYear: WORD = 0,
    wMonth: WORD = 0,
    wDayOfWeek: WORD = 0,
    wDay: WORD = 0,
    wHour: WORD = 0,
    wMinute: WORD = 0,
    wSecond: WORD = 0,
    wMilliseconds: WORD = 0,
};

pub const WIN32_FIND_DATAW = extern struct {
    dwFileAttributes: DWORD = 0,
    ftCreationTime: FILETIME = .{},
    ftLastAccessTime: FILETIME = .{},
    ftLastWriteTime: FILETIME = .{},
    nFileSizeHigh: DWORD = 0,
    nFileSizeLow: DWORD = 0,
    dwReserved0: DWORD = 0,
    dwReserved1: DWORD = 0,
    cFileName: [260]u16 = .{0} ** 260,
    cAlternateFileName: [14]u16 = .{0} ** 14,
};

pub const CRITICAL_SECTION = extern struct {
    DebugInfo: ?*anyopaque = null,
    LockCount: LONG = 0,
    RecursionCount: LONG = 0,
    OwningThread: ?HANDLE = null,
    LockSemaphore: ?HANDLE = null,
    SpinCount: usize = 0,
};

pub const CONDITION_VARIABLE = extern struct {
    Ptr: ?*anyopaque = null,
};

pub const DATA_BLOB = extern struct {
    cbData: DWORD = 0,
    pbData: ?[*]BYTE = null,
};

pub const ICONINFO = extern struct {
    fIcon: BOOL = TRUE,
    xHotspot: DWORD = 0,
    yHotspot: DWORD = 0,
    hbmMask: ?HBITMAP = null,
    hbmColor: ?HBITMAP = null,
};

pub const LPTHREAD_START_ROUTINE = *const fn (?*anyopaque) callconv(.winapi) DWORD;

// ---- kernel32.dll (all Vista/Win7+ guaranteed) ----
pub extern "kernel32" fn GetModuleHandleW(lpModuleName: ?LPCWSTR) callconv(.winapi) ?HMODULE;
pub extern "kernel32" fn LoadLibraryW(lpLibFileName: LPCWSTR) callconv(.winapi) ?HMODULE;
pub extern "kernel32" fn GetProcAddress(hModule: HMODULE, lpProcName: LPCSTR) callconv(.winapi) ?FARPROC;
pub extern "kernel32" fn GetLastError() callconv(.winapi) DWORD;
pub extern "kernel32" fn GetCurrentProcessId() callconv(.winapi) DWORD;
pub extern "kernel32" fn GetTickCount64() callconv(.winapi) u64;
pub extern "kernel32" fn QueryPerformanceCounter(lpPerformanceCount: *i64) callconv(.winapi) BOOL;
pub extern "kernel32" fn QueryPerformanceFrequency(lpFrequency: *i64) callconv(.winapi) BOOL;
pub extern "kernel32" fn GetSystemTimeAsFileTime(lpSystemTimeAsFileTime: *FILETIME) callconv(.winapi) void;
pub extern "kernel32" fn FileTimeToLocalFileTime(lpFileTime: *const FILETIME, lpLocalFileTime: *FILETIME) callconv(.winapi) BOOL;
pub extern "kernel32" fn FileTimeToSystemTime(lpFileTime: *const FILETIME, lpSystemTime: *SYSTEMTIME) callconv(.winapi) BOOL;
pub extern "kernel32" fn GetEnvironmentVariableW(lpName: LPCWSTR, lpBuffer: ?[*]u16, nSize: DWORD) callconv(.winapi) DWORD;
pub extern "kernel32" fn GetTempPathW(nBufferLength: DWORD, lpBuffer: [*]u16) callconv(.winapi) DWORD;

pub extern "kernel32" fn GetProcessHeap() callconv(.winapi) ?HANDLE;
pub extern "kernel32" fn HeapAlloc(hHeap: HANDLE, dwFlags: DWORD, dwBytes: usize) callconv(.winapi) ?*anyopaque;
pub extern "kernel32" fn HeapReAlloc(hHeap: HANDLE, dwFlags: DWORD, lpMem: *anyopaque, dwBytes: usize) callconv(.winapi) ?*anyopaque;
pub extern "kernel32" fn HeapFree(hHeap: HANDLE, dwFlags: DWORD, lpMem: *anyopaque) callconv(.winapi) BOOL;
pub extern "kernel32" fn LocalFree(hMem: ?*anyopaque) callconv(.winapi) ?*anyopaque;
pub extern "kernel32" fn GlobalAlloc(uFlags: UINT, dwBytes: usize) callconv(.winapi) ?HGLOBAL;
pub extern "kernel32" fn GlobalLock(hMem: HGLOBAL) callconv(.winapi) ?*anyopaque;
pub extern "kernel32" fn GlobalUnlock(hMem: HGLOBAL) callconv(.winapi) BOOL;
pub extern "kernel32" fn GlobalFree(hMem: HGLOBAL) callconv(.winapi) ?HGLOBAL;

pub extern "kernel32" fn CreateDirectoryW(lpPathName: LPCWSTR, lpSecurityAttributes: ?*anyopaque) callconv(.winapi) BOOL;
pub extern "kernel32" fn RemoveDirectoryW(lpPathName: LPCWSTR) callconv(.winapi) BOOL;
pub extern "kernel32" fn CreateFileW(
    lpFileName: LPCWSTR,
    dwDesiredAccess: DWORD,
    dwShareMode: DWORD,
    lpSecurityAttributes: ?*anyopaque,
    dwCreationDisposition: DWORD,
    dwFlagsAndAttributes: DWORD,
    hTemplateFile: ?HANDLE,
) callconv(.winapi) HANDLE;
pub extern "kernel32" fn ReadFile(hFile: HANDLE, lpBuffer: [*]u8, nNumberOfBytesToRead: DWORD, lpNumberOfBytesRead: *DWORD, lpOverlapped: ?*anyopaque) callconv(.winapi) BOOL;
pub extern "kernel32" fn WriteFile(hFile: HANDLE, lpBuffer: [*]const u8, nNumberOfBytesToWrite: DWORD, lpNumberOfBytesWritten: *DWORD, lpOverlapped: ?*anyopaque) callconv(.winapi) BOOL;
pub extern "kernel32" fn FlushFileBuffers(hFile: HANDLE) callconv(.winapi) BOOL;
pub extern "kernel32" fn GetFileSizeEx(hFile: HANDLE, lpFileSize: *i64) callconv(.winapi) BOOL;
pub extern "kernel32" fn GetFileAttributesW(lpFileName: LPCWSTR) callconv(.winapi) DWORD;
pub extern "kernel32" fn DeleteFileW(lpFileName: LPCWSTR) callconv(.winapi) BOOL;
pub extern "kernel32" fn MoveFileExW(lpExistingFileName: LPCWSTR, lpNewFileName: LPCWSTR, dwFlags: DWORD) callconv(.winapi) BOOL;
pub extern "kernel32" fn FindFirstFileW(lpFileName: LPCWSTR, lpFindFileData: *WIN32_FIND_DATAW) callconv(.winapi) HANDLE;
pub extern "kernel32" fn FindNextFileW(hFindFile: HANDLE, lpFindFileData: *WIN32_FIND_DATAW) callconv(.winapi) BOOL;
pub extern "kernel32" fn FindClose(hFindFile: HANDLE) callconv(.winapi) BOOL;
pub extern "kernel32" fn CloseHandle(hObject: HANDLE) callconv(.winapi) BOOL;

pub extern "kernel32" fn InitializeCriticalSection(lpCriticalSection: *CRITICAL_SECTION) callconv(.winapi) void;
pub extern "kernel32" fn DeleteCriticalSection(lpCriticalSection: *CRITICAL_SECTION) callconv(.winapi) void;
pub extern "kernel32" fn EnterCriticalSection(lpCriticalSection: *CRITICAL_SECTION) callconv(.winapi) void;
pub extern "kernel32" fn LeaveCriticalSection(lpCriticalSection: *CRITICAL_SECTION) callconv(.winapi) void;
pub extern "kernel32" fn InitializeConditionVariable(ConditionVariable: *CONDITION_VARIABLE) callconv(.winapi) void;
pub extern "kernel32" fn WakeConditionVariable(ConditionVariable: *CONDITION_VARIABLE) callconv(.winapi) void;
pub extern "kernel32" fn SleepConditionVariableCS(ConditionVariable: *CONDITION_VARIABLE, CriticalSection: *CRITICAL_SECTION, dwMilliseconds: DWORD) callconv(.winapi) BOOL;
pub extern "kernel32" fn CreateThread(
    lpThreadAttributes: ?*anyopaque,
    dwStackSize: usize,
    lpStartAddress: LPTHREAD_START_ROUTINE,
    lpParameter: ?*anyopaque,
    dwCreationFlags: DWORD,
    lpThreadId: ?*DWORD,
) callconv(.winapi) ?HANDLE;
pub extern "kernel32" fn WaitForSingleObject(hHandle: HANDLE, dwMilliseconds: DWORD) callconv(.winapi) DWORD;

// ---- user32.dll ----
pub extern "user32" fn RegisterClassExW(lpwcx: *const WNDCLASSEXW) callconv(.winapi) ATOM;
pub extern "user32" fn CreateWindowExW(
    dwExStyle: DWORD,
    lpClassName: LPCWSTR,
    lpWindowName: LPCWSTR,
    dwStyle: DWORD,
    X: INT,
    Y: INT,
    nWidth: INT,
    nHeight: INT,
    hWndParent: ?HWND,
    hMenu: ?HMENU,
    hInstance: ?HINSTANCE,
    lpParam: ?*anyopaque,
) callconv(.winapi) ?HWND;
pub extern "user32" fn DestroyWindow(hWnd: HWND) callconv(.winapi) BOOL;
pub extern "user32" fn ShowWindow(hWnd: HWND, nCmdShow: INT) callconv(.winapi) BOOL;
pub extern "user32" fn UpdateWindow(hWnd: HWND) callconv(.winapi) BOOL;
pub extern "user32" fn InvalidateRect(hWnd: HWND, lpRect: ?*const RECT, bErase: BOOL) callconv(.winapi) BOOL;
pub extern "user32" fn GetClientRect(hWnd: HWND, lpRect: *RECT) callconv(.winapi) BOOL;
pub extern "user32" fn AdjustWindowRectEx(lpRect: *RECT, dwStyle: DWORD, bMenu: BOOL, dwExStyle: DWORD) callconv(.winapi) BOOL;
pub extern "user32" fn SetWindowPos(hWnd: HWND, hWndInsertAfter: ?HWND, X: INT, Y: INT, cx: INT, cy: INT, uFlags: UINT) callconv(.winapi) BOOL;
pub extern "user32" fn SetWindowLongPtrW(hWnd: HWND, nIndex: INT, dwNewLong: isize) callconv(.winapi) isize;
pub extern "user32" fn GetWindowLongPtrW(hWnd: HWND, nIndex: INT) callconv(.winapi) isize;
pub extern "user32" fn DefWindowProcW(hWnd: HWND, Msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.winapi) LRESULT;
pub extern "user32" fn GetMessageW(lpMsg: *MSG, hWnd: ?HWND, wMsgFilterMin: UINT, wMsgFilterMax: UINT) callconv(.winapi) BOOL;
pub extern "user32" fn TranslateMessage(lpMsg: *const MSG) callconv(.winapi) BOOL;
pub extern "user32" fn DispatchMessageW(lpMsg: *const MSG) callconv(.winapi) LRESULT;
pub extern "user32" fn PostQuitMessage(nExitCode: INT) callconv(.winapi) void;
pub extern "user32" fn PostMessageW(hWnd: HWND, Msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.winapi) BOOL;
pub extern "user32" fn BeginPaint(hWnd: HWND, lpPaint: *PAINTSTRUCT) callconv(.winapi) ?HDC;
pub extern "user32" fn EndPaint(hWnd: HWND, lpPaint: *const PAINTSTRUCT) callconv(.winapi) BOOL;
pub extern "user32" fn GetDC(hWnd: ?HWND) callconv(.winapi) ?HDC;
pub extern "user32" fn ReleaseDC(hWnd: ?HWND, hDC: HDC) callconv(.winapi) INT;
pub extern "user32" fn LoadCursorW(hInstance: ?HINSTANCE, lpCursorName: LPCWSTR_RES) callconv(.winapi) ?HCURSOR;
pub extern "user32" fn LoadIconW(hInstance: ?HINSTANCE, lpIconName: LPCWSTR_RES) callconv(.winapi) ?HICON;
pub extern "user32" fn CreateIconIndirect(piconinfo: *const ICONINFO) callconv(.winapi) ?HICON;
pub extern "user32" fn DestroyIcon(hIcon: HICON) callconv(.winapi) BOOL;
pub extern "user32" fn SetCursor(hCursor: ?HCURSOR) callconv(.winapi) ?HCURSOR;
pub extern "user32" fn SetCapture(hWnd: HWND) callconv(.winapi) ?HWND;
pub extern "user32" fn ReleaseCapture() callconv(.winapi) BOOL;
pub extern "user32" fn SetTimer(hWnd: HWND, nIDEvent: usize, uElapse: UINT, lpTimerFunc: ?*const anyopaque) callconv(.winapi) usize;
pub extern "user32" fn KillTimer(hWnd: HWND, uIDEvent: usize) callconv(.winapi) BOOL;
pub extern "user32" fn GetKeyState(nVirtKey: INT) callconv(.winapi) i16;
pub extern "user32" fn ScreenToClient(hWnd: HWND, lpPoint: *POINT) callconv(.winapi) BOOL;
pub extern "user32" fn OpenClipboard(hWndNewOwner: ?HWND) callconv(.winapi) BOOL;
pub extern "user32" fn CloseClipboard() callconv(.winapi) BOOL;
pub extern "user32" fn EmptyClipboard() callconv(.winapi) BOOL;
pub extern "user32" fn SetClipboardData(uFormat: UINT, hMem: HGLOBAL) callconv(.winapi) ?HANDLE;
pub extern "user32" fn GetClipboardData(uFormat: UINT) callconv(.winapi) ?HGLOBAL;

// ---- gdi32.dll ----
pub extern "gdi32" fn CreateCompatibleDC(hdc: ?HDC) callconv(.winapi) ?HDC;
pub extern "gdi32" fn DeleteDC(hdc: HDC) callconv(.winapi) BOOL;
pub extern "gdi32" fn CreateDIBSection(
    hdc: ?HDC,
    pbmi: *const BITMAPINFO,
    usage: UINT,
    ppvBits: *?*anyopaque,
    hSection: ?HANDLE,
    offset: DWORD,
) callconv(.winapi) ?HBITMAP;
pub extern "gdi32" fn SelectObject(hdc: HDC, h: HGDIOBJ) callconv(.winapi) ?HGDIOBJ;
pub extern "gdi32" fn DeleteObject(ho: HGDIOBJ) callconv(.winapi) BOOL;
pub extern "gdi32" fn BitBlt(
    hdc: HDC,
    x: INT,
    y: INT,
    cx: INT,
    cy: INT,
    hdcSrc: HDC,
    x1: INT,
    y1: INT,
    rop: DWORD,
) callconv(.winapi) BOOL;
pub extern "gdi32" fn CreateSolidBrush(color: COLORREF) callconv(.winapi) ?HBRUSH;
pub extern "gdi32" fn CreateBitmap(nWidth: INT, nHeight: INT, nPlanes: UINT, nBitCount: UINT, lpBits: ?*const anyopaque) callconv(.winapi) ?HBITMAP;
pub extern "gdi32" fn GetDeviceCaps(hdc: HDC, index: INT) callconv(.winapi) INT;
pub extern "gdi32" fn CreateFontW(
    cHeight: INT,
    cWidth: INT,
    cEscapement: INT,
    cOrientation: INT,
    cWeight: INT,
    bItalic: DWORD,
    bUnderline: DWORD,
    bStrikeOut: DWORD,
    iCharSet: DWORD,
    iOutPrecision: DWORD,
    iClipPrecision: DWORD,
    iQuality: DWORD,
    iPitchAndFamily: DWORD,
    pszFaceName: LPCWSTR,
) callconv(.winapi) ?HFONT;
pub extern "gdi32" fn GetTextMetricsW(hdc: HDC, lptm: *TEXTMETRICW) callconv(.winapi) BOOL;
pub extern "gdi32" fn GetGlyphIndicesW(hdc: HDC, lpstr: [*]const u16, c: INT, pgi: [*]u16, fl: DWORD) callconv(.winapi) DWORD;
pub extern "gdi32" fn GetGlyphOutlineW(
    hdc: HDC,
    uChar: UINT,
    fuFormat: UINT,
    lpgm: *GLYPHMETRICS,
    cjBuffer: DWORD,
    pvBuffer: ?[*]u8,
    lpmat2: *const MAT2,
) callconv(.winapi) DWORD;
pub extern "gdi32" fn SetBkMode(hdc: HDC, mode: INT) callconv(.winapi) INT;
pub extern "gdi32" fn SetBkColor(hdc: HDC, color: COLORREF) callconv(.winapi) COLORREF;
pub extern "gdi32" fn SetTextColor(hdc: HDC, color: COLORREF) callconv(.winapi) COLORREF;
pub extern "gdi32" fn ExtTextOutW(
    hdc: HDC,
    x: INT,
    y: INT,
    options: UINT,
    lprect: ?*const RECT,
    lpString: [*]const u16,
    c: UINT,
    lpDx: ?[*]const INT,
) callconv(.winapi) BOOL;
pub extern "gdi32" fn GetTextExtentPoint32W(hdc: HDC, lpString: [*]const u16, c: INT, psizl: *SIZE) callconv(.winapi) BOOL;

// ---- Helpers ----
pub inline fn nowMs() u64 {
    return GetTickCount64();
}

pub fn unixTimeSec() i64 {
    var ft: FILETIME = .{};
    GetSystemTimeAsFileTime(&ft);
    const ticks: u64 = (@as(u64, ft.dwHighDateTime) << 32) | @as(u64, ft.dwLowDateTime);
    const epoch_diff: u64 = 116444736000000000;
    if (ticks < epoch_diff) return 0;
    return @intCast((ticks - epoch_diff) / 10_000_000);
}

pub fn unixSecToLocalSystemTime(unix_sec: i64) ?SYSTEMTIME {
    if (unix_sec <= 0) return null;
    const ticks: u64 = (@as(u64, @intCast(unix_sec)) * 10_000_000) + 116444736000000000;
    const ft: FILETIME = .{
        .dwLowDateTime = @truncate(ticks),
        .dwHighDateTime = @truncate(ticks >> 32),
    };
    var lft: FILETIME = .{};
    if (FileTimeToLocalFileTime(&ft, &lft) == 0) return null;
    var st: SYSTEMTIME = .{};
    if (FileTimeToSystemTime(&lft, &st) == 0) return null;
    return st;
}

pub inline fn loword(v: anytype) u16 {
    return @truncate(@as(usize, @bitCast(v)) & 0xFFFF);
}

pub inline fn hiword(v: anytype) u16 {
    return @truncate((@as(usize, @bitCast(v)) >> 16) & 0xFFFF);
}

pub inline fn getXLparam(lp: LPARAM) i32 {
    return @as(i16, @bitCast(loword(lp)));
}

pub inline fn getYLparam(lp: LPARAM) i32 {
    return @as(i16, @bitCast(hiword(lp)));
}

pub inline fn isKeyDown(vk: WPARAM) bool {
    return (GetKeyState(@intCast(vk)) & @as(i16, -32768)) != 0;
}

// ---- Win7-safe Mutex & CondVar ----
pub const Mutex = struct {
    cs: CRITICAL_SECTION = .{},

    pub fn init(self: *Mutex) void {
        InitializeCriticalSection(&self.cs);
    }
    pub fn deinit(self: *Mutex) void {
        DeleteCriticalSection(&self.cs);
    }
    pub fn lock(self: *Mutex) void {
        EnterCriticalSection(&self.cs);
    }
    pub fn unlock(self: *Mutex) void {
        LeaveCriticalSection(&self.cs);
    }
};

pub const CondVar = struct {
    cv: CONDITION_VARIABLE = .{},

    pub fn init(self: *CondVar) void {
        InitializeConditionVariable(&self.cv);
    }
    pub fn wait(self: *CondVar, mtx: *Mutex) void {
        _ = SleepConditionVariableCS(&self.cv, &mtx.cs, INFINITE);
    }
    pub fn signal(self: *CondVar) void {
        WakeConditionVariable(&self.cv);
    }
};

// ---- Zero-overhead Win32 Process Heap Allocator (16-byte aligned on x64) ----
pub const HeapAllocator = struct {
    heap: HANDLE,

    pub fn init() HeapAllocator {
        return .{ .heap = GetProcessHeap().? };
    }

    pub fn allocator(self: *HeapAllocator) std.mem.Allocator {
        return .{
            .ptr = self,
            .vtable = &.{
                .alloc = alloc,
                .resize = resize,
                .remap = remap,
                .free = free,
            },
        };
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, _: usize) ?[*]u8 {
        const self: *HeapAllocator = @ptrCast(@alignCast(ctx));
        const align_bytes = alignment.toByteUnits();
        if (align_bytes <= 16) {
            const p = HeapAlloc(self.heap, 0, if (len == 0) 1 else len) orelse return null;
            return @ptrCast(p);
        }
        const total = len + align_bytes + @sizeOf(usize);
        const raw = HeapAlloc(self.heap, 0, total) orelse return null;
        const base = @intFromPtr(raw);
        const aligned = std.mem.alignForward(usize, base + @sizeOf(usize), align_bytes);
        const header: *usize = @ptrFromInt(aligned - @sizeOf(usize));
        header.* = base;
        return @ptrFromInt(aligned);
    }

    fn resize(_: *anyopaque, _: []u8, _: std.mem.Alignment, _: usize, _: usize) bool {
        return false;
    }

    fn remap(ctx: *anyopaque, buf: []u8, alignment: std.mem.Alignment, new_len: usize, _: usize) ?[*]u8 {
        const self: *HeapAllocator = @ptrCast(@alignCast(ctx));
        if (alignment.toByteUnits() <= 16) {
            const p = HeapReAlloc(self.heap, 0, buf.ptr, if (new_len == 0) 1 else new_len) orelse return null;
            return @ptrCast(p);
        }
        return null;
    }

    fn free(ctx: *anyopaque, buf: []u8, alignment: std.mem.Alignment, _: usize) void {
        const self: *HeapAllocator = @ptrCast(@alignCast(ctx));
        if (alignment.toByteUnits() <= 16) {
            _ = HeapFree(self.heap, 0, buf.ptr);
            return;
        }
        const aligned = @intFromPtr(buf.ptr);
        const header: *const usize = @ptrFromInt(aligned - @sizeOf(usize));
        _ = HeapFree(self.heap, 0, @ptrFromInt(header.*));
    }
};

// ---- Dynamic optional OS features (100% Windows 7 SP1 safe) ----
pub fn getWindowDpi(hwnd: HWND) u32 {
    const u32_mod = GetModuleHandleW(std.unicode.utf8ToUtf16LeStringLiteral("user32.dll"));
    if (u32_mod) |m| {
        if (GetProcAddress(m, "GetDpiForWindow")) |fp| {
            const Fn = *const fn (HWND) callconv(.winapi) UINT;
            const f: Fn = @ptrCast(@alignCast(fp));
            const dpi = f(hwnd);
            if (dpi >= 48 and dpi <= 960) return dpi;
        }
    }
    const dc = GetDC(hwnd);
    if (dc) |d| {
        defer _ = ReleaseDC(hwnd, d);
        const dpi = GetDeviceCaps(d, LOGPIXELSX);
        if (dpi >= 48 and dpi <= 960) return @intCast(dpi);
    }
    return 96;
}

extern "kernel32" fn FreeLibrary(module: HMODULE) callconv(.winapi) BOOL;

pub const WM_SETTINGCHANGE = 0x001a;
pub const WM_THEMECHANGED = 0x031a;

pub fn setWindowTheme(hwnd: HWND, light: bool) void {
    const mod = LoadLibraryW(std.unicode.utf8ToUtf16LeStringLiteral("dwmapi.dll")) orelse return;
    defer _ = FreeLibrary(mod);
    const fp = GetProcAddress(mod, "DwmSetWindowAttribute") orelse return;
    const Fn = *const fn (HWND, DWORD, *const anyopaque, DWORD) callconv(.winapi) LONG;
    const setAttr: Fn = @ptrCast(@alignCast(fp));
    const dark: BOOL = if (light) FALSE else TRUE;
    _ = setAttr(hwnd, 20, &dark, @sizeOf(BOOL)); // DWMWA_USE_IMMERSIVE_DARK_MODE (Win10 2004+ / Win11)
    _ = setAttr(hwnd, 19, &dark, @sizeOf(BOOL)); // older Win10 1903
    const caption_bgr: COLORREF = if (light) 0x00ffffff else 0x00130E0A;
    _ = setAttr(hwnd, 35, &caption_bgr, @sizeOf(COLORREF)); // DWMWA_CAPTION_COLOR (Win11)
}

pub fn openUrlExternal(url_utf8: []const u8) void {
    if (url_utf8.len < 7) return;
    const is_http = std.mem.startsWith(u8, url_utf8, "http://");
    const is_https = url_utf8.len >= 8 and std.mem.startsWith(u8, url_utf8, "https://");
    if (!is_http and !is_https) return;

    const mod = LoadLibraryW(std.unicode.utf8ToUtf16LeStringLiteral("shell32.dll")) orelse return;
    const fp = GetProcAddress(mod, "ShellExecuteW") orelse return;
    const Fn = *const fn (?HWND, ?LPCWSTR, LPCWSTR, ?LPCWSTR, ?LPCWSTR, INT) callconv(.winapi) isize;
    const shellExec: Fn = @ptrCast(@alignCast(fp));

    var buf: [2048]u16 = undefined;
    const n = std.unicode.utf8ToUtf16Le(&buf, url_utf8) catch return;
    if (n >= buf.len) return;
    buf[n] = 0;
    _ = shellExec(
        null,
        std.unicode.utf8ToUtf16LeStringLiteral("open"),
        @ptrCast(&buf),
        null,
        null,
        SW_SHOWNORMAL,
    );
}

pub fn fillRandomBytes(out: []u8) bool {
    const mod = LoadLibraryW(std.unicode.utf8ToUtf16LeStringLiteral("advapi32.dll")) orelse return false;
    const fp = GetProcAddress(mod, "SystemFunction036") orelse return false; // RtlGenRandom (XP..Win11)
    const Fn = *const fn ([*]u8, ULONG) callconv(.winapi) u8;
    const rtlGenRandom: Fn = @ptrCast(@alignCast(fp));
    return rtlGenRandom(out.ptr, @intCast(out.len)) != 0;
}

pub fn getLocalAppDataW(buf: []u16) ?[]u16 {
    const name = std.unicode.utf8ToUtf16LeStringLiteral("LOCALAPPDATA");
    const n = GetEnvironmentVariableW(name, buf.ptr, @intCast(buf.len));
    if (n > 0 and n < buf.len) return buf[0..n];

    // Fallback to SHGetFolderPathW(CSIDL_LOCAL_APPDATA | CSIDL_FLAG_CREATE)
    const mod = LoadLibraryW(std.unicode.utf8ToUtf16LeStringLiteral("shell32.dll")) orelse return null;
    const fp = GetProcAddress(mod, "SHGetFolderPathW") orelse return null;
    const Fn = *const fn (?HWND, INT, ?HANDLE, DWORD, [*]u16) callconv(.winapi) LONG;
    const shGetFolderPath: Fn = @ptrCast(@alignCast(fp));
    if (buf.len < 260) return null;
    if (shGetFolderPath(null, 0x001C | 0x8000, null, 0, buf.ptr) < 0) return null;
    var len: usize = 0;
    while (len < buf.len and buf[len] != 0) : (len += 1) {}
    return if (len > 0) buf[0..len] else null;
}
