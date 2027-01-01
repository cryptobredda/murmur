package app.murmur.mobile;

import java.io.*;
import java.nio.file.*;
import java.util.zip.GZIPOutputStream;
import org.junit.Test;
import org.junit.Rule;
import org.junit.rules.TemporaryFolder;
import static org.junit.Assert.*;

public class ModelArchiveTest {
    @Rule public TemporaryFolder folder = new TemporaryFolder();

    @Test public void onlyCompleteVerifiedFilesReplaceTheDestination() throws Exception {
        File archive = folder.newFile("model.gz.part"), installed = folder.newFile("model");
        byte[] old = {1}, packed = {2,3,4};
        Files.write(installed.toPath(), old);
        try (OutputStream out = new GZIPOutputStream(new FileOutputStream(archive))) { out.write(packed); }
        String digest = ModelIntegrity.sha256(new ByteArrayInputStream(packed));
        for (int i=0; i<4; i++) {
            final int attempt = i;
            try {
                ModelArchive.unpack(archive, installed, new int[]{2,4,3,3}[i], i==2 ? "wrong" : digest,
                        () -> { if (attempt == 3) throw new IOException("Cancelled"); });
                fail("Unexpected success");
            } catch (IOException expected) {
                assertArrayEquals(old, Files.readAllBytes(installed.toPath()));
                assertTrue(archive.exists());
                assertFalse(new File(folder.getRoot(), "model.unpacking").exists());
            }
        }
        ModelArchive.unpack(archive, installed, packed.length, digest, () -> {});
        assertArrayEquals(packed, Files.readAllBytes(installed.toPath()));
    }
}
