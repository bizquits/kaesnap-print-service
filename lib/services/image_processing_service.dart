import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import '../core/logger.dart';

class ImageProcessingParams {
  final Uint8List imageBytes;
  final int paperWidth;
  final int brightness;
  final double contrast;
  final int threshold;
  final String dithering;

  const ImageProcessingParams({
    required this.imageBytes,
    this.paperWidth = 384,
    this.brightness = 0,
    this.contrast = 1.0,
    this.threshold = 128,
    this.dithering = 'floyd',
  });
}

class ImageProcessingService {
  /// Download and process image entirely in an isolate
  Future<Uint8List> processFromUrl(String url, ImageProcessingParams params) async {
    final bytes = await _downloadImage(url);
    return processFromBytes(
      ImageProcessingParams(
        imageBytes: bytes,
        paperWidth: params.paperWidth,
        brightness: params.brightness,
        contrast: params.contrast,
        threshold: params.threshold,
        dithering: params.dithering,
      ),
    );
  }

  Future<Uint8List> processFromBytes(ImageProcessingParams params) async {
    // Run in isolate to avoid blocking UI
    return await Isolate.run(() => _processInIsolate(params));
  }

  static Future<Uint8List> _downloadImage(String url) async {
    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw Exception('Failed to download image: ${response.statusCode}');
    }
    return response.bodyBytes;
  }

  /// Full image processing pipeline — runs in isolate
  static Uint8List _processInIsolate(ImageProcessingParams p) {
    // Step 1: Decode
    final decoded = img.decodeImage(p.imageBytes);
    if (decoded == null) throw Exception('Failed to decode image');

    // Step 2: Resize to paper width (maintain aspect ratio)
    final targetH = (decoded.height * p.paperWidth / decoded.width).round();
    var image = img.copyResize(decoded, width: p.paperWidth, height: targetH,
        interpolation: img.Interpolation.linear);

    // Step 3: Convert to grayscale
    image = img.grayscale(image);

    // Step 4 & 5: Brightness + Contrast
    if (p.brightness != 0) {
      image = img.adjustColor(image, brightness: p.brightness / 255.0);
    }
    if (p.contrast != 1.0) {
      // Manual contrast via luminance adjustment
      image = _applyContrast(image, p.contrast);
    }

    // Step 6 & 7: Dithering or Threshold
    final mono = switch (p.dithering) {
      'floyd' => _floydSteinberg(image, p.threshold),
      'atkinson' => _atkinson(image, p.threshold),
      'ordered' => _ordered(image, p.threshold),
      _ => _threshold(image, p.threshold),
    };

    return mono;
  }

  static img.Image _applyContrast(img.Image src, double contrast) {
    final factor = (259.0 * (contrast * 255.0 + 255.0)) /
        (255.0 * (259.0 - contrast * 255.0));
    final out = src.clone();
    for (final pixel in out) {
      final l = pixel.luminanceNormalized;
      final adjusted = (factor * (l - 0.5) + 0.5).clamp(0.0, 1.0);
      final v = (adjusted * 255).round();
      pixel
        ..r = v
        ..g = v
        ..b = v;
    }
    return out;
  }

  static Uint8List _floydSteinberg(img.Image src, int threshold) {
    final w = src.width, h = src.height;
    final gray = List<double>.generate(
        w * h, (i) => src.getPixelIndex(i % w, i ~/ w).toDouble());

    final widthBytes = (w + 7) ~/ 8;
    final result = Uint8List(widthBytes * h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final idx = y * w + x;
        final old = gray[idx];
        final newVal = old < threshold ? 0.0 : 255.0;
        final err = old - newVal;

        if (newVal == 0.0) {
          // Black dot
          result[y * widthBytes + x ~/ 8] |= (0x80 >> (x % 8));
        }

        gray[idx] = newVal;
        if (x + 1 < w) gray[idx + 1] = (gray[idx + 1] + err * 7 / 16).clamp(0, 255);
        if (y + 1 < h) {
          if (x > 0) gray[idx + w - 1] = (gray[idx + w - 1] + err * 3 / 16).clamp(0, 255);
          gray[idx + w] = (gray[idx + w] + err * 5 / 16).clamp(0, 255);
          if (x + 1 < w) gray[idx + w + 1] = (gray[idx + w + 1] + err * 1 / 16).clamp(0, 255);
        }
      }
    }

    return result;
  }

  static Uint8List _atkinson(img.Image src, int threshold) {
    final w = src.width, h = src.height;
    final gray = List<double>.generate(
        w * h, (i) => src.getPixelIndex(i % w, i ~/ w).toDouble());

    final widthBytes = (w + 7) ~/ 8;
    final result = Uint8List(widthBytes * h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final idx = y * w + x;
        final old = gray[idx];
        final newVal = old < threshold ? 0.0 : 255.0;
        final err = (old - newVal) / 8.0;

        if (newVal == 0.0) {
          result[y * widthBytes + x ~/ 8] |= (0x80 >> (x % 8));
        }

        void add(int ox, int oy) {
          final nx = x + ox, ny = y + oy;
          if (nx >= 0 && nx < w && ny >= 0 && ny < h) {
            gray[ny * w + nx] = (gray[ny * w + nx] + err).clamp(0, 255);
          }
        }

        add(1, 0); add(2, 0); add(-1, 1); add(0, 1); add(1, 1); add(0, 2);
      }
    }

    return result;
  }

  static const _bayer = [
    [0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]
  ];

  static Uint8List _ordered(img.Image src, int threshold) {
    final w = src.width, h = src.height;
    final widthBytes = (w + 7) ~/ 8;
    final result = Uint8List(widthBytes * h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final pix = src.getPixel(x, y);
        final gray = (pix.luminanceNormalized * 255).round();
        final bayer = _bayer[y % 4][x % 4] * 16;
        if (gray + bayer < threshold + 128) {
          result[y * widthBytes + x ~/ 8] |= (0x80 >> (x % 8));
        }
      }
    }
    return result;
  }

  static Uint8List _threshold(img.Image src, int threshold) {
    final w = src.width, h = src.height;
    final widthBytes = (w + 7) ~/ 8;
    final result = Uint8List(widthBytes * h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final pix = src.getPixel(x, y);
        final gray = (pix.luminanceNormalized * 255).round();
        if (gray < threshold) {
          result[y * widthBytes + x ~/ 8] |= (0x80 >> (x % 8));
        }
      }
    }
    return result;
  }
}

extension on img.Image {
  int getPixelIndex(int x, int y) {
    final p = getPixel(x, y);
    return (p.luminanceNormalized * 255).round();
  }
}