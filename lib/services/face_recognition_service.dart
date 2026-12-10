import 'dart:io';
import 'dart:math' as math;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class FaceRecognitionService {
  FaceRecognitionService._();
  static final FaceRecognitionService instance = FaceRecognitionService._();

  static const int inputSize = 112;
  static const int embeddingSize = 192;
  static const double defaultThreshold = 0.72;

  Interpreter? _interpreter;

  Future<void> _ensureModelLoaded() async {
    if (_interpreter != null) return;
    _interpreter = await Interpreter.fromAsset('assets/models/mobilefacenet.tflite');
  }

  /// Trích xuất vector 192 chiều từ ảnh và bounding box khuôn mặt bằng MobileFaceNet TFLite.
  Future<List<double>> extractEmbedding(File imageFile, Face face) async {
    await _ensureModelLoaded();

    final bytes = await imageFile.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw Exception('Không thể đọc dữ liệu ảnh.');
    }
    final oriented = img.bakeOrientation(decoded);

    final rect = face.boundingBox;
    final padX = (rect.width * 0.12).round();
    final padY = (rect.height * 0.12).round();
    final left = math.max(0, rect.left.round() - padX);
    final top = math.max(0, rect.top.round() - padY);
    final right = math.min(oriented.width, rect.right.round() + padX);
    final bottom = math.min(oriented.height, rect.bottom.round() + padY);
    final cropW = math.max(1, right - left);
    final cropH = math.max(1, bottom - top);

    final cropped = img.copyCrop(oriented, x: left, y: top, width: cropW, height: cropH);
    final resized = img.copyResize(cropped, width: inputSize, height: inputSize);

    final input = List.generate(
      1,
      (_) => List.generate(
        inputSize,
        (y) => List.generate(inputSize, (x) {
          final pixel = resized.getPixel(x, y);
          return [
            (pixel.r - 127.5) / 127.5,
            (pixel.g - 127.5) / 127.5,
            (pixel.b - 127.5) / 127.5,
          ];
        }),
      ),
    );

    final output = List.generate(1, (_) => List.filled(embeddingSize, 0.0));
    _interpreter!.run(input, output);

    return _l2Normalize(output[0]);
  }

  /// Tính độ tương đồng Cosine giữa 2 vector embedding (trong khoảng [-1, 1]).
  double cosineSimilarity(List<double> a, List<double> b) {
    if (a.length != embeddingSize || b.length != embeddingSize) {
      return 0.0;
    }
    double dot = 0.0;
    double normA = 0.0;
    double normB = 0.0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    if (normA == 0.0 || normB == 0.0) return 0.0;
    return dot / (math.sqrt(normA) * math.sqrt(normB));
  }

  bool isSamePerson(
    List<double>? saved,
    List<double>? current, {
    double threshold = defaultThreshold,
  }) {
    if (saved == null || current == null) return false;
    if (saved.length != embeddingSize || current.length != embeddingSize) {
      return false;
    }
    return cosineSimilarity(saved, current) >= threshold;
  }

  List<double> _l2Normalize(List<double> vector) {
    double sumSq = 0.0;
    for (final v in vector) {
      sumSq += v * v;
    }
    final norm = math.sqrt(sumSq);
    if (norm == 0.0) return vector;
    return vector.map((v) => v / norm).toList(growable: false);
  }
}
