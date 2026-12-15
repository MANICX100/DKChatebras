package ai.cerebras.dkchatebras;

import static ai.cerebras.dkchatebras.ThemeColors.INHERIT_THEME;
import static ai.cerebras.dkchatebras.ThemeColors.pair;
import static ai.cerebras.dkchatebras.ThemeColors.solid;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.res.ColorStateList;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.text.Editable;
import android.text.InputType;
import android.text.SpannableStringBuilder;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.text.style.BackgroundColorSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.window.OnBackInvokedDispatcher;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public final class MainActivity extends Activity {
    private static final ColorStateList COL_WHITE = ColorStateList.valueOf(Color.WHITE);
    private static final ColorStateList COL_SELECTED = pair(0xff181f29, 0xffe1e9f3);
    private static final ColorStateList COL_BG              = pair(0xff000000, 0xfffafbfc);
    private static final ColorStateList COL_SIDEBAR         = pair(0xff000000, 0xfff0f3f7);
    private static final ColorStateList COL_TOPBAR          = pair(0xff000000, 0xffffffff);
    private static final ColorStateList COL_CARD            = pair(0xff000000, 0xffffffff);
    private static final ColorStateList COL_CARD_HOVER      = pair(0xff171e27, 0xffe7edf4);
    private static final ColorStateList COL_USER_CARD       = pair(0xff000000, 0xfffff2ed);
    private static final ColorStateList COL_USER_BORDER     = pair(0xff663328, 0xfff2c4b6);
    private static final ColorStateList COL_COMPOSER        = pair(0xff000000, 0xffffffff);
    private static final ColorStateList COL_INPUT_BG        = pair(0xff000000, 0xfff6f8fb);
    private static final ColorStateList COL_BORDER          = pair(0xff303a46, 0xffcbd4df);
    private static final ColorStateList COL_BORDER_SOFT     = pair(0xff242d38, 0xffdfe5ec);
    private static final ColorStateList COL_TEXT            = pair(0xfff1f4f7, 0xff182231);
    private static final ColorStateList COL_TEXT_SUB        = pair(0xff8e9aa8, 0xff47586b);
    private static final ColorStateList COL_TEXT_DIM        = pair(0xff5c6876, 0xff596a7e);
    private static final ColorStateList COL_ACCENT          = pair(0xffff5b38, 0xffc63716);
    private static final ColorStateList COL_SUCCESS         = pair(0xff64d795, 0xff147546);
    private static final ColorStateList COL_DANGER          = pair(0xffe04f4f, 0xffbb3038);
    private static final int COL_SCRIM         = Color.argb(150, 0, 0, 0);
    private static final ColorStateList COL_ACTIVE_ROW      = pair(0xff161d26, 0xffdbe4ef);
    private static final ColorStateList COL_MENU_BG         = pair(0xff000000, 0xffffffff);
    private static final ColorStateList COL_MODAL_BG        = pair(0xff000000, 0xffffffff);
    private static final ColorStateList COL_TOAST_BG        = pair(0xff19212c, 0xffe4ebf4);
    private static final ColorStateList COL_SEND_DISABLED   = pair(0xff1c232c, 0xffe1e7ef);
    private static final ColorStateList COL_TRASH_DIM       = pair(0xff38404a, 0xff97a4b4);

    private static final int SIDEBAR_WIDTH_DP     = 268;
    private static final int TOPBAR_HEIGHT_DP     = 54;
    private static final int COLLAPSE_BREAKPT_DP  = 740;
    private static final int MAX_CHAT_COL_DP      = 820;

    private static final String[] MODELS = {"gpt-oss-120b", "gemma-4-31b"};
    private static final String[] STARTER_PROMPTS = {
            "Compare quicksort vs mergesort in a concise Markdown table",
            "Explain how C LTO and inlining speed up native binaries",
            "Derive the monthly break-even formula cleanly with math",
    };

    private static final long STREAM_HAPTIC_INTERVAL_MS = 80;
    private static final long STREAM_PAINT_INTERVAL_MS = 16;

    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private final List<ConversationMeta> index = new ArrayList<>();
    private final SimpleDateFormat timeFmt = new SimpleDateFormat("MMM d \u00B7 HH:mm", Locale.getDefault());

    private ConversationStore store;
    private SecureApiKey secureApiKey;
    private CerebrasClient client;
    private ConversationMeta current;
    private List<Message> messages = new ArrayList<>();

    private int modelIdx = 0;
    private boolean generating = false;
    private boolean destroyed = false;
    private boolean hasApiKey = false;
    private static final String[] THEMES = {"Light", "Dark", "System"};
    private final TextView[] themeButtons = new TextView[THEMES.length];
    private String themeChoice;
    private int lastWidthDp, lastHeightDp;
    private boolean sidebarCollapsed = true;
    private boolean sidebarOpen = false;
    private boolean autoScroll = true;
    private boolean composerFocused = false;
    private boolean keyPeek = false;
    private boolean streamCaretVisible = true;
    private long lastStreamHapticAt = 0;
    private long lastStreamPaintAt = 0;
    private boolean streamPaintPending = false;
    private String pendingPrompt = null;

    // Streaming UI state
    private TextView activeStreamView = null;
    private final StringBuilder activeStreamFiltered = new StringBuilder();

    // Views
    private FrameLayout root;
    private LinearLayout shellRow;
    private FrameLayout sidebarSlot;
    private LinearLayout mainColumn;
    private View drawerScrim;
    private LinearLayout sidebarPanel;
    private LinearLayout historyList;
    private View footerStatusDot;
    private TextView footerStatusTitle;
    private TextView footerModelLabel;

    // Topbar views
    private TextView titleView;
    private LinearLayout modelPill;
    private TextView modelPillText;
    private View keyStatusDot;
    private TextView keyPillLabel;
    private IconView deleteChatIcon;
    private FrameLayout deleteChatBtn;

    // Chat & composer views
    private ScrollView messageScroll;
    private LinearLayout messageList;
    private LinearLayout composerBox;
    private EditText composer;
    private FrameLayout sendBtn;
    private IconView sendIcon;

    // Overlays (Model menu, API Key modal, Toast pill)
    private FrameLayout modelMenuOverlay;
    private LinearLayout modelMenuCard;
    private FrameLayout keyModalOverlay;
    private EditText keyModalInput;
    private IconView keyModalPeekIcon;
    private TextView keyModalRemoveBtn;
    private TextView toastPill;

    private final Runnable hideToastRunnable = () -> {
        if (toastPill != null) toastPill.setVisibility(View.GONE);
    };

    private final Runnable streamFlushRunnable = new Runnable() {
        @Override public void run() {
            streamPaintPending = false;
            if (destroyed || !generating || activeStreamView == null) return;
            paintStreamingView();
            lastStreamPaintAt = SystemClock.uptimeMillis();
        }
    };

    private final Runnable caretBlinkRunnable = new Runnable() {
        @Override public void run() {
            if (destroyed || !generating || activeStreamView == null) return;
            streamCaretVisible = !streamCaretVisible;
            paintStreamingView();
            mainHandler.postDelayed(this, 530);
        }
    };

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);

        store = new ConversationStore(this);
        secureApiKey = new SecureApiKey(this);
        client = new CerebrasClient(executor);
        hasApiKey = secureApiKey.exists();

        int widthDp = Math.round(getResources().getDisplayMetrics().widthPixels / density());
        sidebarCollapsed = widthDp < COLLAPSE_BREAKPT_DP;
        sidebarOpen = !sidebarCollapsed;

        themeChoice = getSharedPreferences("appearance", MODE_PRIVATE).getString("theme", "System");
        Configuration config = getResources().getConfiguration();
        lastWidthDp = config.screenWidthDp;
        lastHeightDp = config.screenHeightDp;
        buildInterface();
        applyTheme(config);

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::handleBack);
        }

        loadInitialData();
    }

    private void applyTheme(Configuration config) {
        boolean light = "Light".equals(themeChoice) || ("System".equals(themeChoice)
                && (config.uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_NO);
        root.setActivated(light);
        for (int i = 0; i < THEMES.length; i++) {
            TextView button = themeButtons[i];
            boolean active = THEMES[i].equals(themeChoice);
            button.setSelected(active);
            button.setTextColor(active ? COL_ACCENT : COL_TEXT_SUB);
            button.setBackground(roundRect(COL_CARD, 7, active ? COL_ACCENT : COL_BORDER, 1));
        }
        configureSystemBars(light);
        if (generating) paintStreamingView();
    }

    @SuppressWarnings("deprecation")
    private void configureSystemBars(boolean light) {
        int surface = COL_BG.getColorForState(root.getDrawableState(), COL_BG.getDefaultColor());
        getWindow().setStatusBarColor(surface);
        getWindow().setNavigationBarColor(Build.VERSION.SDK_INT >= 26 ? surface : COL_BG.getDefaultColor());
        View decor = getWindow().getDecorView();
        if (decor == null) return;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            WindowInsetsController ctrl = decor.getWindowInsetsController();
            if (ctrl != null) {
                int bars = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS |
                        WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
                ctrl.setSystemBarsAppearance(light ? bars : 0, bars);
            }
        } else {
            int flags = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR;
            if (Build.VERSION.SDK_INT >= 26) flags |= View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
            decor.setSystemUiVisibility(light ? flags : 0);
        }
    }

    private void buildInterface() {
        root = new FrameLayout(this);
        root.setBackground(solid(COL_BG));
        root.setOnApplyWindowInsetsListener((view, insets) -> {
            int top, bottom, left, right;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                android.graphics.Insets sys = insets.getInsets(
                        WindowInsets.Type.systemBars() | WindowInsets.Type.ime());
                top = sys.top;
                bottom = sys.bottom;
                left = sys.left;
                right = sys.right;
            } else {
                top = insets.getSystemWindowInsetTop();
                bottom = insets.getSystemWindowInsetBottom();
                left = insets.getSystemWindowInsetLeft();
                right = insets.getSystemWindowInsetRight();
            }
            view.setPadding(left, top, right, bottom);
            return insets;
        });
        setContentView(root);

        // Main horizontal shell: [docked sidebar slot (wide only)] [main column]
        shellRow = new LinearLayout(this);
        shellRow.setOrientation(LinearLayout.HORIZONTAL);
        root.addView(shellRow, match());

        sidebarSlot = new FrameLayout(this);
        shellRow.addView(sidebarSlot, new LinearLayout.LayoutParams(
                sidebarCollapsed ? 0 : dp(SIDEBAR_WIDTH_DP), ViewGroup.LayoutParams.MATCH_PARENT));

        mainColumn = new LinearLayout(this);
        mainColumn.setOrientation(LinearLayout.VERTICAL);
        mainColumn.setBackground(solid(COL_BG));
        shellRow.addView(mainColumn, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1f));

        mainColumn.addView(buildTopbar(), new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, dp(TOPBAR_HEIGHT_DP)));

        // Chat viewport
        messageScroll = new ScrollView(this);
        messageScroll.setFillViewport(true);
        messageScroll.setClipToPadding(false);
        messageScroll.setVerticalScrollBarEnabled(true);
        messageScroll.setBackground(solid(COL_BG));
        messageScroll.setOnScrollChangeListener((v, scrollX, scrollY, oldScrollX, oldScrollY) -> {
            View child = messageScroll.getChildAt(0);
            if (child != null) {
                int maxScroll = Math.max(0, child.getHeight() - messageScroll.getHeight());
                autoScroll = (scrollY >= maxScroll - dp(12));
            }
        });

        FrameLayout chatCenterWrap = new FrameLayout(this);
        messageList = new MaxWidthLinearLayout(this, dp(MAX_CHAT_COL_DP));
        messageList.setOrientation(LinearLayout.VERTICAL);
        messageList.setOnHierarchyChangeListener(INHERIT_THEME);
        messageList.setPadding(dp(12), dp(12), dp(12), dp(12));
        FrameLayout.LayoutParams listLp = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER_HORIZONTAL);
        chatCenterWrap.addView(messageList, listLp);
        messageScroll.addView(chatCenterWrap, matchWrapFrame());
        mainColumn.addView(messageScroll, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));

        mainColumn.addView(buildComposerArea(), new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        // Scrim & Sidebar
        drawerScrim = new View(this);
        drawerScrim.setBackgroundColor(COL_SCRIM);
        drawerScrim.setVisibility(View.GONE);
        drawerScrim.setOnClickListener(v -> setSidebarOpen(false));
        root.addView(drawerScrim, match());

        sidebarPanel = buildSidebarPanel();
        attachSidebarForCurrentMode();

        // Model dropdown overlay
        modelMenuOverlay = buildModelMenuOverlay();
        root.addView(modelMenuOverlay, match());

        // Floating toast pill (matching Windows/Linux paintToast)
        toastPill = new TextView(this);
        toastPill.setTextColor(COL_TEXT);
        toastPill.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
        toastPill.setPadding(dp(16), dp(8), dp(16), dp(8));
        toastPill.setBackground(roundRect(COL_TOAST_BG, 17, COL_BORDER, 1));
        toastPill.setVisibility(View.GONE);
        toastPill.setElevation(dp(8));
        FrameLayout.LayoutParams toastLp = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        toastLp.topMargin = dp(TOPBAR_HEIGHT_DP + 12);
        toastLp.leftMargin = dp(16);
        toastLp.rightMargin = dp(16);
        root.addView(toastPill, toastLp);

        // API Key modal overlay
        keyModalOverlay = buildKeyModalOverlay();
        root.addView(keyModalOverlay, match());

        updateHeaderControls();
        updateSidebarFooter();
    }

    private View buildTopbar() {
        LinearLayout outer = new LinearLayout(this);
        outer.setOrientation(LinearLayout.VERTICAL);
        outer.setBackground(solid(COL_TOPBAR));

        LinearLayout bar = new LinearLayout(this);
        bar.setOrientation(LinearLayout.HORIZONTAL);
        bar.setGravity(Gravity.CENTER_VERTICAL);
        bar.setPadding(dp(10), 0, dp(10), 0);

        // Sidebar toggle
        FrameLayout sbBtn = iconButton(IconView.Icon.SIDEBAR, COL_TEXT_SUB, 18, 36, "Toggle sidebar");
        sbBtn.setOnClickListener(v -> setSidebarOpen(!sidebarOpen));
        bar.addView(sbBtn, new LinearLayout.LayoutParams(dp(36), dp(36)));

        // Chat title
        titleView = new TextView(this);
        titleView.setText("DKChatebras");
        titleView.setTextColor(COL_TEXT);
        titleView.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f);
        titleView.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
        titleView.setSingleLine(true);
        titleView.setEllipsize(TextUtils.TruncateAt.END);
        titleView.setPadding(dp(8), 0, dp(8), 0);
        bar.addView(titleView, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

        boolean compactPhone = (getResources().getDisplayMetrics().widthPixels / density()) < 400f;

        // Model selector pill
        modelPill = new LinearLayout(this);
        modelPill.setOrientation(LinearLayout.HORIZONTAL);
        modelPill.setGravity(Gravity.CENTER_VERTICAL);
        modelPill.setPadding(dp(compactPhone ? 8 : 10), 0, dp(compactPhone ? 6 : 8), 0);
        modelPill.setBackground(roundRect(COL_CARD, 7, COL_BORDER, 1));
        modelPill.setClickable(true);
        modelPill.setFocusable(true);
        modelPill.setContentDescription("Choose model");
        modelPill.setOnClickListener(v -> {
            if (!generating) toggleModelMenu();
        });

        modelPillText = new TextView(this);
        modelPillText.setText(MODELS[modelIdx]);
        modelPillText.setTextColor(COL_TEXT);
        modelPillText.setTextSize(TypedValue.COMPLEX_UNIT_SP, compactPhone ? 11f : 12f);
        modelPillText.setTypeface(Typeface.MONOSPACE, Typeface.NORMAL);
        modelPillText.setSingleLine(true);
        modelPill.addView(modelPillText, wrap());

        IconView chev = new IconView(this, IconView.Icon.CHEVRON_DOWN, COL_TEXT_SUB, dp(13));
        LinearLayout.LayoutParams chevLp = new LinearLayout.LayoutParams(dp(16), dp(16));
        chevLp.setMarginStart(dp(4));
        modelPill.addView(chev, chevLp);

        LinearLayout.LayoutParams modLp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(32));
        bar.addView(modelPill, modLp);

        // API Key pill with status dot
        LinearLayout keyPill = new LinearLayout(this);
        keyPill.setOrientation(LinearLayout.HORIZONTAL);
        keyPill.setGravity(Gravity.CENTER_VERTICAL);
        keyPill.setPadding(dp(compactPhone ? 8 : 10), 0, dp(compactPhone ? 8 : 10), 0);
        keyPill.setBackground(roundRect(COL_CARD, 7, COL_BORDER, 1));
        keyPill.setClickable(true);
        keyPill.setFocusable(true);
        keyPill.setContentDescription("Manage Cerebras API key");
        keyPill.setOnClickListener(v -> openKeyModal());

        keyStatusDot = new View(this);
        LinearLayout.LayoutParams dotLp = new LinearLayout.LayoutParams(dp(7), dp(7));
        dotLp.setMarginEnd(dp(6));
        keyPill.addView(keyStatusDot, dotLp);

        keyPillLabel = new TextView(this);
        keyPillLabel.setText(compactPhone ? "Key" : "API Key");
        keyPillLabel.setTextColor(COL_TEXT);
        keyPillLabel.setTextSize(TypedValue.COMPLEX_UNIT_SP, compactPhone ? 12f : 13f);
        keyPillLabel.setSingleLine(true);
        keyPill.addView(keyPillLabel, wrap());

        LinearLayout.LayoutParams keyLp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(32));
        keyLp.setMarginStart(dp(6));
        bar.addView(keyPill, keyLp);

        // Delete current chat icon button
        deleteChatBtn = new FrameLayout(this);
        deleteChatBtn.setClickable(true);
        deleteChatBtn.setFocusable(true);
        deleteChatBtn.setContentDescription("Delete current chat");
        deleteChatIcon = new IconView(this, IconView.Icon.TRASH, COL_TRASH_DIM, dp(18));
        deleteChatBtn.addView(deleteChatIcon, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
        deleteChatBtn.setOnClickListener(v -> {
            if (current != null && !generating) deleteConversation(current);
        });
        LinearLayout.LayoutParams delLp = new LinearLayout.LayoutParams(dp(34), dp(34));
        delLp.setMarginStart(dp(4));
        bar.addView(deleteChatBtn, delLp);

        outer.addView(bar, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));

        View divider = new View(this);
        divider.setBackground(solid(COL_BORDER_SOFT));
        outer.addView(divider, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, Math.max(1, dp(1))));
        return outer;
    }

    private LinearLayout buildSidebarPanel() {
        LinearLayout outer = new LinearLayout(this);
        outer.setOrientation(LinearLayout.HORIZONTAL);
        outer.setBackground(solid(COL_SIDEBAR));
        outer.setClickable(true);

        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);

        // Brand header (54dp)
        LinearLayout brandRow = new LinearLayout(this);
        brandRow.setOrientation(LinearLayout.HORIZONTAL);
        brandRow.setGravity(Gravity.CENTER_VERTICAL);
        brandRow.setPadding(dp(18), dp(14), dp(14), dp(10));
        IconView brandIcon = new IconView(this, IconView.Icon.BRAND, COL_ACCENT, dp(22));
        brandRow.addView(brandIcon, new LinearLayout.LayoutParams(dp(24), dp(24)));
        TextView brandName = new TextView(this);
        brandName.setText("DKCHATEBRAS");
        brandName.setTextColor(COL_TEXT);
        brandName.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f);
        brandName.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
        LinearLayout.LayoutParams bnLp = wrap();
        bnLp.setMarginStart(dp(8));
        brandRow.addView(brandName, bnLp);
        panel.addView(brandRow, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(52)));

        // New Chat button
        LinearLayout newBtn = new LinearLayout(this);
        newBtn.setOrientation(LinearLayout.HORIZONTAL);
        newBtn.setGravity(Gravity.CENTER_VERTICAL);
        newBtn.setPadding(dp(12), 0, dp(12), 0);
        newBtn.setBackground(roundRect(COL_CARD, 9, COL_BORDER, 1));
        newBtn.setClickable(true);
        newBtn.setFocusable(true);
        newBtn.setOnClickListener(v -> actionNewChat());
        IconView plusIcon = new IconView(this, IconView.Icon.PLUS, COL_ACCENT, dp(18));
        newBtn.addView(plusIcon, new LinearLayout.LayoutParams(dp(20), dp(20)));
        TextView newLbl = new TextView(this);
        newLbl.setText("New Chat");
        newLbl.setTextColor(COL_TEXT);
        newLbl.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
        newLbl.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
        LinearLayout.LayoutParams nlLp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
        nlLp.setMarginStart(dp(8));
        newBtn.addView(newLbl, nlLp);

        LinearLayout.LayoutParams nbLp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(42));
        nbLp.setMargins(dp(14), dp(4), dp(14), dp(14));
        panel.addView(newBtn, nbLp);

        // History heading
        TextView convHdr = new TextView(this);
        convHdr.setText(R.string.conversations);
        convHdr.setTextColor(COL_TEXT_DIM);
        convHdr.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10f);
        convHdr.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
        convHdr.setLetterSpacing(0.06f);
        convHdr.setPadding(dp(20), dp(4), dp(14), dp(8));
        panel.addView(convHdr, matchWrap());

        // History list scroll
        ScrollView histScroll = new ScrollView(this);
        histScroll.setFillViewport(true);
        historyList = new LinearLayout(this);
        historyList.setOrientation(LinearLayout.VERTICAL);
        historyList.setOnHierarchyChangeListener(INHERIT_THEME);
        historyList.setPadding(dp(10), 0, dp(10), dp(8));
        histScroll.addView(historyList, matchWrapFrame());
        panel.addView(histScroll, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));

        LinearLayout themes = new LinearLayout(this);
        themes.setPadding(dp(12), dp(8), dp(12), dp(12));
        for (int i = 0; i < THEMES.length; i++) {
            String choice = THEMES[i];
            TextView button = new TextView(this);
            themeButtons[i] = button;
            button.setText(choice);
            button.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
            button.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
            button.setGravity(Gravity.CENTER);
            button.setFocusable(true);
            button.setOnClickListener(v -> {
                if (choice.equals(themeChoice)) return;
                themeChoice = choice;
                getSharedPreferences("appearance", MODE_PRIVATE).edit().putString("theme", choice).apply();
                applyTheme(getResources().getConfiguration());
            });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, dp(48), 1f);
            lp.setMargins(dp(2), 0, dp(2), 0);
            themes.addView(button, lp);
        }
        panel.addView(themes, matchWrap());

        // Sidebar footer (status dot + Cerebras Ready / API Key Needed + model)
        View footDiv = new View(this);
        footDiv.setBackground(solid(COL_BORDER_SOFT));
        LinearLayout.LayoutParams fdLp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, Math.max(1, dp(1)));
        fdLp.setMargins(dp(14), 0, dp(14), 0);
        panel.addView(footDiv, fdLp);

        LinearLayout footer = new LinearLayout(this);
        footer.setOrientation(LinearLayout.HORIZONTAL);
        footer.setGravity(Gravity.CENTER_VERTICAL);
        footer.setPadding(dp(20), dp(8), dp(14), dp(8));
        footer.setClickable(true);
        footer.setFocusable(true);
        footer.setOnClickListener(v -> {
            if (sidebarCollapsed) setSidebarOpen(false);
            openKeyModal();
        });

        footerStatusDot = new View(this);
        LinearLayout.LayoutParams fdotLp = new LinearLayout.LayoutParams(dp(8), dp(8));
        fdotLp.setMarginEnd(dp(10));
        footer.addView(footerStatusDot, fdotLp);

        LinearLayout footText = new LinearLayout(this);
        footText.setOrientation(LinearLayout.VERTICAL);
        footerStatusTitle = new TextView(this);
        footerStatusTitle.setTextColor(COL_TEXT);
        footerStatusTitle.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f);
        footerStatusTitle.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
        footText.addView(footerStatusTitle, matchWrap());

        footerModelLabel = new TextView(this);
        footerModelLabel.setTextColor(COL_TEXT_DIM);
        footerModelLabel.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10f);
        footerModelLabel.setTypeface(Typeface.MONOSPACE, Typeface.NORMAL);
        footText.addView(footerModelLabel, matchWrap());

        footer.addView(footText, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        panel.addView(footer, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(54)));

        outer.addView(panel, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1f));

        View rightBorder = new View(this);
        rightBorder.setBackground(solid(COL_BORDER_SOFT));
        outer.addView(rightBorder, new LinearLayout.LayoutParams(Math.max(1, dp(1)), ViewGroup.LayoutParams.MATCH_PARENT));

        return outer;
    }

    private void attachSidebarForCurrentMode() {
        ViewGroup parent = (ViewGroup) sidebarPanel.getParent();
        if (parent != null) parent.removeView(sidebarPanel);

        int sbPx = Math.min(dp(SIDEBAR_WIDTH_DP), getResources().getDisplayMetrics().widthPixels * 82 / 100);
        if (sidebarCollapsed) {
            sidebarSlot.getLayoutParams().width = 0;
            sidebarSlot.requestLayout();
            FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(sbPx, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.START);
            int idx = root.indexOfChild(drawerScrim) + 1;
            root.addView(sidebarPanel, idx, lp);
            sidebarPanel.setElevation(dp(12));
            sidebarPanel.setVisibility(sidebarOpen ? View.VISIBLE : View.INVISIBLE);
            sidebarPanel.setTranslationX(sidebarOpen ? 0f : -sbPx);
            drawerScrim.setVisibility(sidebarOpen ? View.VISIBLE : View.GONE);
        } else {
            drawerScrim.setVisibility(View.GONE);
            sidebarPanel.setElevation(0f);
            sidebarPanel.setTranslationX(0f);
            sidebarPanel.setVisibility(View.VISIBLE);
            sidebarSlot.addView(sidebarPanel, match());
            sidebarSlot.getLayoutParams().width = sidebarOpen ? dp(SIDEBAR_WIDTH_DP) : 0;
            sidebarSlot.requestLayout();
        }
    }

    private void setSidebarOpen(boolean open) {
        if (sidebarOpen == open && (!sidebarCollapsed || (sidebarPanel.getVisibility() == View.VISIBLE) == open)) return;
        sidebarOpen = open;
        if (sidebarCollapsed) {
            int width = sidebarPanel.getWidth() > 0 ? sidebarPanel.getWidth() : dp(SIDEBAR_WIDTH_DP);
            if (open) {
                refreshHistory();
                sidebarPanel.setTranslationX(-width);
                sidebarPanel.setVisibility(View.VISIBLE);
                drawerScrim.setAlpha(0f);
                drawerScrim.setVisibility(View.VISIBLE);
                drawerScrim.animate().alpha(1f).setDuration(160).start();
                sidebarPanel.animate().translationX(0f).setDuration(160).start();
            } else {
                drawerScrim.animate().alpha(0f).setDuration(140).start();
                sidebarPanel.animate().translationX(-width).setDuration(140).withEndAction(() -> {
                    if (!sidebarOpen && sidebarCollapsed) {
                        sidebarPanel.setVisibility(View.INVISIBLE);
                        drawerScrim.setVisibility(View.GONE);
                    }
                }).start();
            }
        } else {
            sidebarSlot.getLayoutParams().width = open ? dp(SIDEBAR_WIDTH_DP) : 0;
            sidebarSlot.requestLayout();
        }
    }

    private View buildComposerArea() {
        FrameLayout wrap = new FrameLayout(this);
        wrap.setBackground(solid(COL_BG));
        wrap.setPadding(dp(12), dp(6), dp(12), dp(12));

        composerBox = new MaxWidthLinearLayout(this, dp(MAX_CHAT_COL_DP));
        composerBox.setOrientation(LinearLayout.HORIZONTAL);
        composerBox.setGravity(Gravity.BOTTOM);
        composerBox.setPadding(dp(14), dp(8), dp(8), dp(8));
        composerBox.setBackground(roundRect(COL_COMPOSER, 14, COL_BORDER, 1));

        composer = new EditText(this);
        composer.setHint("Message DKChatebras...");
        composer.setTextColor(COL_TEXT);
        composer.setHintTextColor(COL_TEXT_DIM);
        composer.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f);
        composer.setMinLines(1);
        composer.setMaxLines(5);
        composer.setBackground(null);
        composer.setPadding(dp(2), dp(6), dp(8), dp(6));
        composer.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        composer.setImeOptions(EditorInfo.IME_ACTION_SEND);
        composer.setOnEditorActionListener((v, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_SEND) {
                beginSendPrompt(composer.getText().toString());
                return true;
            }
            return false;
        });
        composer.setOnFocusChangeListener((v, hasFocus) -> {
            composerFocused = hasFocus;
            updateComposerChrome();
        });
        composer.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {}
            @Override public void afterTextChanged(Editable s) { updateComposerChrome(); }
        });

        LinearLayout.LayoutParams edLp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
        edLp.gravity = Gravity.CENTER_VERTICAL;
        composerBox.addView(composer, edLp);

        sendBtn = new FrameLayout(this);
        sendBtn.setClickable(true);
        sendBtn.setFocusable(true);
        sendBtn.setContentDescription("Send message");
        sendIcon = new IconView(this, IconView.Icon.SEND, COL_TEXT_DIM, dp(18));
        sendBtn.addView(sendIcon, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
        sendBtn.setOnClickListener(v -> {
            if (generating) actionStopGeneration();
            else beginSendPrompt(composer.getText().toString());
        });
        LinearLayout.LayoutParams sbLp = new LinearLayout.LayoutParams(dp(36), dp(36));
        sbLp.setMarginStart(dp(6));
        composerBox.addView(sendBtn, sbLp);

        FrameLayout.LayoutParams boxLp = new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER_HORIZONTAL);
        wrap.addView(composerBox, boxLp);

        updateComposerChrome();
        return wrap;
    }

    private FrameLayout buildModelMenuOverlay() {
        FrameLayout overlay = new FrameLayout(this);
        overlay.setVisibility(View.GONE);
        overlay.setClickable(true);
        overlay.setOnClickListener(v -> closeModelMenu());

        modelMenuCard = new LinearLayout(this);
        modelMenuCard.setOrientation(LinearLayout.VERTICAL);
        modelMenuCard.setOnHierarchyChangeListener(INHERIT_THEME);
        modelMenuCard.setPadding(dp(6), dp(6), dp(6), dp(6));
        modelMenuCard.setBackground(roundRect(COL_MENU_BG, 10, COL_BORDER, 1));
        modelMenuCard.setElevation(dp(12));
        modelMenuCard.setClickable(true);

        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(dp(196), ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP | Gravity.END);
        lp.topMargin = dp(TOPBAR_HEIGHT_DP + 6);
        lp.rightMargin = dp(52);
        overlay.addView(modelMenuCard, lp);
        return overlay;
    }

    private void toggleModelMenu() {
        if (modelMenuOverlay.getVisibility() == View.VISIBLE) {
            closeModelMenu();
        } else {
            rebuildModelMenuItems();
            modelMenuOverlay.setVisibility(View.VISIBLE);
            modelPill.setBackground(roundRect(COL_CARD_HOVER, 7, COL_ACCENT, 1));
        }
    }

    private void closeModelMenu() {
        if (modelMenuOverlay.getVisibility() != View.VISIBLE) return;
        modelMenuOverlay.setVisibility(View.GONE);
        modelPill.setBackground(roundRect(COL_CARD, 7, COL_BORDER, 1));
    }

    private void rebuildModelMenuItems() {
        modelMenuCard.removeAllViews();
        for (int i = 0; i < MODELS.length; i++) {
            final int idx = i;
            boolean sel = (i == modelIdx);
            LinearLayout row = new LinearLayout(this);
            row.setOrientation(LinearLayout.HORIZONTAL);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(dp(10), dp(8), dp(10), dp(8));
            if (sel) row.setBackground(roundRect(COL_SELECTED, 6, null, 0));
            row.setClickable(true);
            row.setFocusable(true);
            row.setOnClickListener(v -> {
                modelIdx = idx;
                if (current != null && !generating) {
                    current.model = MODELS[idx];
                    current.updatedAt = System.currentTimeMillis();
                    saveCurrent();
                }
                closeModelMenu();
                updateHeaderControls();
                updateSidebarFooter();
            });

            TextView tv = new TextView(this);
            tv.setText(MODELS[i]);
            tv.setTextColor(sel ? COL_TEXT : COL_TEXT_SUB);
            tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f);
            tv.setTypeface(Typeface.MONOSPACE, Typeface.NORMAL);
            row.addView(tv, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

            if (sel) {
                IconView chk = new IconView(this, IconView.Icon.CHECK, COL_ACCENT, dp(14));
                row.addView(chk, new LinearLayout.LayoutParams(dp(16), dp(16)));
            }

            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(36));
            if (i > 0) lp.topMargin = dp(2);
            modelMenuCard.addView(row, lp);
        }
    }

    private FrameLayout buildKeyModalOverlay() {
        FrameLayout overlay = new FrameLayout(this);
        overlay.setBackgroundColor(COL_SCRIM);
        overlay.setVisibility(View.GONE);
        overlay.setClickable(true);
        overlay.setElevation(dp(16));
        overlay.setOnClickListener(v -> closeKeyModal());

        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(dp(22), dp(20), dp(22), dp(18));
        card.setBackground(roundRect(COL_MODAL_BG, 14, COL_BORDER, 1));
        card.setClickable(true);

        // Header: Key icon + "Connect to Cerebras"
        LinearLayout hdr = new LinearLayout(this);
        hdr.setOrientation(LinearLayout.HORIZONTAL);
        hdr.setGravity(Gravity.CENTER_VERTICAL);
        IconView keyIcon = new IconView(this, IconView.Icon.KEY, COL_ACCENT, dp(20));
        hdr.addView(keyIcon, new LinearLayout.LayoutParams(dp(22), dp(22)));
        TextView hdrTitle = new TextView(this);
        hdrTitle.setText("Connect to Cerebras");
        hdrTitle.setTextColor(COL_TEXT);
        hdrTitle.setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f);
        hdrTitle.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
        LinearLayout.LayoutParams htLp = wrap();
        htLp.setMarginStart(dp(10));
        hdr.addView(hdrTitle, htLp);
        card.addView(hdr, matchWrap());

        // Description
        TextView desc = new TextView(this);
        desc.setText("Stored encrypted with Android Keystore (AES-GCM).\nSent directly to api.cerebras.ai and nowhere else.");
        desc.setTextColor(COL_TEXT_SUB);
        desc.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
        desc.setLineSpacing(dp(2), 1.0f);
        LinearLayout.LayoutParams descLp = matchWrap();
        descLp.topMargin = dp(10);
        descLp.bottomMargin = dp(14);
        card.addView(desc, descLp);

        // Input box + eye peek toggle
        LinearLayout inputRow = new LinearLayout(this);
        inputRow.setOrientation(LinearLayout.HORIZONTAL);
        inputRow.setGravity(Gravity.CENTER_VERTICAL);
        inputRow.setPadding(dp(12), dp(4), dp(4), dp(4));
        inputRow.setBackground(roundRect(COL_INPUT_BG, 8, COL_ACCENT, 1));

        keyModalInput = new EditText(this);
        keyModalInput.setTextColor(COL_TEXT);
        keyModalInput.setHintTextColor(COL_TEXT_DIM);
        keyModalInput.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
        keyModalInput.setTypeface(Typeface.MONOSPACE, Typeface.NORMAL);
        keyModalInput.setSingleLine(true);
        keyModalInput.setBackground(null);
        keyModalInput.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        keyModalInput.setImeOptions(EditorInfo.IME_ACTION_DONE);
        keyModalInput.setOnEditorActionListener((v, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_DONE) {
                actionSaveKey();
                return true;
            }
            return false;
        });
        inputRow.addView(keyModalInput, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

        FrameLayout peekBtn = new FrameLayout(this);
        peekBtn.setClickable(true);
        peekBtn.setFocusable(true);
        peekBtn.setContentDescription("Toggle API key visibility");
        keyModalPeekIcon = new IconView(this, IconView.Icon.EYE, COL_TEXT_SUB, dp(18));
        peekBtn.addView(keyModalPeekIcon, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
        peekBtn.setOnClickListener(v -> {
            keyPeek = !keyPeek;
            int sel = keyModalInput.getSelectionEnd();
            keyModalInput.setInputType(InputType.TYPE_CLASS_TEXT |
                    (keyPeek ? InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD : InputType.TYPE_TEXT_VARIATION_PASSWORD));
            keyModalInput.setTypeface(Typeface.MONOSPACE, Typeface.NORMAL);
            if (sel >= 0) keyModalInput.setSelection(Math.min(sel, keyModalInput.getText().length()));
            keyModalPeekIcon.setColor(keyPeek ? COL_ACCENT : COL_TEXT_SUB);
        });
        inputRow.addView(peekBtn, new LinearLayout.LayoutParams(dp(34), dp(34)));
        card.addView(inputRow, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(44)));

        // Action row: [Remove] ... [Cancel] [Save Key]
        LinearLayout actions = new LinearLayout(this);
        actions.setOrientation(LinearLayout.HORIZONTAL);
        actions.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams actLp = matchWrap();
        actLp.topMargin = dp(18);

        keyModalRemoveBtn = modalButton("Remove", COL_DANGER, COL_CARD, COL_BORDER, false);
        keyModalRemoveBtn.setOnClickListener(v -> actionClearKey());
        actions.addView(keyModalRemoveBtn, new LinearLayout.LayoutParams(dp(86), dp(36)));

        View spacer = new View(this);
        actions.addView(spacer, new LinearLayout.LayoutParams(0, 1, 1f));

        TextView cancelBtn = modalButton("Cancel", COL_TEXT_SUB, COL_CARD, COL_BORDER, false);
        cancelBtn.setOnClickListener(v -> closeKeyModal());
        actions.addView(cancelBtn, new LinearLayout.LayoutParams(dp(78), dp(36)));

        TextView saveBtn = modalButton("Save Key", COL_WHITE, COL_ACCENT, null, true);
        saveBtn.setOnClickListener(v -> actionSaveKey());
        LinearLayout.LayoutParams savLp = new LinearLayout.LayoutParams(dp(92), dp(36));
        savLp.setMarginStart(dp(8));
        actions.addView(saveBtn, savLp);

        card.addView(actions, actLp);

        int modalW = Math.min(dp(440), getResources().getDisplayMetrics().widthPixels - dp(32));
        FrameLayout.LayoutParams cardLp = new FrameLayout.LayoutParams(modalW, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER);
        overlay.addView(card, cardLp);
        return overlay;
    }

    private TextView modalButton(String label, ColorStateList textColor, ColorStateList bgColor, ColorStateList strokeColor, boolean bold) {
        TextView tv = new TextView(this);
        tv.setText(label);
        tv.setTextColor(textColor);
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
        tv.setTypeface(Typeface.SANS_SERIF, bold ? Typeface.BOLD : Typeface.NORMAL);
        tv.setGravity(Gravity.CENTER);
        tv.setBackground(roundRect(bgColor, 8, strokeColor, strokeColor == null ? 0 : 1));
        tv.setClickable(true);
        tv.setFocusable(true);
        return tv;
    }

    private void openKeyModal() {
        closeModelMenu();
        keyPeek = false;
        keyModalInput.setText("");
        keyModalInput.setHint(hasApiKey ? "Enter new key to replace saved key..." : "csk-...");
        keyModalInput.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        keyModalInput.setTypeface(Typeface.MONOSPACE, Typeface.NORMAL);
        keyModalPeekIcon.setColor(COL_TEXT_SUB);
        keyModalRemoveBtn.setVisibility(hasApiKey ? View.VISIBLE : View.INVISIBLE);
        keyModalOverlay.setVisibility(View.VISIBLE);
        keyModalInput.requestFocus();
    }

    private void closeKeyModal() {
        if (keyModalOverlay.getVisibility() != View.VISIBLE) return;
        keyModalInput.setText("");
        hideKeyboard(keyModalInput);
        keyModalOverlay.setVisibility(View.GONE);
    }

    private void actionSaveKey() {
        String value = keyModalInput.getText().toString().trim();
        if (value.isEmpty()) {
            showToast("Enter an API key first");
            return;
        }
        try {
            secureApiKey.save(value);
            hasApiKey = true;
            closeKeyModal();
            updateHeaderControls();
            updateSidebarFooter();
            showToast("API key saved (Android Keystore)");
            if (pendingPrompt != null) {
                String p = pendingPrompt;
                pendingPrompt = null;
                beginSendPrompt(p);
            }
        } catch (Exception error) {
            showToast("Could not save API key: " + error.getMessage());
        }
    }

    private void actionClearKey() {
        if (generating) actionStopGeneration();
        try {
            secureApiKey.remove();
            hasApiKey = false;
            closeKeyModal();
            updateHeaderControls();
            updateSidebarFooter();
            showToast("API key removed");
        } catch (Exception error) {
            showToast("Could not remove API key: " + error.getMessage());
        }
    }

    private void loadInitialData() {
        executor.execute(() -> {
            try {
                List<ConversationMeta> loaded = store.loadIndex();
                runOnUiThread(() -> {
                    if (destroyed) return;
                    index.clear();
                    index.addAll(loaded);
                    current = null;
                    messages = new ArrayList<>();
                    refreshHistory();
                    renderMessages();
                    updateHeaderControls();
                    updateSidebarFooter();
                });
            } catch (Exception error) {
                reportStorageError(error);
            }
        });
    }

    private void actionNewChat() {
        if (generating) {
            showToast("Stop the current response before starting a new chat");
            return;
        }
        closeModelMenu();
        if (sidebarCollapsed) setSidebarOpen(false);
        current = null;
        messages = new ArrayList<>();
        refreshHistory();
        renderMessages();
        updateHeaderControls();
        composer.requestFocus();
    }

    private void selectConversation(ConversationMeta selected) {
        if (selected == current) {
            if (sidebarCollapsed) setSidebarOpen(false);
            return;
        }
        if (generating) {
            showToast("Stop the current response before switching chats");
            return;
        }
        if (sidebarCollapsed) setSidebarOpen(false);
        executor.execute(() -> {
            try {
                List<Message> loaded = store.loadConversation(selected.id);
                runOnUiThread(() -> {
                    if (destroyed) return;
                    current = selected;
                    modelIdx = findModelIndex(selected.model);
                    messages = loaded;
                    autoScroll = true;
                    refreshHistory();
                    renderMessages();
                    updateHeaderControls();
                    updateSidebarFooter();
                });
            } catch (Exception error) {
                reportStorageError(error);
            }
        });
    }

    private void deleteConversation(ConversationMeta meta) {
        if (generating) return;
        executor.execute(() -> {
            try {
                store.delete(index, meta);
                runOnUiThread(() -> {
                    if (destroyed) return;
                    if (meta == current) {
                        current = null;
                        messages = new ArrayList<>();
                        renderMessages();
                    }
                    refreshHistory();
                    updateHeaderControls();
                    showToast("Chat deleted");
                });
            } catch (Exception error) {
                reportStorageError(error);
            }
        });
    }

    private void beginSendPrompt(String raw) {
        if (generating || raw == null) return;
        String prompt = raw.trim();
        if (prompt.isEmpty()) return;

        final String key;
        try {
            key = secureApiKey.read();
        } catch (Exception error) {
            showToast(error.getMessage());
            pendingPrompt = prompt;
            openKeyModal();
            return;
        }
        if (key == null || key.isEmpty()) {
            pendingPrompt = prompt;
            openKeyModal();
            showToast("Add your Cerebras API key, then send again");
            return;
        }

        composer.setText("");
        hideKeyboard(composer);

        String model = MODELS[modelIdx];
        if (current == null) {
            current = new ConversationMeta(
                    java.util.UUID.randomUUID().toString(),
                    titleFrom(prompt),
                    model,
                    System.currentTimeMillis());
            index.add(0, current);
            messages = new ArrayList<>();
        } else {
            if (messages.isEmpty()) current.title = titleFrom(prompt);
            current.model = model;
            current.updatedAt = System.currentTimeMillis();
            index.remove(current);
            index.add(0, current);
        }

        Message userMsg = new Message("user", prompt);
        Message assistantMsg = new Message("assistant", "");
        messages.add(userMsg);
        saveCurrent();
        messages.add(assistantMsg);

        autoScroll = true;
        activeStreamFiltered.setLength(0);
        streamCaretVisible = true;
        setGenerating(true);

        if (messageList.getChildCount() > 0 && "empty".equals(messageList.getTag())) {
            messageList.removeAllViews();
            messageList.setTag(null);
        }
        messageList.addView(buildMessageCard(userMsg, false));
        View assistantCard = buildMessageCard(assistantMsg, true);
        messageList.addView(assistantCard);
        activeStreamView = assistantCard.findViewWithTag("stream_text");
        final LinearLayout assistantBody = assistantCard.findViewWithTag("msg_body");

        refreshHistory();
        updateHeaderControls();
        scrollToBottomIfAuto();
        mainHandler.removeCallbacks(caretBlinkRunnable);
        mainHandler.postDelayed(caretBlinkRunnable, 530);

        final ConversationMeta genChat = current;
        final List<Message> requestMessages = new ArrayList<>(messages.subList(0, messages.size() - 1));

        client.stream(key, model, requestMessages, new CerebrasClient.Listener() {
            @Override public void onDelta(String text) {
                final String filtered = NativeMarkdown.filterStreamText(text);
                runOnUiThread(() -> {
                    if (destroyed || current != genChat || !generating) return;
                    assistantMsg.content += text;
                    activeStreamFiltered.append(filtered);
                    scheduleStreamPaint();
                    if (activeStreamView != null) performStreamHaptic(activeStreamView);
                });
            }

            @Override public void onComplete() {
                runOnUiThread(() -> finishGeneration(genChat, assistantMsg, assistantBody, null));
            }

            @Override public void onError(String error) {
                runOnUiThread(() -> finishGeneration(genChat, assistantMsg, assistantBody, error));
            }
        });
    }

    private void scheduleStreamPaint() {
        long now = SystemClock.uptimeMillis();
        if (now - lastStreamPaintAt >= STREAM_PAINT_INTERVAL_MS) {
            mainHandler.removeCallbacks(streamFlushRunnable);
            streamPaintPending = false;
            paintStreamingView();
            lastStreamPaintAt = now;
        } else if (!streamPaintPending) {
            streamPaintPending = true;
            mainHandler.postDelayed(streamFlushRunnable, STREAM_PAINT_INTERVAL_MS - (now - lastStreamPaintAt));
        }
    }

    private void paintStreamingView() {
        if (activeStreamView == null) return;
        SpannableStringBuilder sb = new SpannableStringBuilder(activeStreamFiltered);
        if (generating && streamCaretVisible) {
            int s = sb.length();
            sb.append(" ");
            int accent = COL_ACCENT.getColorForState(root.getDrawableState(), COL_ACCENT.getDefaultColor());
            sb.setSpan(new BackgroundColorSpan(accent), s, s + 1, SpannableStringBuilder.SPAN_EXCLUSIVE_EXCLUSIVE);
        }
        activeStreamView.setText(sb);
        scrollToBottomIfAuto();
    }

    private void finishGeneration(ConversationMeta chat, Message assistant, LinearLayout bodyContainer, String error) {
        if (destroyed || current != chat || !generating) return;
        mainHandler.removeCallbacks(streamFlushRunnable);
        mainHandler.removeCallbacks(caretBlinkRunnable);
        streamPaintPending = false;

        boolean hadContent = !assistant.content.isEmpty();
        if (!hadContent) {
            if (error != null && !error.isEmpty()) assistant.content = error;
            else assistant.content = "Generation stopped.";
        }
        if (error != null && !error.isEmpty()) showToast(error);

        activeStreamView = null;
        setGenerating(false);

        final String finalContent = assistant.content;
        executor.execute(() -> {
            NativeMarkdown.Doc doc = MarkdownRenderer.parse(finalContent);
            runOnUiThread(() -> {
                if (destroyed || bodyContainer == null || !bodyContainer.isAttachedToWindow()) return;
                MarkdownRenderer.populate(MainActivity.this, bodyContainer, doc, finalContent);
                scrollToBottomIfAuto();
            });
        });

        chat.updatedAt = System.currentTimeMillis();
        if (hadContent) saveCurrent();
        refreshHistory();
        updateHeaderControls();
    }

    private void actionStopGeneration() {
        if (!generating) return;
        client.stop();
    }

    private void performStreamHaptic(View v) {
        long now = SystemClock.uptimeMillis();
        if (!v.isAttachedToWindow() || now - lastStreamHapticAt < STREAM_HAPTIC_INTERVAL_MS) return;
        lastStreamHapticAt = now;
        v.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK);
    }

    private void saveCurrent() {
        if (current == null) return;
        final ConversationMeta meta = current;
        final List<Message> snapshot = new ArrayList<>(messages.size());
        for (Message m : messages) snapshot.add(new Message(m.role, m.content, m.createdAt));
        final List<ConversationMeta> indexSnap = new ArrayList<>(index);
        executor.execute(() -> {
            try {
                store.saveConversation(meta, snapshot);
                store.saveIndex(indexSnap);
            } catch (Exception error) {
                reportStorageError(error);
            }
        });
    }

    private void renderMessages() {
        messageList.removeAllViews();
        messageList.setTag(null);
        activeStreamView = null;

        if (messages == null || messages.isEmpty()) {
            messageList.setTag("empty");
            messageList.addView(buildEmptyState(), new LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
            return;
        }

        for (int i = 0; i < messages.size(); i++) {
            Message msg = messages.get(i);
            boolean isLiveStream = generating && i + 1 == messages.size() && !"user".equals(msg.role);
            messageList.addView(buildMessageCard(msg, isLiveStream));
        }
        scrollToBottomIfAuto();
    }

    private View buildEmptyState() {
        int heightDp = Math.round(getResources().getDisplayMetrics().heightPixels / density());
        boolean compactH = heightDp < 480;

        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setGravity(Gravity.CENTER_HORIZONTAL);
        box.setPadding(dp(8), dp(compactH ? 12 : 48), dp(8), dp(16));

        // 68dp dark circle + border + 30dp coral brand icon
        int badgeDp = compactH ? 52 : 68;
        FrameLayout badge = new FrameLayout(this);
        badge.setBackground(roundRect(COL_CARD, badgeDp / 2, COL_BORDER, 1));
        IconView logo = new IconView(this, IconView.Icon.BRAND, COL_ACCENT, dp(compactH ? 24 : 30));
        badge.addView(logo, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
        box.addView(badge, new LinearLayout.LayoutParams(dp(badgeDp), dp(badgeDp)));

        TextView title = new TextView(this);
        title.setText("DKChatebras");
        title.setTextColor(COL_TEXT);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, compactH ? 22f : 28f);
        title.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
        LinearLayout.LayoutParams tLp = wrap();
        tLp.topMargin = dp(compactH ? 10 : 20);
        box.addView(title, tLp);

        TextView sub = new TextView(this);
        sub.setText("Native Android Cerebras client \u00B7 Direct HTTPS streaming");
        sub.setTextColor(COL_TEXT_SUB);
        sub.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
        sub.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams sLp = wrap();
        sLp.topMargin = dp(4);
        sLp.bottomMargin = dp(compactH ? 14 : 28);
        box.addView(sub, sLp);

        // 3 Starter prompt cards (3-column on wide screens, stacked on narrow phones)
        int availDp = Math.round(getResources().getDisplayMetrics().widthPixels / density())
                - (sidebarOpen && !sidebarCollapsed ? SIDEBAR_WIDTH_DP : 0) - 48;
        boolean stacked = availDp < 480;

        LinearLayout cards = new MaxWidthLinearLayout(this, dp(stacked ? 380 : 640));
        cards.setOrientation(stacked ? LinearLayout.VERTICAL : LinearLayout.HORIZONTAL);
        cards.setGravity(Gravity.CENTER_HORIZONTAL);

        for (int i = 0; i < STARTER_PROMPTS.length; i++) {
            final String prompt = STARTER_PROMPTS[i];
            TextView card = new TextView(this);
            card.setText(prompt);
            card.setTextColor(COL_TEXT_SUB);
            card.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f);
            card.setLineSpacing(dp(2), 1.0f);
            card.setPadding(dp(12), dp(10), dp(12), dp(10));
            card.setBackground(roundRect(COL_CARD, 10, COL_BORDER, 1));
            card.setClickable(true);
            card.setFocusable(true);
            card.setOnClickListener(v -> beginSendPrompt(prompt));

            LinearLayout.LayoutParams cLp;
            if (stacked) {
                cLp = new LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
                if (i > 0) cLp.topMargin = dp(10);
            } else {
                cLp = new LinearLayout.LayoutParams(0, dp(compactH ? 68 : 80), 1f);
                if (i > 0) cLp.setMarginStart(dp(10));
            }
            cards.addView(card, cLp);
        }

        LinearLayout.LayoutParams cardsLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        cardsLp.gravity = Gravity.CENTER_HORIZONTAL;
        box.addView(cards, cardsLp);
        return box;
    }

    private View buildMessageCard(Message msg, boolean streamingPlaceholder) {
        boolean isUser = "user".equals(msg.role);
        int screenDp = Math.round(getResources().getDisplayMetrics().widthPixels / density());
        int userIndentDp = (screenDp > 480) ? 64 : 20;

        LinearLayout outer = new LinearLayout(this);
        outer.setOrientation(LinearLayout.VERTICAL);
        outer.setGravity(Gravity.CENTER_HORIZONTAL);

        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(dp(15), dp(10), dp(15), dp(13));
        card.setBackground(roundRect(
                isUser ? COL_USER_CARD : COL_CARD,
                13,
                isUser ? COL_USER_BORDER : COL_BORDER_SOFT,
                1));

        // Card header: [YOU / DKCHATEBRAS] ... [Copy]
        LinearLayout header = new LinearLayout(this);
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.CENTER_VERTICAL);

        TextView roleTv = new TextView(this);
        roleTv.setText(isUser ? "YOU" : "DKCHATEBRAS");
        roleTv.setTextColor(isUser ? COL_TEXT_SUB : COL_ACCENT);
        roleTv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 10f);
        roleTv.setTypeface(Typeface.SANS_SERIF, Typeface.BOLD);
        roleTv.setLetterSpacing(0.06f);
        header.addView(roleTv, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

        FrameLayout copyBtn = new FrameLayout(this);
        copyBtn.setClickable(true);
        copyBtn.setFocusable(true);
        copyBtn.setContentDescription("Copy message");
        IconView copyIcon = new IconView(this, IconView.Icon.COPY, COL_TEXT_DIM, dp(14));
        copyBtn.addView(copyIcon, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
        copyBtn.setOnClickListener(v -> {
            copyToClipboard(msg.content);
            copyIcon.setIconAndColor(IconView.Icon.CHECK, COL_SUCCESS);
            copyBtn.setBackground(roundRect(COL_CARD_HOVER, 5, null, 0));
            showToast("Copied message to clipboard");
            mainHandler.postDelayed(() -> {
                if (!destroyed) {
                    copyIcon.setIconAndColor(IconView.Icon.COPY, COL_TEXT_DIM);
                    copyBtn.setBackground(null);
                }
            }, 1800);
        });
        header.addView(copyBtn, new LinearLayout.LayoutParams(dp(28), dp(24)));
        card.addView(header, matchWrap());

        // Message body container
        LinearLayout body = new LinearLayout(this);
        body.setTag("msg_body");
        body.setOrientation(LinearLayout.VERTICAL);
        body.setOnHierarchyChangeListener(INHERIT_THEME);
        LinearLayout.LayoutParams bodyLp = matchWrap();
        bodyLp.topMargin = dp(4);
        card.addView(body, bodyLp);

        if (streamingPlaceholder) {
            TextView tv = new TextView(this);
            tv.setTag("stream_text");
            tv.setTextColor(MarkdownRenderer.COL_TEXT_BODY);
            tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f);
            tv.setLineSpacing(dp(3), 1.0f);
            tv.setTextIsSelectable(true);
            tv.setText("");
            body.addView(tv, matchWrap());
        } else {
            final String content = msg.content;
            // Show plain text immediately, replace with native Zig parsed Markdown blocks
            TextView initial = new TextView(this);
            initial.setTextColor(MarkdownRenderer.COL_TEXT_BODY);
            initial.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f);
            initial.setLineSpacing(dp(3), 1.0f);
            initial.setText(content);
            body.addView(initial, matchWrap());

            executor.execute(() -> {
                NativeMarkdown.Doc doc = MarkdownRenderer.parse(content);
                runOnUiThread(() -> {
                    if (destroyed || !body.isAttachedToWindow()) return;
                    MarkdownRenderer.populate(MainActivity.this, body, doc, content);
                });
            });
        }

        LinearLayout.LayoutParams cardLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        if (isUser) cardLp.setMarginStart(dp(userIndentDp));
        outer.addView(card, cardLp);

        LinearLayout.LayoutParams outerLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT);
        outerLp.bottomMargin = dp(12);
        outer.setLayoutParams(outerLp);
        return outer;
    }

    private void refreshHistory() {
        historyList.removeAllViews();
        if (index.isEmpty()) {
            TextView empty = new TextView(this);
            empty.setText("No chats yet");
            empty.setTextColor(COL_TEXT_DIM);
            empty.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
            empty.setPadding(dp(10), dp(12), dp(10), dp(12));
            historyList.addView(empty, matchWrap());
            return;
        }

        for (ConversationMeta meta : index) {
            boolean active = (meta == current);
            LinearLayout row = new LinearLayout(this);
            row.setOrientation(LinearLayout.HORIZONTAL);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(dp(4), dp(6), dp(6), dp(6));
            if (active) row.setBackground(roundRect(COL_ACTIVE_ROW, 8, null, 0));

            // 3dp coral active indicator bar
            View bar = new View(this);
            if (active) bar.setBackground(roundRect(COL_ACCENT, 2, null, 0));
            LinearLayout.LayoutParams barLp = new LinearLayout.LayoutParams(dp(3), dp(30));
            barLp.setMarginEnd(dp(8));
            row.addView(bar, barLp);

            LinearLayout labels = new LinearLayout(this);
            labels.setOrientation(LinearLayout.VERTICAL);
            labels.setClickable(true);
            labels.setFocusable(true);
            labels.setOnClickListener(v -> selectConversation(meta));

            TextView title = new TextView(this);
            title.setText(meta.title);
            title.setTextColor(active ? COL_TEXT : COL_TEXT_SUB);
            title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f);
            title.setTypeface(Typeface.SANS_SERIF, active ? Typeface.BOLD : Typeface.NORMAL);
            title.setSingleLine(true);
            title.setEllipsize(TextUtils.TruncateAt.END);
            labels.addView(title, matchWrap());

            TextView sub = new TextView(this);
            sub.setText(meta.updatedAt > 0 ? timeFmt.format(new Date(meta.updatedAt)) : meta.model);
            sub.setTextColor(COL_TEXT_DIM);
            sub.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f);
            sub.setSingleLine(true);
            labels.addView(sub, matchWrap());

            row.addView(labels, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

            FrameLayout delBtn = iconButton(IconView.Icon.TRASH, COL_TEXT_DIM, 15, 32, "Delete " + meta.title);
            delBtn.setOnClickListener(v -> {
                if (!generating) deleteConversation(meta);
            });
            row.addView(delBtn, new LinearLayout.LayoutParams(dp(32), dp(32)));

            LinearLayout.LayoutParams rowLp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(52));
            rowLp.bottomMargin = dp(2);
            historyList.addView(row, rowLp);
        }
    }

    private void updateHeaderControls() {
        titleView.setText(current != null ? current.title : "DKChatebras");
        modelPillText.setText(MODELS[modelIdx]);
        modelPillText.setTextColor(generating ? COL_TEXT_DIM : COL_TEXT);
        keyStatusDot.setBackground(circle(hasApiKey ? COL_SUCCESS : COL_ACCENT));
        boolean canDel = (current != null && !generating);
        deleteChatIcon.setColor(canDel ? COL_TEXT_SUB : COL_TRASH_DIM);
        deleteChatBtn.setEnabled(canDel);
    }

    private void updateSidebarFooter() {
        footerStatusDot.setBackground(circle(hasApiKey ? COL_SUCCESS : COL_ACCENT));
        footerStatusTitle.setText(hasApiKey ? "Cerebras Ready" : "API Key Needed");
        footerModelLabel.setText(MODELS[modelIdx]);
    }

    private void updateComposerChrome() {
        boolean activeFocus = composerFocused && !generating;
        composerBox.setBackground(roundRect(COL_COMPOSER, 14, activeFocus ? COL_ACCENT : COL_BORDER, 1));
        composer.setHint(generating ? "Streaming response..." : "Message DKChatebras...");
        composer.setEnabled(!generating);

        if (generating) {
            sendBtn.setBackground(roundRect(COL_DANGER, 9, null, 0));
            sendIcon.setIconAndColor(IconView.Icon.STOP, COL_WHITE);
            sendBtn.setContentDescription("Stop generation");
        } else {
            boolean hasText = composer.getText() != null && composer.getText().length() > 0;
            sendBtn.setBackground(roundRect(hasText ? COL_ACCENT : COL_SEND_DISABLED, 9, null, 0));
            sendIcon.setIconAndColor(IconView.Icon.SEND, hasText ? COL_WHITE : COL_TEXT_DIM);
            sendBtn.setContentDescription("Send message");
        }
    }

    private void setGenerating(boolean value) {
        generating = value;
        if (value) lastStreamHapticAt = 0;
        updateComposerChrome();
        updateHeaderControls();
    }

    private void scrollToBottomIfAuto() {
        if (!autoScroll) return;
        messageScroll.post(() -> {
            if (!destroyed && autoScroll) messageScroll.fullScroll(View.FOCUS_DOWN);
        });
    }

    private void copyToClipboard(String text) {
        ClipboardManager cm = (ClipboardManager) getSystemService(Context.CLIPBOARD_SERVICE);
        if (cm != null) {
            cm.setPrimaryClip(ClipData.newPlainText("DKChatebras message", text == null ? "" : text));
        }
    }

    private void showToast(String msg) {
        if (msg == null || msg.isEmpty() || toastPill == null) return;
        mainHandler.removeCallbacks(hideToastRunnable);
        toastPill.setText(msg);
        toastPill.setVisibility(View.VISIBLE);
        mainHandler.postDelayed(hideToastRunnable, 3500);
    }

    private void reportStorageError(Exception error) {
        runOnUiThread(() -> {
            if (!destroyed) showToast("Storage error: " + error.getMessage());
        });
    }

    private void hideKeyboard(View v) {
        InputMethodManager imm = (InputMethodManager) getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm != null && v != null) imm.hideSoftInputFromWindow(v.getWindowToken(), 0);
    }

    private static int findModelIndex(String model) {
        if (model == null) return 0;
        for (int i = 0; i < MODELS.length; i++) {
            if (MODELS[i].equals(model)) return i;
        }
        return 0;
    }

    private static String titleFrom(String text) {
        String oneLine = text.replace('\n', ' ').replace('\r', ' ').trim();
        return oneLine.length() <= 48 ? oneLine : oneLine.substring(0, 48);
    }

    private FrameLayout iconButton(IconView.Icon icon, ColorStateList color, int iconDp, int boxDp, String desc) {
        FrameLayout fl = new FrameLayout(this);
        fl.setClickable(true);
        fl.setFocusable(true);
        fl.setContentDescription(desc);
        IconView iv = new IconView(this, icon, color, dp(iconDp));
        fl.addView(iv, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER));
        return fl;
    }

    private GradientDrawable roundRect(ColorStateList fillColor, int radiusDp, ColorStateList strokeColor, int strokeDp) {
        GradientDrawable d = solid(fillColor);
        d.setCornerRadius(dp(radiusDp));
        if (strokeDp > 0 && strokeColor != null) {
            d.setStroke(Math.max(1, dp(strokeDp)), strokeColor);
        }
        return d;
    }

    private GradientDrawable circle(ColorStateList fillColor) {
        GradientDrawable d = solid(fillColor);
        d.setShape(GradientDrawable.OVAL);
        return d;
    }

    private float density() {
        return getResources().getDisplayMetrics().density;
    }

    private int dp(int v) {
        return Math.round(v * density());
    }

    private static FrameLayout.LayoutParams match() {
        return new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
    }

    private static FrameLayout.LayoutParams matchWrapFrame() {
        return new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
    }

    private static LinearLayout.LayoutParams matchWrap() {
        return new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
    }

    private static LinearLayout.LayoutParams wrap() {
        return new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
    }

    @Override public void onConfigurationChanged(Configuration newConfig) {
        super.onConfigurationChanged(newConfig);
        if ("System".equals(themeChoice)) applyTheme(newConfig);
        if (lastWidthDp == newConfig.screenWidthDp && lastHeightDp == newConfig.screenHeightDp) return;
        lastWidthDp = newConfig.screenWidthDp;
        lastHeightDp = newConfig.screenHeightDp;
        int widthDp = Math.round(getResources().getDisplayMetrics().widthPixels / density());
        boolean narrow = widthDp < COLLAPSE_BREAKPT_DP;
        if (narrow != sidebarCollapsed) {
            sidebarCollapsed = narrow;
            sidebarOpen = !narrow;
            attachSidebarForCurrentMode();
        }
        if (messages != null && messages.isEmpty()) {
            renderMessages();
        }
    }

    private void handleBack() {
        if (keyModalOverlay != null && keyModalOverlay.getVisibility() == View.VISIBLE) {
            closeKeyModal();
        } else if (modelMenuOverlay != null && modelMenuOverlay.getVisibility() == View.VISIBLE) {
            closeModelMenu();
        } else if (sidebarCollapsed && sidebarOpen) {
            setSidebarOpen(false);
        } else {
            finishAfterTransition();
        }
    }

    @SuppressLint("GestureBackNavigation")
    @Override public void onBackPressed() {
        handleBack();
    }

    @Override protected void onDestroy() {
        destroyed = true;
        mainHandler.removeCallbacksAndMessages(null);
        if (generating && current != null && messages != null && !messages.isEmpty()) {
            Message last = messages.get(messages.size() - 1);
            if (last.content.isEmpty()) last.content = "Generation stopped.";
            saveCurrent();
        }
        if (client != null) client.stop();
        executor.shutdown();
        super.onDestroy();
    }

    private static final class MaxWidthLinearLayout extends LinearLayout {
        private final int maxWidthPx;

        MaxWidthLinearLayout(Context ctx, int maxWidthPx) {
            super(ctx);
            this.maxWidthPx = maxWidthPx;
        }

        @Override protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            int w = MeasureSpec.getSize(widthMeasureSpec);
            if (maxWidthPx > 0 && w > maxWidthPx) {
                widthMeasureSpec = MeasureSpec.makeMeasureSpec(maxWidthPx, MeasureSpec.getMode(widthMeasureSpec));
            }
            super.onMeasure(widthMeasureSpec, heightMeasureSpec);
        }
    }
}
