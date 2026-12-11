/// Wraps a technical string (a percentage, a size, a speed, an ETA, a
/// resolution) in a Unicode left-to-right isolate (U+2066 ... U+2069).
///
/// In a right-to-left paragraph the bidi algorithm treats the separators
/// between numbers as right-to-left, so `48% • 2.3 MB/s • 13s left` comes out
/// with its segments reversed. An isolate pins the order of the technical run
/// while any Arabic inside it still shapes right to left.
String isolateLtr(String value) => '\u2066$value\u2069';
