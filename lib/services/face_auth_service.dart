import 'dart:io';

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'face_recognition_service.dart';

class FaceAuthEvaluation {
  final bool matched;
  final double confidenceScore;
  final List<double>? embedding;
  final String? failureReason;

  const FaceAuthEvaluation({
    required this.matched,
    required this.confidenceScore,
    this.embedding,
    this.failureReason,
  });
}

/// Facade chuẩn hóa cho Tầng 2 (Nhánh 1: Xác thực khuôn mặt AI bằng ML Kit + MobileFaceNet).
class FaceAuthService {
  FaceAuthService._();
  static final FaceAuthService instance = FaceAuthService._();

  Future<FaceAuthEvaluation> verifyFaceFile({
    required File imageFile,
    required Face face,
    required List<double>? expectedEmbedding,
    double threshold = FaceRecognitionService.defaultThreshold,
  }) async {
    final embedding = await FaceRecognitionService.instance.extractEmbedding(
      imageFile,
      face,
    );

    if (expectedEmbedding == null ||
        expectedEmbedding.length != FaceRecognitionService.embeddingSize) {
      return FaceAuthEvaluation(
        matched: false,
        confidenceScore: 0.0,
        embedding: embedding,
        failureReason:
            'Hồ sơ chưa có dữ liệu vector khuôn mặt hợp lệ. Hệ thống khuyến nghị chuyển sang mã PIN 4 số.',
      );
    }

    final similarity = FaceRecognitionService.instance.cosineSimilarity(
      expectedEmbedding,
      embedding,
    );
    final normalizedScore = similarity.clamp(0.0, 1.0);
    final matched = similarity >= threshold;

    return FaceAuthEvaluation(
      matched: matched,
      confidenceScore: normalizedScore,
      embedding: embedding,
      failureReason: matched
          ? null
          : 'Khuôn mặt không khớp (độ tương đồng ${(normalizedScore * 100).toStringAsFixed(1)}% < yêu cầu ${(threshold * 100).toStringAsFixed(0)}%).',
    );
  }
}
