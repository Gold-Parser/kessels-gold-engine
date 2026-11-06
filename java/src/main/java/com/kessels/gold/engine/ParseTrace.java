// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Sink for the engine's debug messages; one finished line (no newline) per call. */
@FunctionalInterface
public interface ParseTrace {
    void write(String line);
}
