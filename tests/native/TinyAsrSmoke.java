package app.murmur.mobile;

import java.io.*;
import java.nio.file.*;
import java.util.*;
import org.json.*;

/** Host test of the app's verified pack extraction, Java decoder and JNI with real weights. */
public final class TinyAsrSmoke {
    public static void main(String[] args) throws Exception {
        // native-models.json, gzip directory, temporary model directory, PCM16LE, rate, language, mode, expected phrases...
        JSONObject spec = new JSONObject(Files.readString(Path.of(args[0]))).getJSONObject("tinyasr");
        File root = new File(args[2]);
        JSONArray files = spec.getJSONArray("files");
        for (int i = 0; i < files.length(); i++) {
            JSONObject item = files.getJSONObject(i);
            String name = item.getString("name");
            File file = ModelFiles.resolve(new File(args[1]), name);
            try (InputStream in = new FileInputStream(file)) {
                if (file.length() != item.getLong("size") || !ModelIntegrity.sha256(in).equals(item.getString("checksum")))
                    throw new IOException("Bad archive: " + name);
            }
            ModelArchive.unpack(file, ModelFiles.resolve(root, name.substring(0, name.length()-3)),
                    item.getLong("unpacked_size"), item.getString("unpacked_checksum"), () -> {});
        }
        int rate = Integer.parseInt(args[4]);
        RecognitionOptions opts = new RecognitionOptions(args[6], List.of("Leicester", "Мурмур"));
        try (TinyAsrRecognizer asr = new TinyAsrRecognizer(root, spec.getInt("version"), opts);
             InputStream audio = new FileInputStream(args[3])) {
            asr.begin(args[5], rate, () -> {});
            byte[] data = new byte[8192];
            int n;
            while ((n = audio.readNBytes(data, 0, data.length)) != 0) {
                float[] frame = new float[n / 2];
                for (int i=0; i<frame.length; i++)
                    frame[i] = (short)((data[2*i]&255) | (data[2*i+1]<<8)) / 32768f;
                asr.accept(frame);
            }
            String text = asr.finish();
            System.out.println(args[4] + " Hz " + args[5] + " " + args[6] + ": " + text);
            if (text.isBlank()) throw new AssertionError("Empty result.");
            for (int i=7; i<args.length; i++)
                if (!text.toLowerCase(Locale.ROOT).contains(args[i].toLowerCase(Locale.ROOT)))
                    throw new AssertionError("Missing " + args[i]);
        }
    }
}
