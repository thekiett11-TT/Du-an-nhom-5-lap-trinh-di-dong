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
    if (Platform.isIOS || Platform.isAndroid) {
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

  /// Kiểm tra tư thế đầu hợp lệ (cho phép xoay nhẹ khi đăng ký nhiều góc).
  static String? validateFacePose(
    Face face, {
    double maxYaw = 24,
    double maxPitch = 22,
    bool requireEyesOpen = true,
  }) {
    final yaw = face.headEulerAngleY ?? 0;
    final pitch = face.headEulerAngleX ?? 0;
    if (yaw.abs() > maxYaw) {
      return maxYaw <= 25
          ? 'Vui lòng nhìn thẳng hơn vào camera'
          : 'Không quay đầu quá góc cho phép';
    }
    if (pitch.abs() > maxPitch) {
      return 'Giữ đầu thẳng, không cúi hoặc ngẩng quá mức';
    }
    if (requireEyesOpen &&
        face.leftEyeOpenProbability != null &&
        face.rightEyeOpenProbability != null) {
      if (face.leftEyeOpenProbability! < 0.25 &&
          face.rightEyeOpenProbability! < 0.25) {
        return 'Vui lòng mở mắt rõ khi chụp';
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
    if (centerX < 0.14 || centerX > 0.86 || centerY < 0.14 || centerY > 0.86) {
      return 'Đưa khuôn mặt vào chính giữa khung oval';
    }
    return null;
  }
}
