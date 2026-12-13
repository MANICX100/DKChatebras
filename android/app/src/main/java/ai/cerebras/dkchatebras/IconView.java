package ai.cerebras.dkchatebras;

import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.View;

/**
 * Lightweight native Canvas vector icons matching Windows (gfx.zig) and Linux (gfx.c) 1:1.
 */
final class IconView extends View {
    enum Icon {
        BRAND, SIDEBAR, PLUS, TRASH, KEY, SEND, STOP, COPY, CHECK, CHEVRON_DOWN, CLOSE, EYE
    }

    private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF rect = new RectF();
    private Icon icon;
    private ColorStateList color;
    private float iconSizePx;

    IconView(Context context, Icon icon, ColorStateList color, int iconSizePx) {
        super(context);
        this.icon = icon;
        this.color = color;
        this.iconSizePx = iconSizePx;
        strokePaint.setStyle(Paint.Style.STROKE);
        strokePaint.setStrokeCap(Paint.Cap.ROUND);
        strokePaint.setStrokeJoin(Paint.Join.ROUND);
        fillPaint.setStyle(Paint.Style.FILL);
    }

    void setIcon(Icon icon) {
        if (this.icon != icon) {
            this.icon = icon;
            invalidate();
        }
    }

    void setColor(ColorStateList color) {
        if (this.color != color) {
            this.color = color;
            invalidate();
        }
    }

    void setIconAndColor(Icon icon, ColorStateList color) {
        if (this.icon != icon || this.color != color) {
            this.icon = icon;
            this.color = color;
            invalidate();
        }
    }

    @Override protected void drawableStateChanged() {
        super.drawableStateChanged();
        invalidate();
    }

    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float w = getWidth();
        float h = getHeight();
        float s = iconSizePx > 0 ? Math.min(iconSizePx, Math.min(w, h)) : Math.min(w, h);
        if (s <= 0f) return;

        float fx = (w - s) * 0.5f;
        float fy = (h - s) * 0.5f;
        float t = Math.max(1.6f * getResources().getDisplayMetrics().density / 2f, s * 0.105f);

        int tint = color.getColorForState(getDrawableState(), color.getDefaultColor());
        strokePaint.setColor(tint);
        strokePaint.setStrokeWidth(t);
        fillPaint.setColor(tint);

        switch (icon) {
            case BRAND: {
                float bw = s * 0.19f;
                float gap = s * 0.28f;
                float skew = s * 0.12f;
                float cx = fx + s * 0.5f;
                float cy = fy + s * 0.5f;
                strokePaint.setStrokeWidth(bw);
                canvas.drawLine(cx - gap + skew * 0.5f, cy - s * 0.22f, cx - gap - skew * 0.5f, cy + s * 0.22f, strokePaint);
                canvas.drawLine(cx + skew, cy - s * 0.42f, cx - skew, cy + s * 0.42f, strokePaint);
                canvas.drawLine(cx + gap + skew * 0.7f, cy - s * 0.30f, cx + gap - skew * 0.7f, cy + s * 0.30f, strokePaint);
                break;
            }
            case SIDEBAR: {
                float r = s * 0.14f;
                float sw = Math.max(1.5f, s * 0.085f);
                strokePaint.setStrokeWidth(sw);
                rect.set(fx + sw, fy + s * 0.12f, fx + s - sw, fy + s - s * 0.12f);
                canvas.drawRoundRect(rect, r, r, strokePaint);
                float dx = fx + s * 0.36f;
                canvas.drawLine(dx, rect.top, dx, rect.bottom, strokePaint);
                break;
            }
            case PLUS: {
                float m = s * 0.22f;
                canvas.drawLine(fx + s * 0.5f, fy + m, fx + s * 0.5f, fy + s - m, strokePaint);
                canvas.drawLine(fx + m, fy + s * 0.5f, fx + s - m, fy + s * 0.5f, strokePaint);
                break;
            }
            case TRASH: {
                canvas.drawLine(fx + s * 0.18f, fy + s * 0.26f, fx + s * 0.82f, fy + s * 0.26f, strokePaint);
                canvas.drawLine(fx + s * 0.38f, fy + s * 0.16f, fx + s * 0.62f, fy + s * 0.16f, strokePaint);
                canvas.drawLine(fx + s * 0.26f, fy + s * 0.28f, fx + s * 0.30f, fy + s * 0.84f, strokePaint);
                canvas.drawLine(fx + s * 0.74f, fy + s * 0.28f, fx + s * 0.70f, fy + s * 0.84f, strokePaint);
                canvas.drawLine(fx + s * 0.30f, fy + s * 0.84f, fx + s * 0.70f, fy + s * 0.84f, strokePaint);
                strokePaint.setStrokeWidth(t * 0.82f);
                canvas.drawLine(fx + s * 0.43f, fy + s * 0.42f, fx + s * 0.44f, fy + s * 0.70f, strokePaint);
                canvas.drawLine(fx + s * 0.57f, fy + s * 0.42f, fx + s * 0.56f, fy + s * 0.70f, strokePaint);
                break;
            }
            case KEY: {
                float cx = fx + s * 0.34f;
                float cy = fy + s * 0.5f;
                float r = s * 0.20f;
                strokePaint.setStrokeWidth(t * 0.92f);
                canvas.drawCircle(cx, cy, r, strokePaint);
                strokePaint.setStrokeWidth(t);
                canvas.drawLine(cx + r, cy, fx + s * 0.88f, cy, strokePaint);
                canvas.drawLine(fx + s * 0.72f, cy, fx + s * 0.72f, cy + s * 0.16f, strokePaint);
                canvas.drawLine(fx + s * 0.86f, cy, fx + s * 0.86f, cy + s * 0.14f, strokePaint);
                break;
            }
            case SEND: {
                float cx = fx + s * 0.5f;
                strokePaint.setStrokeWidth(t * 1.15f);
                canvas.drawLine(cx, fy + s * 0.22f, cx, fy + s * 0.78f, strokePaint);
                canvas.drawLine(cx, fy + s * 0.22f, fx + s * 0.26f, fy + s * 0.46f, strokePaint);
                canvas.drawLine(cx, fy + s * 0.22f, fx + s * 0.74f, fy + s * 0.46f, strokePaint);
                break;
            }
            case STOP: {
                float p = s * 0.26f;
                float r = s * 0.13f;
                rect.set(fx + p, fy + p, fx + s - p, fy + s - p);
                canvas.drawRoundRect(rect, r, r, fillPaint);
                break;
            }
            case COPY: {
                float sw = Math.max(1.4f, s * 0.09f);
                strokePaint.setStrokeWidth(sw);
                float d = s * 0.16f;
                float bw = s * 0.54f;
                float bh = s * 0.60f;
                float r = s * 0.12f;
                rect.set(fx + d + s * 0.14f, fy + s * 0.12f, fx + d + s * 0.14f + bw, fy + s * 0.12f + bh);
                canvas.drawRoundRect(rect, r, r, strokePaint);
                rect.set(fx + s * 0.14f, fy + d + s * 0.14f, fx + s * 0.14f + bw, fy + d + s * 0.14f + bh);
                canvas.drawRoundRect(rect, r, r, strokePaint);
                break;
            }
            case CHECK: {
                strokePaint.setStrokeWidth(t * 1.15f);
                canvas.drawLine(fx + s * 0.20f, fy + s * 0.52f, fx + s * 0.42f, fy + s * 0.74f, strokePaint);
                canvas.drawLine(fx + s * 0.42f, fy + s * 0.74f, fx + s * 0.82f, fy + s * 0.28f, strokePaint);
                break;
            }
            case CHEVRON_DOWN: {
                canvas.drawLine(fx + s * 0.24f, fy + s * 0.38f, fx + s * 0.50f, fy + s * 0.64f, strokePaint);
                canvas.drawLine(fx + s * 0.50f, fy + s * 0.64f, fx + s * 0.76f, fy + s * 0.38f, strokePaint);
                break;
            }
            case CLOSE: {
                float m = s * 0.26f;
                canvas.drawLine(fx + m, fy + m, fx + s - m, fy + s - m, strokePaint);
                canvas.drawLine(fx + s - m, fy + m, fx + m, fy + s - m, strokePaint);
                break;
            }
            case EYE: {
                float cy = fy + s * 0.5f;
                strokePaint.setStrokeWidth(t * 0.9f);
                canvas.drawLine(fx + s * 0.14f, cy, fx + s * 0.50f, fy + s * 0.26f, strokePaint);
                canvas.drawLine(fx + s * 0.50f, fy + s * 0.26f, fx + s * 0.86f, cy, strokePaint);
                canvas.drawLine(fx + s * 0.14f, cy, fx + s * 0.50f, fy + s * 0.74f, strokePaint);
                canvas.drawLine(fx + s * 0.50f, fy + s * 0.74f, fx + s * 0.86f, cy, strokePaint);
                canvas.drawCircle(fx + s * 0.50f, cy, s * 0.12f, fillPaint);
                break;
            }
        }
    }
}
