// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

import (
	"fmt"
	"io"
	"os"
)

// ParseTrace receives debug lines (without trailing newline).
type ParseTrace interface {
	Write(line string)
}

// ConsoleTrace writes trace lines to a writer (stdout by default).
type ConsoleTrace struct {
	Out io.Writer
}

// Write implements ParseTrace.
func (c ConsoleTrace) Write(line string) {
	out := c.Out
	if out == nil {
		out = os.Stdout
	}
	fmt.Fprintln(out, line)
}
