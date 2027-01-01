package app.murmur.mobile;

import java.io.*;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.util.zip.GZIPInputStream;

/** One pinned gzip member per file. Never use paths or size hints from the archive. */
final class ModelArchive {

    static void unpack(File archive, File destination, long size, String checksum, CancellationCheck check) throws IOException {
        File temp = ModelFiles.resolve(destination.getParentFile(), destination.getName() + ".unpacking");
        try {
            long remaining = size;
            try (InputStream input = new GZIPInputStream(new FileInputStream(archive), 65536);
                 FileOutputStream out = new FileOutputStream(temp)) {
                byte[] buffer = new byte[65536];
                int n;
                while ((n = input.read(buffer)) != -1) {
                    check.run();
                    if (n > remaining) throw new IOException("Unexpected unpacked model size.");
                    out.write(buffer, 0, n);
                    remaining -= n;
                }
                if (remaining != 0) throw new IOException("Incomplete model archive.");
                out.getFD().sync();
            }
            try (InputStream input = new FileInputStream(temp)) {
                if (!ModelIntegrity.sha256(input).equals(checksum))
                    throw new IOException("The unpacked model failed verification.");
            }
            check.run();
            Files.move(temp.toPath(), destination.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
        } finally {
            Files.deleteIfExists(temp.toPath());
        }
    }
}
