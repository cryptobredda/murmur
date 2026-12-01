package app.murmur.mobile;

import android.app.Instrumentation;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.Intent;
import android.graphics.Point;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import org.junit.After;
import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;
import java.lang.reflect.Field;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.concurrent.atomic.AtomicReference;
import static org.junit.Assert.*;

/** Real service, touch dispatch and WindowManager, without granting accessibility access. */
@RunWith(AndroidJUnit4.class)
public class OverlayDragIntegrationTest {
    private final Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();
    private OverlayTestActivity activity;
    private MurmurAccessibilityService service;
    private WindowManager windows;
    private final ArrayList<View> attached = new ArrayList<>();
    private Point screen;
    private float density;
    private long downTime;

    @Before public void setUp() throws Exception {
        activity = (OverlayTestActivity) instrumentation.startActivitySync(
                new Intent(instrumentation.getTargetContext(), OverlayTestActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        instrumentation.waitForIdleSync();
        onMain(() -> {
            density = activity.getResources().getDisplayMetrics().density;
            windows = activity.getWindowManager();
            screen = new Point(); windows.getDefaultDisplay().getRealSize(screen);
            service = new MurmurAccessibilityService();
            Method attach = ContextWrapper.class.getDeclaredMethod("attachBaseContext", Context.class);
            attach.setAccessible(true); attach.invoke(service, activity);
            // Only the window type/token changes. All production views, handlers, coordinates
            // and WindowManager updates execute unchanged in this test activity's window.
            WindowManager host = (WindowManager) Proxy.newProxyInstance(WindowManager.class.getClassLoader(),
                    new Class<?>[]{WindowManager.class}, (proxy, method, arguments) -> {
                        if ((method.getName().equals("addView") || method.getName().equals("updateViewLayout"))
                                && arguments[1] instanceof WindowManager.LayoutParams) {
                            WindowManager.LayoutParams p = (WindowManager.LayoutParams) arguments[1];
                            p.type = WindowManager.LayoutParams.TYPE_APPLICATION_PANEL;
                            p.token = activity.getWindow().getDecorView().getWindowToken();
                        }
                        try {
                            Object result = method.invoke(windows, arguments);
                            if (method.getName().equals("addView")) attached.add((View) arguments[0]);
                            return result;
                        } catch (InvocationTargetException error) { throw error.getCause(); }
                    });
            set("manager", host);
            set("engine", new BackgroundEngine(service));
            activity.getSharedPreferences("murmur_overlay", Context.MODE_PRIVATE).edit()
                    .remove("paused_until").remove("dock_side").apply();
            set("preferredX", 8f); set("preferredY", screen.y / density / 2);
            invoke("createBubble");
            assertNotNull(get("bubble"));
        });
        instrumentation.waitForIdleSync();
    }

    @After public void tearDown() throws Exception {
        if (activity == null) return;
        onMain(() -> {
            if (service != null) {
                ImageButton mic = (ImageButton) get("mic");
                if (mic != null) mic.setOnTouchListener(null);
                ((android.os.Handler)get("handler")).removeCallbacksAndMessages(null);
            }
            for (View view : attached) if (view.isAttachedToWindow()) windows.removeViewImmediate(view);
            activity.getSharedPreferences("murmur_overlay", Context.MODE_PRIVATE).edit().remove("paused_until").apply();
            activity.finish();
        });
        instrumentation.waitForIdleSync();
    }

    @Test public void repeatedSideChangesDoNotCrashReparentPauseOrClick() throws Exception {
        final int[] clicks = {0};
        onMain(() -> ((View)get("mic")).setOnClickListener(view -> clicks[0]++));
        Object button = get("mic"); Object parent = ((View)button).getParent();
        for (int n = 0; n < 24; n++) {
            dragTo(n % 2 == 0 ? screen.x-dp(32) : dp(32), screen.y/2f);
            onMain(() -> {
                assertSame(button, get("mic")); assertSame(parent, ((View)button).getParent());
                assertFalse((boolean)get("pointerActive")); assertFalse(paused());
                assertNull(get("dropTarget")); assertEquals(0, clicks[0]);
            });
        }
    }

    @Test public void sidewaysReleaseOverPauseCardOnlyRepositions() throws Exception {
        onMain(() -> { set("preferredY", (screen.y-dp(92))/density); invoke("layoutBubble"); });
        instrumentation.waitForIdleSync();
        dragTo(screen.x/2f, screen.y-dp(68));
        onMain(() -> { assertFalse(paused()); assertNotNull(get("bubble")); assertNull(get("dropTarget")); });
    }

    @Test public void deliberateDownwardReleaseInsideVisibleCardPauses() throws Exception {
        dragTo(screen.x/2f, screen.y-dp(70));
        onMain(() -> { assertTrue(paused()); assertNull(get("bubble")); assertNull(get("dropTarget")); });
    }

    @Test public void leavingPauseCardBeforeReleaseDoesNotPause() throws Exception {
        press();
        send(MotionEvent.ACTION_MOVE, screen.x/2f, screen.y-dp(70));
        send(MotionEvent.ACTION_UP, screen.x-dp(32), screen.y/2f);
        onMain(() -> { assertFalse(paused()); assertNotNull(get("bubble")); assertNull(get("dropTarget")); });
    }

    @Test public void canceledDragCannotResumeOrPauseOnTrailingEvents() throws Exception {
        press(); send(MotionEvent.ACTION_MOVE, screen.x/2f, screen.y-dp(70));
        send(MotionEvent.ACTION_CANCEL, screen.x/2f, screen.y-dp(70));
        send(MotionEvent.ACTION_MOVE, screen.x/2f, screen.y-dp(70));
        send(MotionEvent.ACTION_UP, screen.x/2f, screen.y-dp(70));
        onMain(() -> { assertFalse(paused()); assertFalse((boolean)get("pointerActive")); assertNull(get("dropTarget")); });
    }

    @Test public void tapStillClicksOnce() throws Exception {
        final int[] clicks = {0};
        onMain(() -> ((View)get("mic")).setOnClickListener(view -> clicks[0]++));
        float[] point = press(); send(MotionEvent.ACTION_UP, point[0], point[1]);
        onMain(() -> { assertEquals(1, clicks[0]); assertFalse((boolean)get("pointerActive")); });
    }

    @Test public void expandedControlsStayOnScreenDuringBothDragDirections() throws Exception {
        onMain(() -> { set("state", "processing"); ((View)get("cancel")).setVisibility(View.VISIBLE); invoke("layoutBubble"); });
        instrumentation.waitForIdleSync();
        for (int n=0; n<6; n++) {
            press(); send(MotionEvent.ACTION_MOVE, n%2==0 ? screen.x : 0, screen.y/2f);
            onMain(() -> {
                WindowManager.LayoutParams p=(WindowManager.LayoutParams)get("position");
                assertTrue("Left edge clipped",p.x>=dp(8)); assertTrue("Right edge clipped",p.x+p.width<=screen.x-dp(8));
            });
            send(MotionEvent.ACTION_UP, n%2==0 ? screen.x : 0, screen.y/2f);
        }
    }

    private void dragTo(float x,float y) throws Exception { press(); send(MotionEvent.ACTION_MOVE,x,y); send(MotionEvent.ACTION_UP,x,y); }
    private float[] press() throws Exception {
        final float[] point = new float[2];
        onMain(() -> { View mic=(View)get("mic"); int[] p=new int[2]; mic.getLocationOnScreen(p); point[0]=p[0]+mic.getWidth()/2f;point[1]=p[1]+mic.getHeight()/2f; });
        downTime=SystemClock.uptimeMillis(); send(MotionEvent.ACTION_DOWN,point[0],point[1]);return point;
    }
    private void send(int action,float rawX,float rawY) throws Exception {
        onMain(() -> {
            LinearLayout bubble=(LinearLayout)get("bubble"); assertNotNull(bubble);
            int[] p=new int[2];bubble.getLocationOnScreen(p);
            MotionEvent event=MotionEvent.obtain(downTime,SystemClock.uptimeMillis(),action,rawX,rawY,0);
            event.offsetLocation(-p[0],-p[1]);
            try { bubble.dispatchTouchEvent(event); } finally { event.recycle(); }
        });
        instrumentation.waitForIdleSync();
    }
    private boolean paused() { long until=activity.getSharedPreferences("murmur_overlay",Context.MODE_PRIVATE).getLong("paused_until",0);return OverlayPause.active(until,System.currentTimeMillis()); }
    private int dp(int n) { return Math.round(n*density); }
    private Object get(String name) throws Exception { Field f=MurmurAccessibilityService.class.getDeclaredField(name);f.setAccessible(true);return f.get(service); }
    private void set(String name,Object value) throws Exception { Field f=MurmurAccessibilityService.class.getDeclaredField(name);f.setAccessible(true);f.set(service,value); }
    private void invoke(String name) throws Throwable { Method m=MurmurAccessibilityService.class.getDeclaredMethod(name);m.setAccessible(true);try {m.invoke(service);}catch(InvocationTargetException e){throw e.getCause();} }
    private interface Action { void run() throws Throwable; }
    private void onMain(Action action) throws Exception {
        AtomicReference<Throwable> error=new AtomicReference<>();
        instrumentation.runOnMainSync(()->{try{action.run();}catch(Throwable caught){error.set(caught);}});
        if(error.get()!=null)throw new AssertionError("Overlay interaction failed",error.get());
    }
}
