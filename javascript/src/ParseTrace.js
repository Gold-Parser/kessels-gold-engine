// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/** Trace sink contract: any object with write(line). Receives one finished line (no newline). */
export class ParseTrace {
  /** @param {string} line */
  write(line) {
    throw new Error('ParseTrace.write must be implemented');
  }
}

/** Writes trace lines to stdout. */
export class ConsoleTrace extends ParseTrace {
  write(line) {
    process.stdout.write(line + '\n');
  }
}
