package ai.cerebras.dkchatebras;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;

final class NativeMarkdown {
    static final int SPAN_H1           = 1 << 0;
    static final int SPAN_H2           = 1 << 1;
    static final int SPAN_H3           = 1 << 2;
    static final int SPAN_H4           = 1 << 3;
    static final int SPAN_H5           = 1 << 4;
    static final int SPAN_H6           = 1 << 5;
    static final int SPAN_STRONG       = 1 << 6;
    static final int SPAN_EMPHASIS     = 1 << 7;
    static final int SPAN_STRIKE       = 1 << 8;
    static final int SPAN_CODE         = 1 << 9;
    static final int SPAN_CODE_BLOCK   = 1 << 10;
    static final int SPAN_QUOTE        = 1 << 11;
    static final int SPAN_LIST         = 1 << 12;
    static final int SPAN_LINK         = 1 << 13;
    static final int SPAN_HR           = 1 << 14;
    static final int SPAN_TABLE        = 1 << 15;
    static final int SPAN_TABLE_HEADER = 1 << 16;

    static final int BLK_PARAGRAPH = 0;
    static final int BLK_HEADING   = 1;
    static final int BLK_CODE      = 2;
    static final int BLK_QUOTE     = 3;
    static final int BLK_LIST      = 4;
    static final int BLK_HR        = 5;
    static final int BLK_TABLE     = 6;
    static final int BLK_EMPTY     = 7;

    private static final boolean LOADED;

    static {
        boolean ok = false;
        try {
            System.loadLibrary("dkmd");
            ok = true;
        } catch (Throwable ignored) {
            ok = false;
        }
        LOADED = ok;
    }

    private NativeMarkdown() {}

    static boolean isAvailable() {
        return LOADED;
    }

    private static native byte[] parse(byte[] utf8);
    private static native byte[] filterStream(byte[] utf8);

    static String filterStreamText(String chunk) {
        if (chunk == null || chunk.isEmpty()) return "";
        if (LOADED) {
            byte[] out = filterStream(chunk.getBytes(StandardCharsets.UTF_8));
            if (out != null) return new String(out, StandardCharsets.UTF_8);
        }
        StringBuilder sb = new StringBuilder(chunk.length());
        for (int i = 0; i < chunk.length(); i++) {
            char c = chunk.charAt(i);
            if (c == '\uFE0F' || c == '\uFE0E' || c == '\u200D' || c == '\u200B' || c == '\u200C') continue;
            if (c == '\u20E3') { sb.append('.'); continue; }
            sb.append(c);
        }
        return sb.toString();
    }

    static Doc parseDoc(String markdown) {
        if (!LOADED || markdown == null) return null;
        byte[] wire = parse(markdown.getBytes(StandardCharsets.UTF_8));
        if (wire == null || wire.length < 20) return null;
        return decodeWire(wire);
    }

    static Doc decodeWire(byte[] wire) {
        ByteBuffer buf = ByteBuffer.wrap(wire).order(ByteOrder.LITTLE_ENDIAN);
        int textLen = buf.getInt();
        int urlsLen = buf.getInt();
        int spanCount = buf.getInt();
        int blockCount = buf.getInt();
        int cellCount = buf.getInt();

        if (textLen < 0 || urlsLen < 0 || spanCount < 0 || blockCount < 0 || cellCount < 0) return null;
        long expected = 20L + textLen + urlsLen + spanCount * 20L + blockCount * 32L + cellCount * 8L;
        if (expected != wire.length) return null;

        String text = textLen == 0 ? "" : new String(wire, 20, textLen, StandardCharsets.UTF_8);
        byte[] urls = new byte[urlsLen];
        if (urlsLen > 0) System.arraycopy(wire, 20 + textLen, urls, 0, urlsLen);

        buf.position(20 + textLen + urlsLen);

        int[] spanStart = new int[spanCount];
        int[] spanEnd = new int[spanCount];
        int[] spanFlags = new int[spanCount];
        int[] spanUrlOff = new int[spanCount];
        int[] spanUrlLen = new int[spanCount];
        for (int i = 0; i < spanCount; i++) {
            spanStart[i] = buf.getInt();
            spanEnd[i] = buf.getInt();
            spanFlags[i] = buf.getInt();
            spanUrlOff[i] = buf.getInt();
            spanUrlLen[i] = buf.getInt();
        }

        int[] blkKind = new int[blockCount];
        int[] blkStart = new int[blockCount];
        int[] blkEnd = new int[blockCount];
        int[] blkLevel = new int[blockCount];
        int[] blkLangOff = new int[blockCount];
        int[] blkLangLen = new int[blockCount];
        int[] blkCellStart = new int[blockCount];
        int[] blkRows = new int[blockCount];
        int[] blkCols = new int[blockCount];
        for (int i = 0; i < blockCount; i++) {
            blkKind[i] = buf.getInt();
            blkStart[i] = buf.getInt();
            blkEnd[i] = buf.getInt();
            blkLevel[i] = buf.getInt();
            blkLangOff[i] = buf.getInt();
            blkLangLen[i] = buf.getInt();
            blkCellStart[i] = buf.getInt();
            int rc = buf.getInt();
            blkRows[i] = rc & 0xFFFF;
            blkCols[i] = (rc >>> 16) & 0xFFFF;
        }

        int[] cellStart = new int[cellCount];
        int[] cellEnd = new int[cellCount];
        for (int i = 0; i < cellCount; i++) {
            cellStart[i] = buf.getInt();
            cellEnd[i] = buf.getInt();
        }

        return new Doc(
                text, urls,
                spanCount, spanStart, spanEnd, spanFlags, spanUrlOff, spanUrlLen,
                blockCount, blkKind, blkStart, blkEnd, blkLevel, blkLangOff, blkLangLen, blkCellStart, blkRows, blkCols,
                cellCount, cellStart, cellEnd
        );
    }

    static final class Doc {
        final String text;
        final byte[] urls;
        final int spanCount;
        final int[] spanStart;
        final int[] spanEnd;
        final int[] spanFlags;
        final int[] spanUrlOff;
        final int[] spanUrlLen;
        final int blockCount;
        final int[] blkKind;
        final int[] blkStart;
        final int[] blkEnd;
        final int[] blkLevel;
        final int[] blkLangOff;
        final int[] blkLangLen;
        final int[] blkCellStart;
        final int[] blkRows;
        final int[] blkCols;
        final int cellCount;
        final int[] cellStart;
        final int[] cellEnd;

        Doc(
                String text, byte[] urls,
                int spanCount, int[] spanStart, int[] spanEnd, int[] spanFlags, int[] spanUrlOff, int[] spanUrlLen,
                int blockCount, int[] blkKind, int[] blkStart, int[] blkEnd, int[] blkLevel,
                int[] blkLangOff, int[] blkLangLen, int[] blkCellStart, int[] blkRows, int[] blkCols,
                int cellCount, int[] cellStart, int[] cellEnd
        ) {
            this.text = text;
            this.urls = urls;
            this.spanCount = spanCount;
            this.spanStart = spanStart;
            this.spanEnd = spanEnd;
            this.spanFlags = spanFlags;
            this.spanUrlOff = spanUrlOff;
            this.spanUrlLen = spanUrlLen;
            this.blockCount = blockCount;
            this.blkKind = blkKind;
            this.blkStart = blkStart;
            this.blkEnd = blkEnd;
            this.blkLevel = blkLevel;
            this.blkLangOff = blkLangOff;
            this.blkLangLen = blkLangLen;
            this.blkCellStart = blkCellStart;
            this.blkRows = blkRows;
            this.blkCols = blkCols;
            this.cellCount = cellCount;
            this.cellStart = cellStart;
            this.cellEnd = cellEnd;
        }

        String poolString(int off, int len) {
            if (len <= 0 || off < 0 || off + len > urls.length) return "";
            return new String(urls, off, len, StandardCharsets.UTF_8);
        }
    }
}
