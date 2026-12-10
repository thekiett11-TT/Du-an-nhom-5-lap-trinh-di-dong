import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class MlKitHelper {
  static InputImage? inputImageFromCameraImage({
    required CameraImage image,
    required CameraDescription camera,
  }) {
    final sensorOrientation = camera.sensorOrientation;
    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else if (Platform.isAndroid) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    if (Platform.isAndroid &&
        format != InputImageFormat.nv21 &&
        format != InputImageFormat.yuv_420_888) {
      return null;
    }
    if (Platform.isIOS && format != InputImageFormat.bgra8888) {
      return null;
    }

    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    final metadata = InputImageMetadata(
      size: Size(image.width.toDouble(), image.height.toDouble()),
      rotation: rotation,
      format: format == InputImageFormat.yuv_420_888
          ? InputImageFormat.nv21
          : format,
      bytesPerRow: image.planes.first.bytesPerRow,
    );

    return InputImage.fromBytes(bytes: bytes, metadata: metadata);
  }

  /// Extracts a normalized geometric ratio signature from ML Kit facial landmarks.
  static List<double>? extractFaceSignature(Face face) {
    final leftEye = face.landmarks[FaceLandmarkType.leftEye]?.position;
    final rightEye = face.landmarks[FaceLandmarkType.rightEye]?.position;
    final nose = face.landmarks[FaceLandmarkType.noseBase]?.position;
    final leftMouth = face.landmarks[FaceLandmarkType.leftMouth]?.position;
    final rightMouth = face.landmarks[FaceLandmarkType.rightMouth]?.position;
    final bottomMouth = face.landmarks[FaceLandmarkType.bottomMouth]?.position;

    if (leftEye == null ||
        rightEye == null ||
        nose == null ||
        leftMouth == null ||
        rightMouth == null ||
        bottomMouth == null) {
      return null;
    }

    double dist(Point<int> a, Point<int> b) {
      final dx = (a.x - b.x).toDouble();
      final dy = (a.y - b.y).toDouble();
      return sqrt(dx * dx + dy * dy);
    }

    final eyeDist = dist(leftEye, rightEye);
    if (eyeDist < 10) return null;

    final mouthWidth = dist(leftMouth, rightMouth);
    final leftEyeToNose = dist(leftEye, nose);
    final rightEyeToNose = dist(rightEye, nose);
    final noseToMouth = dist(nose, bottomMouth);
    final leftEyeToMouth = dist(leftEye, leftMouth);
    final rightEyeToMouth = dist(rightEye, rightMouth);
    final boxRatio = face.boundingBox.height > 0
        ? face.boundingBox.width / face.boundingBox.height
        : 0.0;
    final eyeToBoxWidth = face.boundingBox.width > 0
        ? eyeDist / face.boundingBox.width
        : 0.0;

    return [
      mouthWidth / eyeDist,
      leftEyeToNose / eyeDist,
      rightEyeToNose / eyeDist,
      noseToMouth / eyeDist,
      leftEyeToMouth / eyeDist,
      rightEyeToMouth / eyeDist,
      boxRatio,
      eyeToBoxWidth,
    ];
  }

  /// Compares two geometric face signatures. Returns true only when both are valid and within tolerance.
  static bool isFaceSignatureMatch(
    List<double>? saved,
    List<double>? current, {
    double maxMeanDiff = 0.14,
    double maxSingleDiff = 0.25,
  }) {
    if (saved == null || current == null || saved.length != current.length) {
      return false;
    }
    double totalDiff = 0;
    for (int i = 0; i < saved.length; i++) {
      final diff = (saved[i] - current[i]).abs();
      if (diff > maxSingleDiff) {
        return false;
      }
      totalDiff += diff;
    }
    final meanDiff = totalDiff / saved.length;
    return meanDiff <= maxMeanDiff;
  }

  /// Validates that the face is looking roughly straight at the camera.
  static String? validateFacePose(Face face) {
    final yaw = face.headEulerAngleY ?? 0;
    final pitch = face.headEulerAngleX ?? 0;
    if (yaw.abs() > 22) {
      return 'Vui lòng nhìn thẳng vào camera';
    }
    if (pitch.abs() > 22) {
      return 'Giữ đầu thẳng, không cúi hoặc ngẩng quá mức';
    }
    if (face.leftEyeOpenProbability != null &&
        face.rightEyeOpenProbability != null) {
      if (face.leftEyeOpenProbability! < 0.25 &&
          face.rightEyeOpenProbability! < 0.25) {
        return 'Vui lòng mở mắt để xác thực';
      }
    }
    return null;
  }

  /// Kiểm tra khuôn mặt nằm gọn và đủ lớn trong khung hình.
  static String? validateFaceFraming(Face face, Size imageSize) {
    final shortSide = min(imageSize.width, imageSize.height);
    if (shortSide <= 0) return null;

    final box = face.boundingBox;
    if (box.width < shortSide * 0.22) {
      return 'Đưa khuôn mặt lại gần camera hơn';
    }
    if (box.width > shortSide * 0.88) {
      return 'Đưa khuôn mặt ra xa camera một chút';
    }

    final centerX = box.center.dx / imageSize.width;
    final centerY = box.center.dy / imageSize.height;
    if (centerX < 0.15 || centerX > 0.85 || centerY < 0.15 || centerY > 0.85) {
      return 'Đưa khuôn mặt vào chính giữa khung oval';
    }
    return null;
  }
}
