package app.murmur.mobile;

import java.io.IOException;

@FunctionalInterface
interface CancellationCheck {
    void run() throws IOException;
}
