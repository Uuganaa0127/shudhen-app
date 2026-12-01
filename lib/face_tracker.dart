// Offline frontal-face cascade from github.com/nenadmarkus/pico (MIT).
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter/painting.dart';

class FaceTracker {
  final ByteData data;
  late final int leaves = 1 << data.getInt32(8, Endian.little);
  late final int trees = data.getInt32(12, Endian.little);
  FaceTracker(this.data);
  static final Future<FaceTracker> model = rootBundle
      .load('assets/face/facefinder')
      .then(FaceTracker.new);

  double _score(Uint8List pixels, int width, int x, int y, int size) {
    double score = 0;
    double threshold = 0;
    var base = 16;
    for (var tree = 0; tree < trees; tree++) {
      var node = 1;
      while (node < leaves) {
        final k = base + (node - 1) * 4;
        final first =
            (((y * 256) + data.getInt8(k) * size) >> 8) * width +
            (((x * 256) + data.getInt8(k + 1) * size) >> 8);
        final second =
            (((y * 256) + data.getInt8(k + 2) * size) >> 8) * width +
            (((x * 256) + data.getInt8(k + 3) * size) >> 8);
        node = node * 2 + (pixels[first] <= pixels[second] ? 1 : 0);
      }
      score += data.getFloat32(base + (node - 1) * 4, Endian.little);
      base += leaves * 8;
      threshold = data.getFloat32(base - 4, Endian.little);
      if (score <= threshold) return 0;
    }
    return score - threshold;
  }

  // Return a face rectangle in normalized preview coordinates, including the
  // letterboxing used by both CameraPreview and the browser video element.
  Rect? locate(Uint8List pixels, int w, int h, Size view, bool mirror) {
    if (view.isEmpty) return null;
    var best = 4.0;
    Rect? face;
    final scale = math.min(view.width / w, view.height / h);
    for (int size = 24; size <= math.min(w, h); size = (size * 1.18).ceil()) {
      final margin = (size + 1) ~/ 2;
      final step = math.max(2, size ~/ 12);
      for (int y = margin; y < h - margin; y += step) {
        for (int x = margin; x < w - margin; x += step) {
          final score = _score(pixels, w, x, y, size);
          if (score <= best) continue;
          best = score;
          final dx = (mirror ? w - x : x) - w / 2;
          face = Rect.fromCenter(
            center: Offset(
              .5 + dx * scale / view.width,
              .5 + (y - h / 2) * scale / view.height,
            ),
            width: size * scale / view.width,
            height: size * scale / view.height,
          );
        }
      }
    }
    return face;
  }
}
