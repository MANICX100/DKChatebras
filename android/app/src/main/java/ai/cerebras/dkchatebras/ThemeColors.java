package ai.cerebras.dkchatebras;

import android.content.res.ColorStateList;
import android.graphics.drawable.GradientDrawable;
import android.view.View;
import android.view.ViewGroup;

/** The root propagates its activated state to all existing descendants.
 * Use the same state for content added later by the history and Markdown loaders. */
final class ThemeColors {
    private ThemeColors() {}

    private static final int[][] STATES = {{android.R.attr.state_activated}, {}};

    static ColorStateList pair(int dark, int light) {
        return new ColorStateList(STATES, new int[]{light, dark});
    }

    static GradientDrawable solid(ColorStateList colors) {
        GradientDrawable background = new GradientDrawable();
        background.setColor(colors);
        return background;
    }

    static final ViewGroup.OnHierarchyChangeListener INHERIT_THEME = new ViewGroup.OnHierarchyChangeListener() {
        @Override public void onChildViewAdded(View parent, View child) {
            child.setActivated(parent.isActivated());
        }

        @Override public void onChildViewRemoved(View parent, View child) {}
    };
}
