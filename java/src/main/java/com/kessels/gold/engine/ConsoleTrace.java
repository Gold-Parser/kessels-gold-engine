// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Writes trace lines to standard output, each terminated by "\n". */
public final class ConsoleTrace implements ParseTrace {
    @Override
    public void write(String line) {
        System.out.print(line + "\n");
    }
}
