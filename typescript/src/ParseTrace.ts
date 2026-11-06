// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/** Trace sink contract. Receives one finished line (without newline) per call. */
export interface ParseTrace {
  write(line: string): void;
}

/** Writes trace lines to stdout. */
export class ConsoleTrace implements ParseTrace {
  write(line: string): void {
    process.stdout.write(line + '\n');
  }
}
