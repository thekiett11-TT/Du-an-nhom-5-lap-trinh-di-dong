import 'dart:io';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/face_recognition_service.dart';
import '../services/mlkit_helper.dart';

class FaceVerifyResult {
  final String photoPath;
  final List<double>? faceSignature;
  final bool matched;
  final String? failureReason;

  const FaceVerifyResult({
    required this.photoPath,
    this.faceSignature,
    this.matched = true,
    this.failureReason,
  });
}

class FaceVerifyScreen extends StatefulWidget {
  final bool isRegistration;
  final String title;
  final List<double>? expectedSignature;

  const FaceVerifyScreen({
    super.key,
    required this.isRegistration,
    required this.title,
    this.expectedSignature,
  });

  @override
  State<FaceVerifyScreen> createState() => _FaceVerifyScreenState();
}

class _FaceVerifyScreenState extends State<FaceVerifyScreen> {
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableLandmarks: true,
      enableClassification: true,
      enableTracking: false,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  CameraController? _cameraController;
  CameraDescription? _cameraDescription;
  bool _isBusy = false;
  bool _isCapturing = false;
  bool _permissionDenied = false;
  bool _faceReady = false;
  String _guideMessage = 'Đang khởi động camera...';

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() {
          _permissionDenied = true;
          _guideMessage = 'Cần cấp quyền Camera để nhận diện khuôn mặt.';
        });
      }
      return;
    }

    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      if (mounted) {
        setState(() {
          _guideMessage = 'Không tìm thấy camera trên thiết bị.';
        });
      }
      return;
    }

    final frontCamera = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    Object? lastError;
    for (int attempt = 0; attempt < 3; attempt++) {
      if (!mounted) return;
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }

      final controller = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );

      try {
        await controller.initialize();
        if (!mounted) {
          await controller.dispose();
          return;
        }
        _cameraController = controller;
        _cameraDescription = frontCamera;
        _guideMessage = 'Đưa khuôn mặt vào khung oval';
        await controller.startImageStream(_processCameraImage);
        if (mounted) setState(() {});
        return;
      } catch (e) {
        lastError = e;
        try {
          await controller.dispose();
        } catch (_) {}
      }
    }

    if (mounted) {
      setState(() {
        _guideMessage = 'Lỗi khởi tạo camera: $lastError';
      });
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isBusy || _isCapturing || _cameraDescription == null) return;
    _isBusy = true;

    try {
      final inputImage = MlKitHelper.inputImageFromCameraImage(
        image: image,
        camera: _cameraDescription!,
      );
      if (inputImage == null) return;

      final faces = await _faceDetector.processImage(inputImage);
      if (!mounted) return;

      if (faces.isEmpty) {
        setState(() {
          _faceReady = false;
          _guideMessage = 'Không thấy khuôn mặt. Đưa mặt vào giữa khung.';
        });
      } else if (faces.length > 1) {
        setState(() {
          _faceReady = false;
          _guideMessage = 'Phát hiện nhiều khuôn mặt. Chỉ 1 người trong khung.';
        });
      } else {
        final poseIssue = MlKitHelper.validateFacePose(faces.first);
        if (poseIssue != null) {
          setState(() {
            _faceReady = false;
            _guideMessage = poseIssue;
          });
        } else {
          setState(() {
            _faceReady = true;
            _guideMessage = widget.isRegistration
                ? 'Khuôn mặt rõ nét! Nhấn nút để lưu ảnh.'
                : 'Đã nhận diện khuôn mặt! Nhấn nút để điểm danh.';
          });
        }
      }
    } catch (_) {
      // Ignore transient frame decode errors
    } finally {
      _isBusy = false;
    }
  }

  Future<void> _captureAndVerify() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _isCapturing) {
      return;
    }

    setState(() {
      _isCapturing = true;
      _guideMessage = 'Đang xử lý ảnh khuôn mặt bằng Google ML Kit...';
    });

    try {
      await controller.stopImageStream();
      final xFile = await controller.takePicture();

      final inputImage = InputImage.fromFilePath(xFile.path);
      final faces = await _faceDetector.processImage(inputImage);

      if (!mounted) return;

      if (faces.isEmpty) {
        await controller.startImageStream(_processCameraImage);
        setState(() {
          _isCapturing = false;
          _faceReady = false;
          _guideMessage = 'Không nhận diện được khuôn mặt trong ảnh chụp. Thử lại!';
        });
        return;
      }

      if (faces.length > 1) {
        await controller.startImageStream(_processCameraImage);
        setState(() {
          _isCapturing = false;
          _faceReady = false;
          _guideMessage = 'Có nhiều hơn 1 khuôn mặt. Vui lòng chụp 1 mình!';
        });
        return;
      }

      final embedding = await FaceRecognitionService.instance.extractEmbedding(
        File(xFile.path),
        faces.first,
      );

      if (!widget.isRegistration) {
        if (widget.expectedSignature == null ||
            widget.expectedSignature!.length != FaceRecognitionService.embeddingSize) {
          await _releaseCamera();
          if (mounted) {
            Navigator.of(context).pop(
              FaceVerifyResult(
                photoPath: xFile.path,
                faceSignature: embedding,
                matched: false,
                failureReason:
                    'Hồ sơ chưa có dữ liệu MobileFaceNet hợp lệ. Vui lòng chụp lại ảnh khuôn mặt trong Hồ sơ.',
              ),
            );
          }
          return;
        }

        final similarity = FaceRecognitionService.instance.cosineSimilarity(
          widget.expectedSignature!,
          embedding,
        );
        final matched = similarity >= FaceRecognitionService.defaultThreshold;
        if (!matched) {
          await _releaseCamera();
          if (mounted) {
            Navigator.of(context).pop(
              FaceVerifyResult(
                photoPath: xFile.path,
                faceSignature: embedding,
                matched: false,
                failureReason:
                    'Khuôn mặt không khớp với ảnh hồ sơ (độ tương đồng ${(similarity * 100).toStringAsFixed(1)}% < yêu cầu ${(FaceRecognitionService.defaultThreshold * 100).toStringAsFixed(0)}%).',
              ),
            );
          }
          return;
        }
      }

      await _releaseCamera();
      if (mounted) {
        Navigator.of(context).pop(
          FaceVerifyResult(
            photoPath: xFile.path,
            faceSignature: embedding,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCapturing = false;
          _guideMessage = 'Lỗi khi chụp ảnh: $e';
        });
      }
    }
  }

  Future<void> _releaseCamera() async {
    final controller = _cameraController;
    _cameraController = null;
    if (controller == null) return;
    if (mounted) setState(() {});
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (_) {}
    try {
      await controller.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    final controller = _cameraController;
    _cameraController = null;
    controller?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _cameraController;

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_permissionDenied)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.no_photography, size: 64),
                    const SizedBox(height: 12),
                    Text(_guideMessage),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: openAppSettings,
                      child: const Text('Mở cài đặt quyền'),
                    ),
                  ],
                ),
              ),
            )
          else if (controller != null && controller.value.isInitialized)
            CameraPreview(controller)
          else
            const Center(child: CircularProgressIndicator()),
          Center(
            child: Container(
              width: 240,
              height: 310,
              decoration: BoxDecoration(
                border: Border.all(
                  color: _faceReady ? Colors.greenAccent : Colors.orangeAccent,
                  width: 3.5,
                ),
                borderRadius: BorderRadius.circular(150),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 28,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _guideMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _faceReady ? Colors.greenAccent : Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: (_faceReady && !_isCapturing)
                        ? _captureAndVerify
                        : null,
                    icon: _isCapturing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.camera_alt),
                    label: Text(
                      widget.isRegistration
                          ? 'Chụp & Lưu ảnh khuôn mặt'
                          : 'Xác thực khuôn mặt & Điểm danh',
                    ),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
