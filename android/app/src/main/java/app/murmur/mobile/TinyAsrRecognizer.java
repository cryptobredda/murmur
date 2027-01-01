package app.murmur.mobile;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Arrays;
import org.json.*;

/** Full-context TinyASR file decoder. Audio can arrive while the journal is still growing. */
final class TinyAsrRecognizer implements AutoCloseable {
    static { System.loadLibrary("murmur_tinyasr"); }
    private long handle;
    private final StringBuilder text = new StringBuilder();
    private final RecognitionOptions options;
    private TinyAsrAudio audio;
    private float[] pending;
    private int buffered;
    private CancellationCheck check;

    TinyAsrRecognizer(File root, int version, RecognitionOptions options) throws IOException {
        this.options = options;
        File vad = ModelFiles.resolve(root, "silero_vad.onnx");
        handle = create(ModelFiles.resolve(root, "en-ru-uk.tzf").getAbsolutePath(), vad.getAbsolutePath(),
                Files.readAllBytes(ModelFiles.resolve(root, "tinylid.bin").toPath()), Files.readAllBytes(vad.toPath()), version);
        if (handle == 0) throw new IOException("Could not load TinyASR.");
    }

    void begin(String language, int rate, CancellationCheck check) throws IOException {
        this.check = check;
        audio = new TinyAsrAudio(rate);
        text.setLength(0);
        buffered = 0;
        pending = null;
        if ("auto".equals(language)) pending = new float[16000 * 10];
        else startDecoder("en-GB".equals(language) ? "en" : language);
    }

    private void startDecoder(String code) throws IOException {
        boolean accurate = "accurate".equals(options.mode);
        byte[] hints = accurate && !options.hints.isEmpty()
                ? (options.hints.replace('/', '\n') + "\0").getBytes(StandardCharsets.UTF_8) : null;
        start(handle, code, accurate ? 4 : 1, hints);
    }

    void accept(float[] samples) throws IOException, JSONException {
        feed(audio.convert(samples));
    }

    private void feed(float[] frame) throws IOException, JSONException {
        if (frame.length == 0) return;
        if (pending != null) {
            int n = Math.min(frame.length, pending.length - buffered);
            System.arraycopy(frame, 0, pending, buffered, n);
            buffered += n;
            if (buffered < pending.length) return;
            resolveLanguage(false);
            if (n == frame.length) return;
            frame = Arrays.copyOfRange(frame, n, frame.length);
            if (pending != null) { feed(frame); return; }
        }
        decode(frame);
    }

    private void resolveLanguage(boolean end) throws IOException, JSONException {
        check.run();
        String language = detect(handle, pending, buffered);
        // Wait for more speech on an uncertain first window, keeping memory bounded.
        if (language.isEmpty() && !end && pending.length < 16000 * 30) {
            pending = Arrays.copyOf(pending, 16000 * 30);
            return;
        }
        startDecoder(language.isEmpty() ? "en" : language);
        for (int at = 0; at < buffered; at += 4096) {
            check.run();
            decode(Arrays.copyOfRange(pending, at, Math.min(buffered, at + 4096)));
        }
        pending = null;
    }

    private void decode(float[] frame) throws IOException, JSONException {
        push(handle, frame);
        byte[] data;
        while ((data = next(handle)) != null) {
            check.run();
            JSONArray words = new JSONArray(new String(data, StandardCharsets.UTF_8));
            for (int i = 0; i < words.length(); i++) {
                JSONObject word = words.getJSONObject(i);
                if (text.length() > 0 && !word.optBoolean("join")) text.append(' ');
                text.append(word.getString("text"));
            }
        }
    }

    String finish() throws IOException, JSONException {
        feed(audio.finish());
        if (pending != null) resolveLanguage(true);
        decode(null);
        return text.toString().trim();
    }

    @Override public void close() {
        if (handle != 0) { destroy(handle); handle = 0; }
        pending = null;
    }

    private static native long create(String model, String vad, byte[] lidBytes, byte[] vadBytes, int version) throws IOException;
    private static native String detect(long handle, float[] audio, int count) throws IOException;
    private static native void start(long handle, String code, int beam, byte[] hints) throws IOException;
    private static native void push(long handle, float[] samples);
    private static native byte[] next(long handle);
    private static native void destroy(long handle);
}
