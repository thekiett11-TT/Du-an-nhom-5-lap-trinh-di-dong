import 'dart:io';

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/user_account.dart';
import '../services/face_recognition_service.dart';
import '../services/mlkit_helper.dart';

class FaceEnrollResult {
  final List<List<double>> embeddings;
  final String primaryPhotoPath;

  const FaceEnrollResult({
    required this.embeddings,
    required this.primaryPhotoPath,
  });
}

class FaceKioskResult {
  final UserAccount matchedUser;
  final double similarity;
  final String capturedPhotoPath;

  const FaceKioskResult({
    required this.matchedUser,
    required this.similarity,
    required this.capturedPhotoPath,
  });
}

class FaceKioskScreen extends StatefulWidget {
  final bool isEnrollMode;
  final UserAccount? targetUser;
  final List<UserAccount> enrolledAccounts;

  const FaceKioskScreen._({
    required this.isEnrollMode,
    this.targetUser,
    this.enrolledAccounts = const [],
  });

  factory FaceKioskScreen.enroll({required UserAccount targetUser}) {
    return FaceKioskScreen._(
      isEnrollMode: true,
      targetUser: targetUser,
    );
  }

  factory FaceKioskScreen.identify({
    required List<UserAccount> enrolledAccounts,
  }) {
    return FaceKioskScreen._(
      isEnrollMode: false,
      enrolledAccounts: enrolledAccounts,
    );
  }

  @override
  State<FaceKioskScreen> createState() => _FaceKioskScreenState();
}

class _FaceKioskScreenState extends State<FaceKioskScreen> {
  static const List<String> _enrollPrompts = [
    'Bước 1/3: Nhìn thẳng vào camera',
    'Bước 2/3: Nghiêng nhẹ mặt sang trái',
    'Bước 3/3: Nghiêng nhẹ mặt sang phải',
  ];

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableLandmarks: true,
      performanceMode: FaceDetectorMode.accurate,
      minFaceSize: 0.22,
    ),
  );

  List<CameraDescription> _cameras = [];
  int _cameraIndex = 0;
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isProcessingFrame = false;
  bool _isCapturing = false;
  bool _faceReady = false;
  bool _requireBlink = true;

  // Trạng thái chớp mắt (Liveness chống giơ ảnh)
  bool _sawEyesOpen = false;
  bool _sawBlinkClosed = false;
  int _stableFrames = 0;

  // Trạng thái đăng ký 3 góc mặt
  final List<List<double>> _capturedEmbeddings = [];
  String? _primaryPhotoPath;

  // Trạng thái báo không nhận diện được (cho phép quét lại ngay)
  String? _unmatchedError;
  String _guideMessage = 'Đang khởi động camera...';

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera({int? preferredIndex}) async {
    final perm = await Permission.camera.request();
    if (!perm.isGranted) {
      if (!mounted) return;
      setState(() {
        _guideMessage = 'Cần cấp quyền Camera để nhận diện khuôn mặt.';
      });
      return;
    }

    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) {
        if (!mounted) return;
        setState(() => _guideMessage = 'Không tìm thấy camera trên thiết bị.');
        return;
      }

      if (preferredIndex != null && preferredIndex < _cameras.length) {
        _cameraIndex = preferredIndex;
      } else {
        final frontIdx = _cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
        );
        _cameraIndex = frontIdx >= 0 ? frontIdx : 0;
      }

      await _disposeCameraController();

      final controller = CameraController(
        _cameras[_cameraIndex],
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );

      await controller.initialize();
      await controller.startImageStream(_onCameraImage);

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _cameraController = controller;
        _cameraReady = true;
        _resetTrackingState();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _guideMessage = 'Lỗi khởi tạo camera: $e');
    }
  }

  Future<void> _disposeCameraController() async {
    final controller = _cameraController;
    _cameraController = null;
    if (controller != null) {
      try {
        if (controller.value.isStreamingImages) {
          await controller.stopImageStream();
        }
      } catch (_) {}
      try {
        await controller.dispose();
      } catch (_) {}
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isCapturing) return;
    setState(() => _cameraReady = false);
    final next = (_cameraIndex + 1) % _cameras.length;
    await _initCamera(preferredIndex: next);
  }

  void _resetTrackingState() {
    _faceReady = false;
    _sawEyesOpen = false;
    _sawBlinkClosed = false;
    _stableFrames = 0;
    _unmatchedError = null;
    _guideMessage = widget.isEnrollMode
        ? _enrollPrompts[_capturedEmbeddings.length.clamp(0, 2)]
        : (_requireBlink
            ? 'Đưa khuôn mặt vào khung oval rồi chớp mắt 1 lần'
            : 'Đưa khuôn mặt vào khung oval để chấm công');
  }

  Future<void> _onCameraImage(CameraImage image) async {
    if (_isProcessingFrame ||
        _isCapturing ||
        _unmatchedError != null ||
        _cameraController == null ||
        !_cameraController!.value.isInitialized) {
      return;
    }

    _isProcessingFrame = true;
    try {
      final inputImage = MlKitHelper.inputImageFromCameraImage(
        image: image,
        camera: _cameraController!.description,
      );
      if (inputImage == null) return;

      final faces = await _faceDetector.processImage(inputImage);
      if (!mounted || _isCapturing || _unmatchedError != null) return;

      if (faces.isEmpty) {
        setState(() {
          _faceReady = false;
          _sawEyesOpen = false;
          _sawBlinkClosed = false;
          _stableFrames = 0;
          _guideMessage = 'Không thấy khuôn mặt. Đưa mặt vào giữa khung oval.';
        });
        return;
      }

      if (faces.length > 1) {
        setState(() {
          _faceReady = false;
          _sawEyesOpen = false;
          _sawBlinkClosed = false;
          _stableFrames = 0;
          _guideMessage = 'Phát hiện nhiều khuôn mặt. Vui lòng đứng 1 người.';
        });
        return;
      }

      final face = faces.first;
      final sensorOrientation = _cameraController!.description.sensorOrientation;
      final isRotated = sensorOrientation == 90 || sensorOrientation == 270;
      final imageSize = isRotated
          ? Size(image.height.toDouble(), image.width.toDouble())
          : Size(image.width.toDouble(), image.height.toDouble());

      final framingIssue = MlKitHelper.validateFaceFraming(face, imageSize);
      if (framingIssue != null) {
        setState(() {
          _faceReady = false;
          _stableFrames = 0;
          _guideMessage = framingIssue;
        });
        return;
      }

      if (widget.isEnrollMode) {
        await _handleEnrollFrame(face);
      } else {
        await _handleIdentifyFrame(face);
      }
    } catch (_) {
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<void> _handleEnrollFrame(Face face) async {
    final step = _capturedEmbeddings.length;
    final poseIssue = MlKitHelper.validateFacePose(
      face,
      maxYaw: step == 0 ? 20 : 38,
      maxPitch: 24,
      requireEyesOpen: true,
    );
    if (poseIssue != null) {
      setState(() {
        _faceReady = false;
        _stableFrames = 0;
        _guideMessage = '${_enrollPrompts[step]}\n($poseIssue)';
      });
      return;
    }

    final nextStable = _stableFrames + 1;
    if (nextStable >= 5) {
      setState(() {
        _faceReady = true;
        _stableFrames = 0;
        _guideMessage = 'Đang chụp mẫu ${step + 1}/3...';
      });
      await _captureAndProcess();
    } else {
      setState(() {
        _faceReady = true;
        _stableFrames = nextStable;
        _guideMessage = '${_enrollPrompts[step]} — Giữ yên ($nextStable/5)';
      });
    }
  }

  Future<void> _handleIdentifyFrame(Face face) async {
    final poseIssue = MlKitHelper.validateFacePose(
      face,
      maxYaw: 24,
      maxPitch: 22,
      requireEyesOpen: false,
    );
    if (poseIssue != null) {
      setState(() {
        _faceReady = false;
        _stableFrames = 0;
        _guideMessage = poseIssue;
      });
      return;
    }

    if (!_requireBlink) {
      final nextStable = _stableFrames + 1;
      if (nextStable >= 4) {
        setState(() {
          _faceReady = true;
          _stableFrames = 0;
          _guideMessage = 'Đang đối chiếu khuôn mặt với CSDL...';
        });
        await _captureAndProcess();
      } else {
        setState(() {
          _faceReady = true;
          _stableFrames = nextStable;
          _guideMessage = 'Giữ yên khuôn mặt... ($nextStable/4)';
        });
      }
      return;
    }

    // Liveness: phát hiện chớp mắt (Mở -> Nhắm -> Mở)
    final left = face.leftEyeOpenProbability;
    final right = face.rightEyeOpenProbability;
    if (left == null || right == null) {
      setState(() {
        _faceReady = true;
        _guideMessage = 'Đưa mặt đủ sáng rồi chớp mắt 1 lần...';
      });
      return;
    }

    final eyesOpen = left > 0.52 && right > 0.52;
    final eyesClosed = left < 0.35 && right < 0.35;

    if (!_sawEyesOpen) {
      if (eyesOpen) {
        setState(() {
          _faceReady = true;
          _sawEyesOpen = true;
          _guideMessage = 'Tốt! Hãy CHỚP MẮT 1 lần để xác thực người thật';
        });
      } else {
        setState(() {
          _faceReady = false;
          _guideMessage = 'Mở mắt nhìn vào camera trước khi chớp mắt';
        });
      }
      return;
    }

    if (!_sawBlinkClosed) {
      if (eyesClosed) {
        setState(() {
          _faceReady = true;
          _sawBlinkClosed = true;
          _guideMessage = 'Đã nhận chớp mắt — Mở mắt để đối chiếu...';
        });
      } else {
        setState(() {
          _faceReady = true;
          _guideMessage = 'Hãy CHỚP MẮT 1 lần để điểm danh!';
        });
      }
      return;
    }

    if (eyesOpen) {
      setState(() {
        _faceReady = true;
        _sawEyesOpen = false;
        _sawBlinkClosed = false;
        _guideMessage = 'Xác thực người thật OK! Đang đối chiếu CSDL...';
      });
      await _captureAndProcess();
    }
  }

  Future<void> _captureAndProcess() async {
    if (_isCapturing || _cameraController == null) return;

    setState(() {
      _isCapturing = true;
    });

    try {
      if (_cameraController!.value.isStreamingImages) {
        await _cameraController!.stopImageStream();
      }
      final xFile = await _cameraController!.takePicture();
      final inputImage = InputImage.fromFilePath(xFile.path);
      final faces = await _faceDetector.processImage(inputImage);

      if (!mounted) return;

      if (faces.isEmpty) {
        await _resumeStreamWithMessage(
          'Không phát hiện khuôn mặt trong ảnh chụp. Thử lại!',
        );
        return;
      }
      if (faces.length > 1) {
        await _resumeStreamWithMessage(
          'Có nhiều hơn 1 khuôn mặt. Vui lòng đứng 1 người!',
        );
        return;
      }

      final embedding = await FaceRecognitionService.instance.extractEmbedding(
        File(xFile.path),
        faces.first,
      );

      if (!mounted) return;

      if (widget.isEnrollMode) {
        _primaryPhotoPath ??= xFile.path;
        _capturedEmbeddings.add(embedding);

        if (_capturedEmbeddings.length >= _enrollPrompts.length) {
          Navigator.of(context).pop(
            FaceEnrollResult(
              embeddings: List<List<double>>.from(_capturedEmbeddings),
              primaryPhotoPath: _primaryPhotoPath!,
            ),
          );
          return;
        }

        // Chuyển sang bước chụp góc tiếp theo
        setState(() {
          _isCapturing = false;
          _faceReady = false;
          _stableFrames = 0;
          _guideMessage = _enrollPrompts[_capturedEmbeddings.length];
        });
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (mounted && _cameraController != null) {
          await _cameraController!.startImageStream(_onCameraImage);
        }
        return;
      }

      // Chế độ máy chấm công 1:N
      final matchResult = FaceRecognitionService.instance.findBestMatch(
        embedding,
        widget.enrolledAccounts,
      );

      if (matchResult.isMatched) {
        Navigator.of(context).pop(
          FaceKioskResult(
            matchedUser: matchResult.matchedUser!,
            similarity: matchResult.bestSimilarity,
            capturedPhotoPath: xFile.path,
          ),
        );
        return;
      }

      final bestPct = (matchResult.bestSimilarity * 100).toStringAsFixed(1);
      final reqPct =
          (FaceRecognitionService.defaultThreshold * 100).toStringAsFixed(0);
      final msg = matchResult.isAmbiguous
          ? 'Khuôn mặt gần giống nhiều tài khoản ($bestPct%). Vui lòng đứng nơi đủ sáng và thử lại.'
          : 'Không tìm thấy khuôn mặt khớp trong CSDL (cao nhất $bestPct% < yêu cầu $reqPct%).';

      setState(() {
        _isCapturing = false;
        _faceReady = false;
        _unmatchedError = msg;
      });
    } catch (e) {
      if (!mounted) return;
      await _resumeStreamWithMessage('Lỗi xử lý ảnh khuôn mặt: $e');
    }
  }

  Future<void> _resumeStreamWithMessage(String message) async {
    setState(() {
      _isCapturing = false;
      _faceReady = false;
      _sawEyesOpen = false;
      _sawBlinkClosed = false;
      _stableFrames = 0;
      _unmatchedError = null;
      _guideMessage = message;
    });
    try {
      if (_cameraController != null &&
          _cameraController!.value.isInitialized &&
          !_cameraController!.value.isStreamingImages) {
        await _cameraController!.startImageStream(_onCameraImage);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposeCameraController();
    _faceDetector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isEnrollMode
        ? 'Đăng ký mặt: ${widget.targetUser?.fullName ?? ""}'
        : 'Máy chấm công Face ID (1:N)';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title, style: const TextStyle(fontSize: 16)),
        actions: [
          if (!widget.isEnrollMode)
            IconButton(
              tooltip: _requireBlink
                  ? 'Chống giả mạo (chớp mắt): ĐANG BẬT'
                  : 'Chống giả mạo (chớp mắt): ĐANG TẮT',
              icon: Icon(
                _requireBlink ? Icons.visibility : Icons.visibility_off,
                color: _requireBlink ? Colors.greenAccent : Colors.orangeAccent,
              ),
              onPressed: _isCapturing
                  ? null
                  : () {
                      setState(() {
                        _requireBlink = !_requireBlink;
                        _resetTrackingState();
                      });
                    },
            ),
          if (_cameras.length >= 2)
            IconButton(
              tooltip: 'Đổi camera trước / sau',
              icon: const Icon(Icons.cameraswitch_outlined),
              onPressed: _isCapturing ? null : _switchCamera,
            ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_cameraReady && _cameraController != null)
            Center(child: CameraPreview(_cameraController!))
          else
            const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),

          // Thanh hướng dẫn phía trên
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Column(
              children: [
                if (widget.isEnrollMode) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_enrollPrompts.length, (i) {
                      final done = i < _capturedEmbeddings.length;
                      final active = i == _capturedEmbeddings.length;
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: done
                              ? Colors.green
                              : (active
                                  ? Colors.indigoAccent
                                  : Colors.white24),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          done ? '✓ Góc ${i + 1}' : 'Góc ${i + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 10),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      'CSDL: ${widget.enrolledAccounts.length} nhân sự • '
                      '${_requireBlink ? "Chống giả mạo: Chớp mắt" : "Quét nhanh"}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _faceReady
                          ? Colors.greenAccent
                          : Colors.orangeAccent,
                    ),
                  ),
                  child: Text(
                    _guideMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Khung oval hướng dẫn đặt khuôn mặt
          Center(
            child: Container(
              width: 250,
              height: 320,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(160),
                border: Border.all(
                  color: _unmatchedError != null
                      ? Colors.redAccent
                      : (_faceReady ? Colors.greenAccent : Colors.white),
                  width: 3.5,
                ),
              ),
            ),
          ),

          // Overlay khi không khớp ai trong CSDL
          if (_unmatchedError != null)
            Positioned(
              left: 20,
              right: 20,
              bottom: 32,
              child: Card(
                color: Colors.red.shade900.withValues(alpha: 0.94),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.no_accounts_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'KHÔNG NHẬN DIỆN ĐƯỢC',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _unmatchedError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('Đóng'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _resumeStreamWithMessage(
                                _requireBlink
                                    ? 'Đưa mặt vào khung oval rồi chớp mắt 1 lần'
                                    : 'Đưa mặt vào khung oval để chấm công',
                              ),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Quét lại'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            // Nút chụp thủ công hỗ trợ khi cần
            Positioned(
              left: 24,
              right: 24,
              bottom: 28,
              child: FilledButton.icon(
                onPressed: (_faceReady && !_isCapturing)
                    ? _captureAndProcess
                    : null,
                icon: _isCapturing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.camera_alt_rounded),
                label: Text(
                  widget.isEnrollMode
                      ? 'Chụp mẫu ${_capturedEmbeddings.length + 1}/3 ngay'
                      : 'Chụp & đối chiếu ngay',
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
