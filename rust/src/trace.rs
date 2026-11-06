//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

/// Sink for the debug messages of the engine (C: `Debug` flag + `fprintf`).
pub trait ParseTrace {
    /// Receives one finished line, without the trailing newline.
    fn write(&mut self, line: &str);
}

/// Writes every trace line to stdout.
#[derive(Debug, Default)]
pub struct ConsoleTrace;

impl ParseTrace for ConsoleTrace {
    fn write(&mut self, line: &str) {
        println!("{line}");
    }
}

/// Optional trace sink; messages are only formatted when a sink is present.
pub struct Tracer<'t> {
    sink: Option<&'t mut dyn ParseTrace>,
}

impl<'t> Tracer<'t> {
    pub fn new(sink: Option<&'t mut dyn ParseTrace>) -> Self {
        Self { sink }
    }

    pub fn disabled() -> Self {
        Self { sink: None }
    }

    pub fn enabled(&self) -> bool {
        self.sink.is_some()
    }

    /// Builds and emits a line only when tracing is on.
    #[inline]
    pub fn emit(&mut self, line: impl FnOnce() -> String) {
        if let Some(sink) = self.sink.as_mut() {
            sink.write(&line());
        }
    }
}
