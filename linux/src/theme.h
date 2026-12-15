#pragma once

#include <poll.h>
#include <stdbool.h>
#include <stdint.h>

extern bool dk_light;

#define COL_ACCENT                   (dk_light ? 0xffc63716u : 0xffff5b38u)
#define COL_ACCENT_HOVER             (dk_light ? 0xffa82b0du : 0xffff7152u)
#define COL_BG                       (dk_light ? 0xfffafbfcu : 0xff000000u)
#define COL_BORDER                   (dk_light ? 0xffcbd4dfu : 0xff303a46u)
#define COL_BORDER_SOFT              (dk_light ? 0xffdfe5ecu : 0xff242d38u)
#define COL_BUTTON_BORDER_HOVER      (dk_light ? 0xff99aabdu : 0xff384452u)
#define COL_CARD                     (dk_light ? 0xffffffffu : 0xff000000u)
#define COL_CARD_HOVER               (dk_light ? 0xffe7edf4u : 0xff171e27u)
#define COL_CODE_BLK_BD              (dk_light ? 0xffcbd4dfu : 0xff303a46u)
#define COL_CODE_BLK_BG              (dk_light ? 0xfff3f6fau : 0xff000000u)
#define COL_CODE_PILL_BD             (dk_light ? 0xffcfd9e5u : 0xff26303cu)
#define COL_CODE_PILL_BG             (dk_light ? 0xffeef2f7u : 0xff161d26u)
#define COL_COMPOSER                 (dk_light ? 0xffffffffu : 0xff000000u)
#define COL_DANGER                   (dk_light ? 0xffbb3038u : 0xffe04f4fu)
#define COL_DANGER_HOVER             (dk_light ? 0xff9f2029u : 0xfff05c5cu)
#define COL_DISABLED                 (dk_light ? 0xff97a4b4u : 0xff38404au)
#define COL_HISTORY_ACTIVE           (dk_light ? 0xffdbe4efu : 0xff161d26u)
#define COL_HISTORY_HOVER            (dk_light ? 0xffe6ecf3u : 0xff11171eu)
#define COL_HR_LINE                  (dk_light ? 0xffc7d1ddu : 0xff28313cu)
#define COL_INPUT_BG                 (dk_light ? 0xfff6f8fbu : 0xff000000u)
#define COL_MENU                     (dk_light ? 0xffffffffu : 0xff000000u)
#define COL_MODAL                    (dk_light ? 0xffffffffu : 0xff000000u)
#define COL_QUOTE_BAR                (dk_light ? 0xffc63716u : 0xffff5b38u)
#define COL_SCROLL_HOVER             (dk_light ? 0xff7b8da2u : 0xff485666u)
#define COL_SCROLL_THUMB             (dk_light ? 0xffa7b4c4u : 0xff303a46u)
#define COL_SELECTED                 (dk_light ? 0xffe1e9f3u : 0xff181f29u)
#define COL_SEND_DISABLED            (dk_light ? 0xffe1e7efu : 0xff1c232cu)
#define COL_SIDEBAR                  (dk_light ? 0xfff0f3f7u : 0xff000000u)
#define COL_SUCCESS                  (dk_light ? 0xff147546u : 0xff64d795u)
#define COL_SUGGESTION_BORDER_HOVER  (dk_light ? 0xff97a8bdu : 0xff3e4a58u)
#define COL_TBL_BG                   (dk_light ? 0xffffffffu : 0xff000000u)
#define COL_TBL_HDR_BG               (dk_light ? 0xffeaf0f6u : 0xff161c25u)
#define COL_TBL_LINE                 (dk_light ? 0xffcdd7e3u : 0xff242d38u)
#define COL_TEXT                     (dk_light ? 0xff182231u : 0xfff1f4f7u)
#define COL_TEXT_BODY                (dk_light ? 0xff253347u : 0xffdce2e9u)
#define COL_TEXT_CODE                (dk_light ? 0xff943218u : 0xfff2c0b5u)
#define COL_TEXT_CODE_BLK            (dk_light ? 0xff253347u : 0xffd8e0e8u)
#define COL_TEXT_DIM                 (dk_light ? 0xff596a7eu : 0xff5c6876u)
#define COL_TEXT_HEADING             (dk_light ? 0xff111b29u : 0xfff4f7fau)
#define COL_TEXT_LANG                (dk_light ? 0xff54657au : 0xff7a8898u)
#define COL_TEXT_LINK                (dk_light ? 0xffad3012u : 0xffff8a70u)
#define COL_TEXT_QUOTE               (dk_light ? 0xff46596eu : 0xff98a4b3u)
#define COL_TEXT_SUB                 (dk_light ? 0xff47586bu : 0xff8e9aa8u)
#define COL_TOAST                    (dk_light ? 0xffe4ebf4u : 0xff19212cu)
#define COL_TOPBAR                   (dk_light ? 0xffffffffu : 0xff000000u)
#define COL_USER_BORDER              (dk_light ? 0xfff2c4b6u : 0xff663328u)
#define COL_USER_CARD                (dk_light ? 0xfffff2edu : 0xff000000u)

typedef enum { DK_LIGHT, DK_DARK, DK_SYSTEM } DkTheme;

void dk_theme_start(void);
void dk_theme_stop(void);
bool dk_theme_dispatch(DkTheme mode);
void dk_theme_poll(struct pollfd *fd, int *timeout_ms, uint64_t now_ms);
