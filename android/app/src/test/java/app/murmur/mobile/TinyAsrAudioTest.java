package app.murmur.mobile;

import java.io.IOException;
import java.util.Arrays;
import org.junit.Test;
import static org.junit.Assert.*;

public class TinyAsrAudioTest {
    @Test public void nativeRateIsUnchanged() throws Exception {
        TinyAsrAudio audio = new TinyAsrAudio(16000);
        float[] input = {.4f, -.2f};
        assertSame(input, audio.convert(input));
        assertEquals(0, audio.finish().length);
    }

    @Test public void chunkBoundariesDoNotChangeOutputOrDropTheEnd() throws Exception {
        for (int rate : new int[]{44100, 48000}) {
            float[] samples = new float[rate + 1];
            for (int i=0; i<samples.length; i++) samples[i] = (float)Math.sin(i * .04);
            TinyAsrAudio whole = new TinyAsrAudio(rate), stream = new TinyAsrAudio(rate);
            float[] expected = whole.convert(samples);
            assertEquals(16000, expected.length);
            int count = 0;
            for (int i=0; i<samples.length; i+=997) {
                float[] frame = stream.convert(Arrays.copyOfRange(samples, i, Math.min(samples.length, i+997)));
                assertArrayEquals(Arrays.copyOfRange(expected, count, count+frame.length), frame, 0);
                count += frame.length;
            }
            assertEquals(expected.length, count);
            assertArrayEquals(new float[]{samples[rate]}, stream.finish(), 1e-6f);
            assertEquals(0, stream.finish().length);
        }
    }

    @Test(expected=IOException.class) public void rejectsInvalidRate() throws Exception {
        new TinyAsrAudio(0);
    }
}
