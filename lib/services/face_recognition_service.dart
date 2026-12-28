import 'dart:io';
import 'dart:math' as math;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/user_account.dart';

class FaceMatchResult {
  final UserAccount? matchedUser;
  final double bestSimilarity;
  final double secondBestSimilarity;
  final bool isAmbiguous;

  const FaceMatchResult({
    required this.matchedUser,
    required this.bestSimilarity,
    required this.secondBestSimilarity,
    this.isAmbiguous = false,
  });

  bool get isMatched => matchedUser != null;
}

class FaceRecognitionService {
  FaceRecognitionService._();
  static final FaceRecognitionService instance = FaceRecognitionService._();

  static const int inputSize = 112;
  static const int embeddingSize = 192;
  static const double defaultThreshold = 0.68;
  static const double defaultMinMargin = 0.05;

  Interpreter? _interpreter;

  Future<void> _ensureModelLoaded() async {
    if (_interpreter != null) return;
    _interpreter =
        await Interpreter.fromAsset('assets/models/mobilefacenet.tflite');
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

    final cropped =
        img.copyCrop(oriented, x: left, y: top, width: cropW, height: cropH);
    final resized =
        img.copyResize(cropped, width: inputSize, height: inputSize);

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

  /// Đối chiếu khuôn mặt 1:N với toàn bộ danh sách nhân viên đã đăng ký trong CSDL.
  FaceMatchResult findBestMatch(
    List<double> probe,
    List<UserAccount> candidates, {
    double threshold = defaultThreshold,
    double minMargin = defaultMinMargin,
  }) {
    if (probe.length != embeddingSize) {
      return const FaceMatchResult(
        matchedUser: null,
        bestSimilarity: 0.0,
        secondBestSimilarity: 0.0,
      );
    }

    UserAccount? bestUser;
    double bestScore = -1.0;
    double secondBestScore = -1.0;

    for (final user in candidates) {
      if (user.isDeleted || user.isLocked || user.faceEmbeddings.isEmpty) {
        continue;
      }

      double userBest = -1.0;
      for (final template in user.faceEmbeddings) {
        if (template.length != embeddingSize) continue;
        final score = cosineSimilarity(probe, template);
        if (score > userBest) {
          userBest = score;
        }
      }

      if (userBest > bestScore) {
        secondBestScore = bestScore;
        bestScore = userBest;
        bestUser = user;
      } else if (userBest > secondBestScore) {
        secondBestScore = userBest;
      }
    }

    final normalizedBest = bestScore < 0 ? 0.0 : bestScore;
    final normalizedSecond = secondBestScore < 0 ? 0.0 : secondBestScore;

    if (bestUser == null || normalizedBest < threshold) {
      return FaceMatchResult(
        matchedUser: null,
        bestSimilarity: normalizedBest,
        secondBestSimilarity: normalizedSecond,
      );
    }

    // Nếu có >= 2 nhân viên và độ chênh giữa người cao nhất với người thứ 2 quá sát -> tránh nhận nhầm
    if (secondBestScore > 0 && (normalizedBest - normalizedSecond) < minMargin) {
      return FaceMatchResult(
        matchedUser: null,
        bestSimilarity: normalizedBest,
        secondBestSimilarity: normalizedSecond,
        isAmbiguous: true,
      );
    }

    return FaceMatchResult(
      matchedUser: bestUser,
      bestSimilarity: normalizedBest,
      secondBestSimilarity: normalizedSecond,
    );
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
