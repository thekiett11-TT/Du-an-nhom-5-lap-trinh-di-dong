import 'package:material_ui/material_ui.dart';

/// Bộ mã hóa chuẩn ISO/IEC 15417 Code 128B thuần Dart (quét được bằng Google ML Kit Barcode).
class Code128Encoder {
  static const List<String> _patterns = [
    '212222', '222122', '222221', '121223', '121322', '131222', '122213',
    '122312', '132212', '221213', '221312', '231212', '112232', '122132',
    '122231', '113222', '123122', '123221', '223211', '221132', '221231',
    '213212', '223112', '312131', '311222', '321122', '321221', '312212',
    '322112', '322211', '212123', '212321', '232121', '111323', '131123',
    '131321', '112313', '132113', '132311', '211313', '231113', '231311',
    '112133', '112331', '132131', '113123', '113321', '133121', '313121',
    '211331', '231131', '213113', '213311', '213131', '311123', '311321',
    '331121', '312113', '312311', '332111', '314111', '221411', '431111',
    '111224', '111422', '121124', '121421', '141122', '141221', '112214',
    '112412', '122114', '122411', '142112', '142211', '241211', '221114',
    '413111', '241112', '134111', '111242', '121142', '121241', '114212',
    '124112', '124211', '411212', '421112', '421211', '212141', '214121',
    '412121', '111143', '111341', '131141', '114113', '114311', '411113',
    '411311', '113141', '114131', '311141', '411131', '211412', '211214',
    '211232', '2331112',
  ];

  /// Chuyển chuỗi ASCII (vd: NV2026_05, CN2026_01, HS2026_01) thành danh sách bit module (true = vạch đen).
  static List<bool> encode(String input) {
    final sanitized = input.trim();
    if (sanitized.isEmpty) return const [];

    const startCodeB = 104;
    const stopCode = 106;

    final values = <int>[startCodeB];
    int checksum = startCodeB;

    for (int i = 0; i < sanitized.length; i++) {
      final codeUnit = sanitized.codeUnitAt(i);
      final value = (codeUnit >= 32 && codeUnit <= 126) ? codeUnit - 32 : 0;
      values.add(value);
      checksum += value * (i + 1);
    }

    values.add(checksum % 103);
    values.add(stopCode);

    final modules = <bool>[];
    for (final v in values) {
      final pattern = _patterns[v];
      bool isBar = true;
      for (int i = 0; i < pattern.length; i++) {
        final width = int.parse(pattern[i]);
        for (int w = 0; w < width; w++) {
          modules.add(isBar);
        }
        isBar = !isBar;
      }
    }
    return modules;
  }
}

class Code128BarcodeWidget extends StatelessWidget {
  final String data;
  final double height;
  final bool showLabel;

  const Code128BarcodeWidget({
    super.key,
    required this.data,
    this.height = 74,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    final modules = Code128Encoder.encode(data);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: height,
            child: CustomPaint(
              painter: _Code128Painter(modules),
            ),
          ),
          if (showLabel) ...[
            const SizedBox(height: 6),
            Text(
              data,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
                letterSpacing: 2.2,
                fontSize: 13,
                color: Colors.black87,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Code128Painter extends CustomPainter {
  final List<bool> modules;

  const _Code128Painter(this.modules);

  @override
  void paint(Canvas canvas, Size size) {
    if (modules.isEmpty) return;

    const quietModules = 10;
    final totalModules = modules.length + quietModules * 2;
    final moduleWidth = size.width / totalModules;

    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;

    for (int i = 0; i < modules.length; i++) {
      if (!modules[i]) continue;
      final left = (i + quietModules) * moduleWidth;
      canvas.drawRect(
        Rect.fromLTWH(left, 0, moduleWidth + 0.15, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Code128Painter oldDelegate) {
    return oldDelegate.modules != modules;
  }
}
