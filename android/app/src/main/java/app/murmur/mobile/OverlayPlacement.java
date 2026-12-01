package app.murmur.mobile;

/** The preferred coordinates remain unchanged when the keyboard or viewport changes. */
final class OverlayPlacement {
    static int clamp(int preferred, int extent, int size, int margin) {
        return Math.max(margin, Math.min(preferred, Math.max(margin, extent - size - margin)));
    }
    static int restore(float preferredDp, float density, int extent, int size, int margin) {
        return clamp(Math.round(preferredDp * density), extent, size, margin);
    }
    static int side(int anchor, int extent, int size) { return anchor + size / 2 < extent / 2 ? -1 : 1; }
    static int restoreDocked(float preferredDp, float density, int extent, int size, int margin, int side) {
        if (side == -1) return margin;
        if (side == 1) return Math.max(margin, extent - size - margin);
        return restore(preferredDp, density, extent, size, margin);
    }
    static int clampExpanded(int preferred, int extent, int size, int extra, boolean expandsLeft, int margin) {
        int minimum = margin + (expandsLeft ? extra : 0);
        int maximum = Math.max(minimum, extent - size - margin - (expandsLeft ? 0 : extra));
        return Math.max(minimum, Math.min(preferred, maximum));
    }
}
