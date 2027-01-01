package app.murmur.mobile;

import java.io.IOException;

/** Continuous mono conversion for the two hardware fallback rates used by RecordingService. */
final class TinyAsrAudio {
    private static final int OUTPUT = 16000;
    private final int rate;
    private int filled;
    private double sum;

    TinyAsrAudio(int rate) throws IOException {
        if (rate != OUTPUT && rate != 44100 && rate != 48000)
            throw new IOException("Unsupported TinyASR recording rate.");
        this.rate = rate;
    }

    float[] convert(float[] input) {
        if (rate == OUTPUT) return input;
        // Average each output interval, sharing fractional input samples across
        // the boundary. Integer phase keeps long 44.1 kHz recordings in sync.
        float[] result = new float[(filled + input.length * OUTPUT) / rate];
        int count = 0;
        for (float sample : input) {
            int take = Math.min(OUTPUT, rate - filled);
            sum += sample * take;
            filled += take;
            if (filled == rate) {
                result[count++] = (float)(sum / rate);
                filled = OUTPUT - take;
                sum = sample * filled;
            }
        }
        return result;
    }

    float[] finish() {
        if (filled == 0) return new float[0];
        float last = (float)(sum / filled);
        sum = 0;
        filled = 0;
        return new float[]{last};
    }
}
