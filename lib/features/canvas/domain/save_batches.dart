import 'dart:convert';

import 'stroke.dart';

/// Most strokes per `save_strokes` call (the server refuses more).
const int kMaxStrokesPerSave = 300;

/// Most bytes of compact JSON per `save_strokes` call. The server allows
/// 1 MiB measured on its own, slightly longer, text form; half of that
/// leaves plenty of room.
const int kMaxSaveBytes = 512 * 1024;

/// Splits [strokes] into consecutive batches of at most [maxStrokes]
/// strokes and [maxBytes] bytes of JSON (the array brackets and commas
/// included), keeping their order. A single stroke larger than [maxBytes]
/// gets a batch of its own (cannot happen with valid strokes, which stay
/// far below the limit).
List<List<Stroke>> buildSaveBatches(
  List<Stroke> strokes, {
  int maxStrokes = kMaxStrokesPerSave,
  int maxBytes = kMaxSaveBytes,
}) {
  final batches = <List<Stroke>>[];
  var current = <Stroke>[];
  // "[" and "]".
  var bytes = 2;
  for (final stroke in strokes) {
    final size = utf8.encode(jsonEncode(stroke.toJson())).length;
    // A comma before every stroke but the first.
    final added = current.isEmpty ? size : size + 1;
    if (current.isNotEmpty &&
        (current.length >= maxStrokes || bytes + added > maxBytes)) {
      batches.add(current);
      current = <Stroke>[];
      bytes = 2;
    }
    bytes += current.isEmpty ? size : size + 1;
    current.add(stroke);
  }
  if (current.isNotEmpty) batches.add(current);
  return batches;
}
