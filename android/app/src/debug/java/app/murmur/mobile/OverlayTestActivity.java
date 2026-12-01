package app.murmur.mobile;

import android.app.Activity;
import android.os.Bundle;
import android.widget.FrameLayout;

/** An empty window for instrumented overlay tests; excluded from release builds. */
public final class OverlayTestActivity extends Activity {
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        setContentView(new FrameLayout(this));
    }
}
