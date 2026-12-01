package app.murmur.mobile;
import org.junit.Test;
import static org.junit.Assert.*;
public class OverlayBehaviorTest {
    @Test public void aDraggedButtonNeverTriggersDictation() {
        OverlayTouch touch = new OverlayTouch(8);
        touch.down(100, 100); assertTrue(touch.move(130, 140));
        assertFalse(touch.tap(130, 140));
        touch.down(100,100); assertTrue(touch.tap(102,102));
        touch.down(100,100);touch.cancel();assertFalse(touch.tap(100,100));
    }
    @Test public void returningToOriginalScreenRestoresPreferredPosition() {
        assertEquals(260,OverlayPlacement.restore(260,1,390,52,8));
        assertEquals(160,OverlayPlacement.restore(260,1,220,52,8));
        assertEquals(260,OverlayPlacement.restore(260,1,390,52,8));
        assertEquals(520,OverlayPlacement.restore(260,2,780,104,16));
    }
    @Test public void temporaryPauseExpiresAndDropTargetIsOnlyAtBottomCentre() {
        long now=1000000,until=now+OverlayPause.TEN_MINUTES;
        assertTrue(OverlayPause.active(until,now));assertTrue(OverlayPause.active(until,until-1));assertFalse(OverlayPause.active(until,until));
        assertFalse(OverlayPause.active(until,now-1000));
        assertTrue(OverlayPause.inTarget(195,790,390,844,1));assertFalse(OverlayPause.inTarget(350,790,390,844,1));assertFalse(OverlayPause.inTarget(195,400,390,844,1));
        assertTrue(OverlayPause.inTarget(585,2370,1170,2532,3));
        assertEquals(.2f,OverlayPause.opacity(-1),.001);assertEquals(1f,OverlayPause.opacity(2),.001);assertEquals(1f,OverlayPause.opacity(Double.NaN),.001);
    }
    @Test public void cancellationIsTerminalUntilANewPointerDown() {
        OverlayTouch touch=new OverlayTouch(8);
        assertFalse(touch.move(200,200));assertFalse(touch.tap(200,200));
        touch.down(10,10);assertTrue(touch.move(200,200));touch.cancel();
        assertFalse(touch.active());assertFalse(touch.dragged());
        assertFalse(touch.move(250,400));assertFalse(touch.tap(10,10));
        touch.down(50,50);assertTrue(touch.active());assertTrue(touch.tap(50,50));
    }
    @Test public void aDragReturningToItsStartingPointCannotBecomeATap() {
        OverlayTouch touch=new OverlayTouch(8);touch.down(100,100);
        assertTrue(touch.move(300,100));assertTrue(touch.move(100,100));assertFalse(touch.tap(100,100));
    }
    @Test public void pauseRequiresDownwardIntentAndTheVisibleCardBounds() {
        assertFalse(OverlayPause.downward(250,0,1));assertFalse(OverlayPause.downward(250,30,1));
        assertFalse(OverlayPause.downward(0,-300,1));assertFalse(OverlayPause.downward(0,23,1));
        assertTrue(OverlayPause.downward(20,100,1));assertTrue(OverlayPause.downward(-20,100,1));
        assertFalse(OverlayPause.inTarget(195,720,390,844,1)); // formerly invisible hit area above the card
        assertFalse(OverlayPause.inTarget(125,790,390,844,1)); // formerly invisible hit area beside it
        assertFalse(OverlayPause.inTarget(195,825,390,844,1)); // formerly invisible hit area below it
        assertTrue(OverlayPause.inTarget(195,750,390,844,1));
        assertTrue(OverlayPause.inTarget(585,2250,1170,2532,3));
        assertFalse(OverlayPause.downward(0,50,3));assertTrue(OverlayPause.downward(0,80,3));
    }
    @Test public void aDockedPositionTracksScreenWidthAndDensityChanges() {
        assertEquals(-1,OverlayPlacement.side(10,390,48));assertEquals(1,OverlayPlacement.side(320,390,48));
        assertEquals(334,OverlayPlacement.restoreDocked(180,1,390,48,8,1));
        assertEquals(788,OverlayPlacement.restoreDocked(180,1,844,48,8,1));
        assertEquals(668,OverlayPlacement.restoreDocked(180,2,780,96,16,1));
        assertEquals(8,OverlayPlacement.restoreDocked(180,1,390,48,8,-1));
        assertEquals(180,OverlayPlacement.restoreDocked(180,1,390,48,8,0));
    }
    @Test public void expandedControlsRemainInsideBothEdgesWhileDragging() {
        assertEquals(48,OverlayPlacement.clampExpanded(-100,390,48,40,true,8));
        assertEquals(334,OverlayPlacement.clampExpanded(500,390,48,40,true,8));
        assertEquals(8,OverlayPlacement.clampExpanded(-100,390,48,40,false,8));
        assertEquals(294,OverlayPlacement.clampExpanded(500,390,48,40,false,8));
    }
}
