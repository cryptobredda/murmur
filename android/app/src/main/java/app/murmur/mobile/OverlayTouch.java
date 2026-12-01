package app.murmur.mobile;

/** Consumes the full pointer stream; a drag can never become a tap or long press. */
final class OverlayTouch {
    private final int slop;
    private float downX, downY;
    private boolean dragging, active;
    OverlayTouch(int slop) { this.slop = slop; }
    void down(float x, float y) { downX = x; downY = y; dragging = false; active = true; }
    boolean move(float x, float y) {
        if (!active) return false;
        float dx = x - downX, dy = y - downY;
        if (dx * dx + dy * dy > slop * slop) dragging = true;
        return dragging;
    }
    boolean tap(float x, float y) { move(x, y); return active && !dragging; }
    void cancel() { active = false; dragging = false; }
    boolean active() { return active; }
    float dx(float x) { return x - downX; }
    float dy(float y) { return y - downY; }
    boolean dragged() { return active && dragging; }
}
