#define _POSIX_C_SOURCE 200809L
#include "markdown.h"
#include "gfx.h"
#include "layout.h"

#include <X11/Xlib.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

static const char *SAMPLE_DOC =
    "# Native Markdown Benchmark\n"
    "\n"
    "**DKChatebras** renders *nested **bold italic***, ~~strikethrough~~, `inline_code()`, and [clickable links](https://cerebras.ai/).\n"
    "\n"
    "> Blockquotes render with a coral accent bar and italic styling.\n"
    "\n"
    "- Unordered item with **bold** text\n"
    "- Second item with keycap 1\xEF\xB8\x8F\xE2\x83\xA3 and 2\xEF\xB8\x8F\xE2\x83\xA3\n"
    "1. Ordered item one\n"
    "2. Ordered item two\n"
    "\n"
    "| Algorithm | Time (Avg) | Space | Notes |\n"
    "| --- | --- | --- | --- |\n"
    "| **Quicksort** | O(n log n) | O(log n) | In-place<br>Cache-friendly |\n"
    "| **Mergesort** | O(n log n) | O(n) | Stable<br/>Predictable |\n"
    "\n"
    "Break-even: \\(\\frac{149}{50} = 2.98\\) months, with \\[\\underbrace{C_{r}\\times N}_{\\text{total rent}} \\;<\\; \\underbrace{P - R}_{\\text{net loss}}\\] and \\(\\alpha + \\beta \\le \\Omega\\).\n"
    "\n"
    "```zig\n"
    "pub fn fastAdd(a: u64, b: u64) u64 {\n"
    "    return a +% b;\n"
    "}\n"
    "```\n"
    "\n"
    "---\n"
    "\n"
    "Windows path stays intact: C:\\Users\\Dan and code `a \\times b`.\n";

static double now_sec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

int main(void) {
    const int iters = 2000;
    size_t doc_len = strlen(SAMPLE_DOC);

    double t0 = now_sec();
    size_t total_blocks = 0;
    for (int i = 0; i < iters; i++) {
        DkMdDoc *doc = dk_md_parse(SAMPLE_DOC);
        total_blocks += doc->block_count;
        dk_md_free(doc);
    }
    double t1 = now_sec();
    double parse_sec = t1 - t0;
    double parse_us = (parse_sec * 1e6) / iters;
    double parse_mbs = ((double)(doc_len * (size_t)iters) / (1024.0 * 1024.0)) / parse_sec;

    Display *dpy = XOpenDisplay(NULL);
    if (!dpy) {
        printf("Doc size: %zu bytes | Iters: %d (blocks=%zu)\n", doc_len, iters, total_blocks);
        printf("Markdown parse only:       %.2f us/iter (%.1f MB/s)\n", parse_us, parse_mbs);
        return 0;
    }
    int screen = DefaultScreen(dpy);
    Window win = XCreateSimpleWindow(dpy, RootWindow(dpy, screen), 0, 0, 820, 600, 0, 0, 0);
    DkGfx *g = dk_gfx_create(dpy, screen, win, 820, 600);
    DkMsgLayout lay;
    dk_layout_init(&lay);

    /* Warm glyph cache */
    {
        DkMdDoc *warm = dk_md_parse(SAMPLE_DOC);
        dk_layout_build(&lay, g, warm, "", 0, 760, 96);
        dk_md_free(warm);
    }

    t0 = now_sec();
    size_t total_lines = 0;
    for (int i = 0; i < iters; i++) {
        DkMdDoc *doc = dk_md_parse(SAMPLE_DOC);
        dk_layout_build(&lay, g, doc, "", 0, 760, 96);
        total_lines += lay.line_count;
        dk_md_free(doc);
    }
    t1 = now_sec();
    double full_sec = t1 - t0;
    double full_us = (full_sec * 1e6) / iters;
    double full_mbs = ((double)(doc_len * (size_t)iters) / (1024.0 * 1024.0)) / full_sec;

    printf("Doc size: %zu bytes | Iters: %d (blocks=%zu, lines=%zu)\n", doc_len, iters, total_blocks, total_lines);
    printf("Markdown parse only:       %.2f us/iter (%.1f MB/s)\n", parse_us, parse_mbs);
    printf("Markdown parse + layout:   %.2f us/iter (%.1f MB/s)\n", full_us, full_mbs);

    dk_layout_free(&lay);
    dk_gfx_destroy(g);
    XDestroyWindow(dpy, win);
    XCloseDisplay(dpy);
    return 0;
}
