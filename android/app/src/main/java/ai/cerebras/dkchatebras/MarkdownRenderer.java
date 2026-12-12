package ai.cerebras.dkchatebras;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.text.Spannable;
import android.text.SpannableStringBuilder;
import android.text.TextPaint;
import android.text.method.LinkMovementMethod;
import android.text.style.ForegroundColorSpan;
import android.text.style.ReplacementSpan;
import android.text.style.StrikethroughSpan;
import android.text.style.StyleSpan;
import android.text.style.URLSpan;
import android.util.TypedValue;
import android.view.View;
import android.view.ViewGroup;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.TableLayout;
import android.widget.TableRow;
import android.widget.TextView;

/**
 * Renders native Zig-parsed Markdown documents (headings, inline code pills, fenced code
 * containers with language headers, coral-bordered blockquotes, lists, HRs, LaTeX math,
 * and bordered GFM tables) with 1:1 visual parity to Windows v5 and Linux v6.
 */
final class MarkdownRenderer {
    static final int COL_TEXT_BODY      = Color.rgb(220, 226, 233);
    static final int COL_TEXT_HEADING   = Color.rgb(244, 247, 250);
    static final int COL_TEXT_QUOTE     = Color.rgb(152, 164, 179);
    static final int COL_TEXT_LINK      = Color.rgb(255, 138, 112);
    static final int COL_TEXT_CODE      = Color.rgb(242, 192, 181);
    static final int COL_TEXT_CODE_BLK  = Color.rgb(216, 224, 232);
    static final int COL_TEXT_LANG      = Color.rgb(122, 136, 152);
    static final int COL_CODE_PILL_BG   = Color.rgb(22, 29, 38);
    static final int COL_CODE_PILL_BD   = Color.rgb(38, 48, 60);
    static final int COL_CODE_BLK_BG    = Color.rgb(9, 13, 17);
    static final int COL_CODE_BLK_BD    = Color.rgb(30, 38, 48);
    static final int COL_CODE_HDR_LINE  = Color.rgb(22, 28, 36);
    static final int COL_QUOTE_BAR      = Color.rgb(255, 91, 56);
    static final int COL_HR_LINE        = Color.rgb(40, 49, 60);
    static final int COL_TBL_BG         = Color.rgb(12, 16, 22);
    static final int COL_TBL_HDR_BG     = Color.rgb(22, 28, 37);
    static final int COL_TBL_LINE       = Color.rgb(36, 45, 56);

    private static final int SPAN_FLAGS = Spannable.SPAN_EXCLUSIVE_EXCLUSIVE;
    private static final float[] HEADING_SP = {22f, 19.5f, 17.5f, 16f, 15f, 14f};

    private MarkdownRenderer() {}

    static NativeMarkdown.Doc parse(String markdown) {
        return NativeMarkdown.parseDoc(markdown);
    }

    static void populate(Context ctx, LinearLayout container, NativeMarkdown.Doc doc, String rawFallback) {
        container.removeAllViews();
        float d = ctx.getResources().getDisplayMetrics().density;

        if (doc == null || doc.blockCount == 0) {
            TextView tv = makeTextView(ctx, 15f, COL_TEXT_BODY, Typeface.SANS_SERIF, Typeface.NORMAL);
            tv.setText(rawFallback == null ? "" : rawFallback);
            container.addView(tv, matchWrap());
            return;
        }

        boolean hasContent = false;
        for (int bi = 0; bi < doc.blockCount; bi++) {
            int kind = doc.blkKind[bi];
            int bStart = doc.blkStart[bi];
            int bEnd = doc.blkEnd[bi];
            int level = doc.blkLevel[bi];

            switch (kind) {
                case NativeMarkdown.BLK_EMPTY: {
                    if (hasContent) {
                        View spacer = new View(ctx);
                        container.addView(spacer, new LinearLayout.LayoutParams(1, dp(d, 7)));
                    }
                    break;
                }
                case NativeMarkdown.BLK_HEADING: {
                    int lv = Math.max(1, Math.min(6, level));
                    SpannableStringBuilder sb = buildSpanSlice(doc, bStart, bEnd, true, d);
                    TextView tv = makeTextView(ctx, HEADING_SP[lv - 1], COL_TEXT_HEADING, Typeface.SANS_SERIF, Typeface.BOLD);
                    tv.setText(sb);
                    enableLinksIfPresent(tv, sb);
                    LinearLayout.LayoutParams lp = matchWrap();
                    lp.topMargin = hasContent ? dp(d, lv <= 2 ? 10 : 7) : 0;
                    lp.bottomMargin = dp(d, 3);
                    container.addView(tv, lp);
                    hasContent = true;
                    break;
                }
                case NativeMarkdown.BLK_CODE: {
                    View codeView = buildCodeBlock(ctx, doc, bi, d);
                    LinearLayout.LayoutParams lp = matchWrap();
                    lp.topMargin = dp(d, 6);
                    lp.bottomMargin = dp(d, 6);
                    container.addView(codeView, lp);
                    hasContent = true;
                    break;
                }
                case NativeMarkdown.BLK_QUOTE: {
                    View quoteView = buildQuoteBlock(ctx, doc, bStart, bEnd, level, d);
                    LinearLayout.LayoutParams lp = matchWrap();
                    lp.topMargin = dp(d, 2);
                    lp.bottomMargin = dp(d, 3);
                    container.addView(quoteView, lp);
                    hasContent = true;
                    break;
                }
                case NativeMarkdown.BLK_LIST: {
                    SpannableStringBuilder sb = buildSpanSlice(doc, bStart, bEnd, false, d);
                    TextView tv = makeTextView(ctx, 15f, COL_TEXT_BODY, Typeface.SANS_SERIF, Typeface.NORMAL);
                    tv.setText(sb);
                    enableLinksIfPresent(tv, sb);
                    int leftPad = dp(d, 8 + level * 6);
                    tv.setPadding(leftPad, 0, 0, 0);
                    LinearLayout.LayoutParams lp = matchWrap();
                    lp.bottomMargin = dp(d, 2);
                    container.addView(tv, lp);
                    hasContent = true;
                    break;
                }
                case NativeMarkdown.BLK_HR: {
                    View hr = new View(ctx);
                    hr.setBackgroundColor(COL_HR_LINE);
                    LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                            ViewGroup.LayoutParams.MATCH_PARENT, Math.max(1, dp(d, 1)));
                    lp.topMargin = dp(d, 10);
                    lp.bottomMargin = dp(d, 10);
                    container.addView(hr, lp);
                    hasContent = true;
                    break;
                }
                case NativeMarkdown.BLK_TABLE: {
                    View tableView = buildTableBlock(ctx, doc, bi, d);
                    if (tableView != null) {
                        LinearLayout.LayoutParams lp = matchWrap();
                        lp.topMargin = dp(d, 6);
                        lp.bottomMargin = dp(d, 8);
                        container.addView(tableView, lp);
                        hasContent = true;
                    }
                    break;
                }
                case NativeMarkdown.BLK_PARAGRAPH:
                default: {
                    SpannableStringBuilder sb = buildSpanSlice(doc, bStart, bEnd, false, d);
                    TextView tv = makeTextView(ctx, 15f, COL_TEXT_BODY, Typeface.SANS_SERIF, Typeface.NORMAL);
                    tv.setText(sb);
                    enableLinksIfPresent(tv, sb);
                    LinearLayout.LayoutParams lp = matchWrap();
                    lp.bottomMargin = dp(d, 2);
                    container.addView(tv, lp);
                    hasContent = true;
                    break;
                }
            }
        }
    }

    private static View buildCodeBlock(Context ctx, NativeMarkdown.Doc doc, int bi, float d) {
        LinearLayout box = new LinearLayout(ctx);
        box.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(COL_CODE_BLK_BG);
        bg.setCornerRadius(dp(d, 8));
        bg.setStroke(Math.max(1, dp(d, 1)), COL_CODE_BLK_BD);
        box.setBackground(bg);

        String lang = doc.poolString(doc.blkLangOff[bi], doc.blkLangLen[bi]);
        if (!lang.isEmpty()) {
            TextView langTv = new TextView(ctx);
            langTv.setText(lang);
            langTv.setTextColor(COL_TEXT_LANG);
            langTv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f);
            langTv.setTypeface(Typeface.MONOSPACE, Typeface.BOLD);
            langTv.setPadding(dp(d, 12), dp(d, 6), dp(d, 12), dp(d, 5));
            box.addView(langTv, matchWrap());

            View div = new View(ctx);
            div.setBackgroundColor(COL_CODE_HDR_LINE);
            box.addView(div, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, Math.max(1, dp(d, 1))));
        }

        int s = clamp(doc.blkStart[bi], 0, doc.text.length());
        int e = clamp(doc.blkEnd[bi], s, doc.text.length());
        String codeText = doc.blkLevel[bi] > 0 ? doc.text.substring(s, e) : "";

        HorizontalScrollView hsv = new HorizontalScrollView(ctx);
        hsv.setHorizontalScrollBarEnabled(false);
        hsv.setFillViewport(true);

        TextView codeTv = new TextView(ctx);
        codeTv.setText(codeText);
        codeTv.setTextColor(COL_TEXT_CODE_BLK);
        codeTv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
        codeTv.setTypeface(Typeface.MONOSPACE, Typeface.NORMAL);
        codeTv.setLineSpacing(dp(d, 2), 1.0f);
        codeTv.setTextIsSelectable(true);
        codeTv.setHorizontallyScrolling(true);
        codeTv.setPadding(dp(d, 12), dp(d, 10), dp(d, 12), dp(d, 10));
        hsv.addView(codeTv, new HorizontalScrollView.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        box.addView(hsv, matchWrap());
        return box;
    }

    private static View buildQuoteBlock(Context ctx, NativeMarkdown.Doc doc, int bStart, int bEnd, int depth, float d) {
        LinearLayout row = new LinearLayout(ctx);
        row.setOrientation(LinearLayout.HORIZONTAL);
        int extraIndent = depth > 1 ? dp(d, (depth - 1) * 10) : 0;
        row.setPadding(extraIndent + dp(d, 2), dp(d, 2), 0, dp(d, 2));

        View bar = new View(ctx);
        GradientDrawable barBg = new GradientDrawable();
        barBg.setColor(COL_QUOTE_BAR);
        barBg.setCornerRadius(dp(d, 2));
        bar.setBackground(barBg);
        LinearLayout.LayoutParams barLp = new LinearLayout.LayoutParams(dp(d, 3), ViewGroup.LayoutParams.MATCH_PARENT);
        barLp.setMarginEnd(dp(d, 11));
        row.addView(bar, barLp);

        SpannableStringBuilder sb = buildSpanSlice(doc, bStart, bEnd, false, d);
        TextView tv = makeTextView(ctx, 15f, COL_TEXT_QUOTE, Typeface.SANS_SERIF, Typeface.ITALIC);
        tv.setText(sb);
        enableLinksIfPresent(tv, sb);
        row.addView(tv, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        return row;
    }

    private static View buildTableBlock(Context ctx, NativeMarkdown.Doc doc, int bi, float d) {
        int nrows = doc.blkRows[bi];
        int ncols = doc.blkCols[bi];
        int cellStart = doc.blkCellStart[bi];
        if (nrows <= 0 || ncols <= 0) return null;
        if (cellStart < 0 || cellStart + nrows * ncols > doc.cellCount) return null;

        HorizontalScrollView hsv = new HorizontalScrollView(ctx);
        hsv.setHorizontalScrollBarEnabled(false);

        LinearLayout frame = new LinearLayout(ctx);
        frame.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable outerBg = new GradientDrawable();
        outerBg.setColor(COL_TBL_BG);
        outerBg.setCornerRadius(dp(d, 6));
        outerBg.setStroke(Math.max(1, dp(d, 1)), COL_TBL_LINE);
        frame.setBackground(outerBg);
        int strokePx = Math.max(1, dp(d, 1));
        frame.setPadding(strokePx, strokePx, strokePx, strokePx);

        TableLayout table = new TableLayout(ctx);
        table.setShrinkAllColumns(false);
        table.setStretchAllColumns(false);

        int padX = dp(d, 10);
        int padY = dp(d, 7);
        int maxCellW = dp(d, 220);

        for (int r = 0; r < nrows; r++) {
            if (r > 0) {
                View hline = new View(ctx);
                hline.setBackgroundColor(COL_TBL_LINE);
                table.addView(hline, new TableLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, strokePx));
            }
            TableRow tr = new TableRow(ctx);
            if (r == 0) tr.setBackgroundColor(COL_TBL_HDR_BG);

            for (int c = 0; c < ncols; c++) {
                if (c > 0) {
                    View vline = new View(ctx);
                    vline.setBackgroundColor(COL_TBL_LINE);
                    tr.addView(vline, new TableRow.LayoutParams(strokePx, ViewGroup.LayoutParams.MATCH_PARENT));
                }
                int ci = cellStart + r * ncols + c;
                int cs = doc.cellStart[ci];
                int ce = doc.cellEnd[ci];
                SpannableStringBuilder sb = buildSpanSlice(doc, cs, ce, r == 0, d);
                TextView tv = makeTextView(
                        ctx,
                        13f,
                        r == 0 ? COL_TEXT_HEADING : COL_TEXT_BODY,
                        Typeface.SANS_SERIF,
                        r == 0 ? Typeface.BOLD : Typeface.NORMAL
                );
                tv.setMaxWidth(maxCellW);
                tv.setPadding(padX, padY, padX, padY);
                tv.setText(sb);
                enableLinksIfPresent(tv, sb);
                tr.addView(tv, new TableRow.LayoutParams(
                        ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
            }
            table.addView(tr, new TableLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        }

        frame.addView(table, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        hsv.addView(frame, new HorizontalScrollView.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        return hsv;
    }

    private static SpannableStringBuilder buildSpanSlice(
            NativeMarkdown.Doc doc, int startIn, int endIn, boolean baseBold, float d) {
        int textLen = doc.text.length();
        int start = clamp(startIn, 0, textLen);
        int end = clamp(endIn, start, textLen);
        SpannableStringBuilder sb = new SpannableStringBuilder(doc.text.substring(start, end));
        if (start >= end || doc.spanCount == 0) return sb;

        for (int i = 0; i < doc.spanCount; i++) {
            int ss = doc.spanStart[i];
            int se = doc.spanEnd[i];
            if (se <= start || ss >= end) continue;
            int rs = Math.max(ss, start) - start;
            int re = Math.min(se, end) - start;
            if (rs >= re) continue;

            int flags = doc.spanFlags[i];
            if ((flags & NativeMarkdown.SPAN_CODE) != 0 && (flags & NativeMarkdown.SPAN_CODE_BLOCK) == 0) {
                sb.setSpan(new CodePillSpan(d), rs, re, SPAN_FLAGS);
                continue;
            }
            boolean strong = (flags & NativeMarkdown.SPAN_STRONG) != 0 || baseBold;
            boolean em = (flags & NativeMarkdown.SPAN_EMPHASIS) != 0;
            if ((flags & NativeMarkdown.SPAN_STRONG) != 0 || em) {
                int style = (strong && em) ? Typeface.BOLD_ITALIC : (strong ? Typeface.BOLD : Typeface.ITALIC);
                sb.setSpan(new StyleSpan(style), rs, re, SPAN_FLAGS);
            }
            if ((flags & NativeMarkdown.SPAN_STRIKE) != 0) {
                sb.setSpan(new StrikethroughSpan(), rs, re, SPAN_FLAGS);
            }
            if ((flags & NativeMarkdown.SPAN_LINK) != 0) {
                String url = doc.poolString(doc.spanUrlOff[i], doc.spanUrlLen[i]);
                if (isSafeLink(url)) {
                    sb.setSpan(new StyledUrlSpan(url), rs, re, SPAN_FLAGS);
                } else {
                    sb.setSpan(new ForegroundColorSpan(COL_TEXT_LINK), rs, re, SPAN_FLAGS);
                }
            }
        }
        return sb;
    }

    private static void enableLinksIfPresent(TextView tv, SpannableStringBuilder sb) {
        if (sb.getSpans(0, sb.length(), URLSpan.class).length > 0) {
            tv.setMovementMethod(LinkMovementMethod.getInstance());
            tv.setLinkTextColor(COL_TEXT_LINK);
        }
    }

    private static boolean isSafeLink(String value) {
        if (value == null || value.isEmpty()) return false;
        String scheme = Uri.parse(value).getScheme();
        return "https".equalsIgnoreCase(scheme) || "http".equalsIgnoreCase(scheme)
                || "mailto".equalsIgnoreCase(scheme);
    }

    private static TextView makeTextView(Context ctx, float sp, int color, Typeface tf, int style) {
        TextView tv = new TextView(ctx);
        tv.setTextColor(color);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        tv.setTypeface(tf, style);
        tv.setLineSpacing(dp(ctx.getResources().getDisplayMetrics().density, 3), 1.0f);
        tv.setTextIsSelectable(true);
        tv.setHighlightColor(Color.argb(82, 255, 91, 56));
        return tv;
    }

    private static LinearLayout.LayoutParams matchWrap() {
        return new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
    }

    private static int dp(float density, int v) {
        return Math.round(v * density);
    }

    private static int clamp(int v, int lo, int hi) {
        return v < lo ? lo : Math.min(v, hi);
    }

    private static final class StyledUrlSpan extends URLSpan {
        StyledUrlSpan(String url) { super(url); }

        @Override public void updateDrawState(TextPaint ds) {
            ds.setColor(COL_TEXT_LINK);
            ds.setUnderlineText(true);
        }
    }

    /**
     * Rounded inline-code pill matching Windows/Linux COL_CODE_PILL_BG + COL_CODE_PILL_BD + COL_TEXT_CODE.
     */
    private static final class CodePillSpan extends ReplacementSpan {
        private final float padX;
        private final float padY;
        private final float radius;
        private final float strokeW;
        private final RectF rect = new RectF();
        private final Paint tp = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG);

        CodePillSpan(float density) {
            this.padX = 4.5f * density;
            this.padY = 1.5f * density;
            this.radius = 4f * density;
            this.strokeW = Math.max(1f, 0.9f * density);
        }

        private void configureTextPaint(Paint src) {
            tp.set(src);
            tp.setTypeface(Typeface.MONOSPACE);
            tp.setTextSize(src.getTextSize() * 0.88f);
        }

        @Override public int getSize(Paint paint, CharSequence text, int start, int end, Paint.FontMetricsInt fm) {
            configureTextPaint(paint);
            if (fm != null) {
                Paint.FontMetricsInt srcFm = paint.getFontMetricsInt();
                fm.ascent = srcFm.ascent;
                fm.descent = srcFm.descent;
                fm.top = srcFm.top;
                fm.bottom = srcFm.bottom;
            }
            return Math.round(tp.measureText(text, start, end) + padX * 2f);
        }

        @Override public void draw(Canvas canvas, CharSequence text, int start, int end,
                                   float x, int top, int y, int bottom, Paint paint) {
            configureTextPaint(paint);
            float w = tp.measureText(text, start, end) + padX * 2f;

            Paint.FontMetrics fm = paint.getFontMetrics();
            float rectTop = y + fm.ascent - padY;
            float rectBot = y + fm.descent + padY;
            rect.set(x, rectTop, x + w, rectBot);

            bg.setStyle(Paint.Style.FILL);
            bg.setColor(COL_CODE_PILL_BG);
            canvas.drawRoundRect(rect, radius, radius, bg);

            bg.setStyle(Paint.Style.STROKE);
            bg.setStrokeWidth(strokeW);
            bg.setColor(COL_CODE_PILL_BD);
            canvas.drawRoundRect(rect, radius, radius, bg);

            tp.setColor(COL_TEXT_CODE);
            canvas.drawText(text, start, end, x + padX, y, tp);
        }
    }
}
