import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/face_auth_service.dart';
import '../services/face_recognition_service.dart';
import '../services/mlkit_helper.dart';

class FaceVerifyResult {
  final String photoPath;
  final List<double>? faceSignature;
  final bool matched;
  final double confidenceScore;
  final String? failureReason;
  final bool fallbackToPinRequested;
  final int failedAttempts;

  const FaceVerifyResult({
    required this.photoPath,
    this.faceSignature,
    this.matched = true,
    this.confidenceScore = 1.0,
    this.failureReason,
    this.fallbackToPinRequested = false,
    this.failedAttempts = 0,
  });
}

class FaceVerifyScreen extends StatefulWidget {
  final bool isRegistration;
  final String title;
  final List<double>? expectedSignature;
  final bool allowPinFallback;
  final int maxRetriesBeforePin;
  final int fallbackTimeoutSeconds;

  const FaceVerifyScreen({
    super.key,
    required this.isRegistration,
    required this.title,
    this.expectedSignature,
    this.allowPinFallback = false,
    this.maxRetriesBeforePin = 3,
    this.fallbackTimeoutSeconds = 5,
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

  static const int _requiredStableFrames = 5;

  CameraController? _cameraController;
  CameraDescription? _cameraDescription;
  Timer? _fallbackTimer;

  bool _isBusy = false;
  bool _isCapturing = false;
  bool _permissionDenied = false;
  bool _faceReady = false;
  bool _pinFallbackHighlighted = false;
  bool _cameraFailed = false;
  int _stableFrames = 0;
  int _failedAttempts = 0;
  String? _lastCapturedPhotoPath;
  String? _lastFailureReason;
  DateTime _lastProcessedAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _guideMessage = 'Đang khởi động camera...';

  @override
  void initState() {
    super.initState();
    _initCamera();
    if (!widget.isRegistration && widget.allowPinFallback) {
      _fallbackTimer = Timer(
        Duration(seconds: widget.fallbackTimeoutSeconds),
        () {
          if (!mounted) return;
          setState(() {
            _pinFallbackHighlighted = true;
          });
        },
      );
    }
  }

  Future<void> _initCamera() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() {
          _permissionDenied = true;
          _cameraFailed = true;
          _pinFallbackHighlighted = true;
          _guideMessage = 'Cần cấp quyền Camera để nhận diện khuôn mặt.';
        });
      }
      return;
    }

    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      if (mounted) {
        setState(() {
          _cameraFailed = true;
          _pinFallbackHighlighted = true;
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
      await Future<void>.delayed(
        Duration(milliseconds: attempt == 0 ? 200 : 400),
      );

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
        _cameraFailed = true;
        _pinFallbackHighlighted = true;
        _guideMessage = 'Lỗi khởi tạo camera: $lastError';
      });
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isBusy || _isCapturing || _cameraDescription == null) return;
    final now = DateTime.now();
    if (now.difference(_lastProcessedAt).inMilliseconds < 250) return;

    _isBusy = true;
    _lastProcessedAt = now;

    try {
      final inputImage = MlKitHelper.inputImageFromCameraImage(
        image: image,
        camera: _cameraDescription!,
      );
      if (inputImage == null) return;

      final faces = await _faceDetector.processImage(inputImage);
      if (!mounted || _isCapturing) return;

      if (faces.isEmpty) {
        setState(() {
          _faceReady = false;
          _stableFrames = 0;
          _guideMessage = 'Không thấy khuôn mặt. Đưa mặt vào giữa khung.';
        });
      } else if (faces.length > 1) {
        setState(() {
          _faceReady = false;
          _stableFrames = 0;
          _guideMessage = 'Phát hiện nhiều khuôn mặt. Chỉ 1 người trong khung.';
        });
      } else {
        final face = faces.first;
        final imageSize = Size(image.width.toDouble(), image.height.toDouble());
        final framingIssue = MlKitHelper.validateFaceFraming(face, imageSize);
        final poseIssue = MlKitHelper.validateFacePose(face);
        final issue = framingIssue ?? poseIssue;

        if (issue != null) {
          setState(() {
            _faceReady = false;
            _stableFrames = 0;
            _guideMessage = issue;
          });
        } else {
          final nextStable = _stableFrames + 1;
          if (nextStable >= _requiredStableFrames) {
            setState(() {
              _faceReady = true;
              _stableFrames = _requiredStableFrames;
              _guideMessage = widget.isRegistration
                  ? 'Đang tự động chụp & lưu khuôn mặt...'
                  : 'Đang tự động xác thực khuôn mặt AI...';
            });
            await _captureAndVerify();
          } else {
            setState(() {
              _faceReady = true;
              _stableFrames = nextStable;
              _guideMessage =
                  'Giữ yên khuôn mặt... ($nextStable/$_requiredStableFrames)';
            });
          }
        }
      }
    } catch (_) {
      // Bỏ qua lỗi frame tạm thời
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
      _guideMessage = 'Đang phân tích khuôn mặt bằng MobileFaceNet AI...';
    });

    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      if (!mounted) return;
      final xFile = await controller.takePicture();
      _lastCapturedPhotoPath = xFile.path;

      final inputImage = InputImage.fromFilePath(xFile.path);
      final faces = await _faceDetector.processImage(inputImage);

      if (!mounted) return;

      if (faces.isEmpty) {
        await _restartStreamSafely(controller);
        setState(() {
          _isCapturing = false;
          _faceReady = false;
          _stableFrames = 0;
          _guideMessage = 'Không nhận diện được khuôn mặt trong ảnh chụp. Thử lại!';
        });
        return;
      }

      if (faces.length > 1) {
        await _restartStreamSafely(controller);
        setState(() {
          _isCapturing = false;
          _faceReady = false;
          _stableFrames = 0;
          _guideMessage = 'Có nhiều hơn 1 khuôn mặt. Vui lòng chụp 1 mình!';
        });
        return;
      }

      if (widget.isRegistration) {
        final embedding = await FaceRecognitionService.instance
            .extractEmbedding(File(xFile.path), faces.first);
        await _releaseCamera();
        if (mounted) {
          Navigator.of(context).pop(
            FaceVerifyResult(
              photoPath: xFile.path,
              faceSignature: embedding,
              matched: true,
              confidenceScore: 1.0,
            ),
          );
        }
        return;
      }

      // Chế độ xác thực điểm danh (Tầng 2 - Nhánh 1)
      final evaluation = await FaceAuthService.instance.verifyFaceFile(
        imageFile: File(xFile.path),
        face: faces.first,
        expectedEmbedding: widget.expectedSignature,
      );

      if (evaluation.matched) {
        await _releaseCamera();
        if (mounted) {
          Navigator.of(context).pop(
            FaceVerifyResult(
              photoPath: xFile.path,
              faceSignature: evaluation.embedding,
              matched: true,
              confidenceScore: evaluation.confidenceScore,
              failedAttempts: _failedAttempts,
            ),
          );
        }
        return;
      }

      // Không khớp: tăng bộ đếm thất bại & kích hoạt Điểm nối 2 (Fallback PIN sau 3 lần)
      _failedAttempts++;
      _lastFailureReason = evaluation.failureReason;

      if (widget.allowPinFallback &&
          _failedAttempts < widget.maxRetriesBeforePin) {
        await _restartStreamSafely(controller);
        if (mounted) {
          setState(() {
            _isCapturing = false;
            _faceReady = false;
            _stableFrames = 0;
            _guideMessage =
                'Lần $_failedAttempts/${widget.maxRetriesBeforePin}: ${evaluation.failureReason ?? "Không khớp"}. Vui lòng nhìn thẳng hoặc dùng PIN dự phòng.';
          });
        }
        return;
      }

      if (widget.allowPinFallback &&
          _failedAttempts >= widget.maxRetriesBeforePin) {
        if (mounted) {
          setState(() {
            _isCapturing = false;
            _faceReady = false;
            _stableFrames = 0;
            _pinFallbackHighlighted = true;
            _guideMessage =
                'Quét khuôn mặt thất bại $_failedAttempts lần. Hãy bấm "Xác thực bằng mã PIN 4 số" bên dưới để hoàn tất điểm danh!';
          });
        }
        return;
      }

      await _releaseCamera();
      if (mounted) {
        Navigator.of(context).pop(
          FaceVerifyResult(
            photoPath: xFile.path,
            faceSignature: evaluation.embedding,
            matched: false,
            confidenceScore: evaluation.confidenceScore,
            failureReason: evaluation.failureReason,
            failedAttempts: _failedAttempts,
          ),
        );
      }
    } catch (e) {
      await _restartStreamSafely(controller);
      if (mounted) {
        setState(() {
          _isCapturing = false;
          _faceReady = false;
          _stableFrames = 0;
          _pinFallbackHighlighted = true;
          _guideMessage = 'Sự cố camera tạm thời ($e). Bạn có thể chuyển sang PIN 4 số.';
        });
      }
    }
  }

  Future<void> _switchToPinFallback() async {
    await _releaseCamera();
    if (!mounted) return;
    Navigator.of(context).pop(
      FaceVerifyResult(
        photoPath: _lastCapturedPhotoPath ?? '',
        matched: false,
        confidenceScore: 0.0,
        failureReason: _lastFailureReason ??
            (_cameraFailed
                ? 'Camera gặp sự cố hoặc chưa được cấp quyền.'
                : 'Người dùng chuyển sang nhánh dự phòng mã PIN 4 số.'),
        fallbackToPinRequested: true,
        failedAttempts: _failedAttempts,
      ),
    );
  }

  Future<void> _restartStreamSafely(CameraController controller) async {
    try {
      if (mounted &&
          _cameraController == controller &&
          controller.value.isInitialized &&
          !controller.value.isStreamingImages) {
        await controller.startImageStream(_processCameraImage);
      }
    } catch (_) {}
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
    _fallbackTimer?.cancel();
    final controller = _cameraController;
    _cameraController = null;
    controller?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _cameraController;
    final reachedMaxFails =
        !widget.isRegistration && _failedAttempts >= widget.maxRetriesBeforePin;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (!widget.isRegistration && widget.allowPinFallback)
            TextButton.icon(
              onPressed: _switchToPinFallback,
              icon: const Icon(Icons.pin_outlined),
              label: const Text('Dùng PIN'),
            ),
        ],
      ),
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
                    Text(_guideMessage, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: openAppSettings,
                      child: const Text('Mở cài đặt quyền'),
                    ),
                    if (!widget.isRegistration && widget.allowPinFallback) ...[
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        onPressed: _switchToPinFallback,
                        icon: const Icon(Icons.pin),
                        label: const Text('Xác thực bằng mã PIN 4 số'),
                      ),
                    ],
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
                  color: reachedMaxFails
                      ? Colors.redAccent
                      : (_faceReady ? Colors.greenAccent : Colors.orangeAccent),
                  width: 3.5,
                ),
                borderRadius: BorderRadius.circular(150),
              ),
            ),
          ),
          if (!widget.isRegistration && _failedAttempts > 0)
            Positioned(
              top: 16,
              left: 20,
              right: 20,
              child: Center(
                child: Chip(
                  avatar: const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  label: Text(
                    'Thử quét khuôn mặt: $_failedAttempts/${widget.maxRetriesBeforePin} lần thất bại',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  backgroundColor: reachedMaxFails
                      ? Colors.red.shade700
                      : Colors.orange.shade800,
                ),
              ),
            ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 24,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _guideMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: reachedMaxFails
                              ? Colors.amberAccent
                              : (_faceReady ? Colors.greenAccent : Colors.white),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_stableFrames > 0 && !_isCapturing) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: _stableFrames / _requiredStableFrames,
                            minHeight: 6,
                            backgroundColor: Colors.white24,
                            color: Colors.greenAccent,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (!reachedMaxFails)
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
                            : 'Xác thực khuôn mặt AI',
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                    ),
                  ),
                if (!widget.isRegistration && widget.allowPinFallback) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: _pinFallbackHighlighted
                        ? FilledButton.icon(
                            onPressed: _switchToPinFallback,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.amber.shade700,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                            ),
                            icon: const Icon(Icons.dialpad_rounded),
                            label: const Text(
                              'Xác thực bằng mã PIN 4 số (Dự phòng)',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          )
                        : OutlinedButton.icon(
                            onPressed: _switchToPinFallback,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white54),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: const Icon(Icons.dialpad_rounded),
                            label: const Text('Chuyển sang mã PIN 4 số'),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
