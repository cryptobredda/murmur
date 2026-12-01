package app.murmur.mobile;

/** Persisted temporary hiding survives service restarts without disabling accessibility. */
final class OverlayPause {
    static final long TEN_MINUTES=600_000L;
    static final int TARGET_WIDTH_DP=112, TARGET_HEIGHT_DP=76, TARGET_BOTTOM_DP=32;
    static boolean active(long until,long now){return until>now&&until-now<=TEN_MINUTES;}
    static float opacity(double value){return Double.isFinite(value)?(float)Math.max(.2,Math.min(1,value)):1;}
    static boolean downward(float dx,float dy,float density){return dy>=24*density&&dy>Math.abs(dx);}
    static int targetLeft(int width,float density){return (width-Math.round(TARGET_WIDTH_DP*density))/2;}
    static int targetTop(int height,float density){return height-Math.round((TARGET_HEIGHT_DP+TARGET_BOTTOM_DP)*density);}
    static boolean inTarget(float x,float y,int width,int height,float density){
        int left=targetLeft(width,density),top=targetTop(height,density);
        return x>=left&&x<left+Math.round(TARGET_WIDTH_DP*density)&&y>=top&&y<top+Math.round(TARGET_HEIGHT_DP*density);
    }
}
