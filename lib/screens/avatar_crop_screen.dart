import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';

/// Pure-Flutter 1:1 Avatar Editor with Zoom In/Out & Drag-to-Crop.
class AvatarCropScreen extends StatefulWidget {
  final File imageFile;
  const AvatarCropScreen({super.key, required this.imageFile});

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final GlobalKey _cropBoundaryKey = GlobalKey();

  double _scale = 1.0;
  double _baseScale = 1.0;
  Offset _offset = Offset.zero;
  Offset _startFocal = Offset.zero;
  Offset _startOffset = Offset.zero;
  bool _saving = false;

  void _onScaleStart(ScaleStartDetails details) {
    _baseScale = _scale;
    _startFocal = details.focalPoint;
    _startOffset = _offset;
  }

  void _onScaleUpdate(ScaleUpdateDetails details, double cropSize) {
    final nextScale = (_baseScale * details.scale).clamp(1.0, 5.0);
    final delta = details.focalPoint - _startFocal;
    final maxPan = (cropSize * (nextScale - 1.0)) / 2.0 + cropSize * 0.35;
    final nextOffset = Offset(
      (_startOffset.dx + delta.dx).clamp(-maxPan, maxPan),
      (_startOffset.dy + delta.dy).clamp(-maxPan, maxPan),
    );
    setState(() {
      _scale = nextScale;
      _offset = nextOffset;
    });
  }

  void _setZoom(double value, double cropSize) {
    final nextScale = value.clamp(1.0, 5.0);
    final maxPan = (cropSize * (nextScale - 1.0)) / 2.0 + cropSize * 0.35;
    setState(() {
      _scale = nextScale;
      _offset = Offset(
        _offset.dx.clamp(-maxPan, maxPan),
        _offset.dy.clamp(-maxPan, maxPan),
      );
    });
  }

  Future<void> _saveCroppedAvatar() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary = _cropBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;

      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      final docsDir = await getApplicationDocumentsDirectory();
      final outPath =
          '${docsDir.path}/pingmap_avatar_${DateTime.now().millisecondsSinceEpoch}.png';
      final outFile = File(outPath);
      await outFile.writeAsBytes(bytes, flush: true);

      if (mounted) Navigator.pop(context, outPath);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không lưu được ảnh cắt: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final cropSize = (screenWidth - 40).clamp(240.0, 340.0);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text(
          'Chỉnh sửa Avatar (1:1)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: _saving
                ? null
                : () => setState(() {
                      _scale = 1.0;
                      _offset = Offset.zero;
                    }),
            child: const Text('Đặt lại'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Kéo ảnh để căn giữa • Chụm 2 ngón hoặc kéo thanh bên dưới để phóng to / thu nhỏ',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
            Expanded(
              child: Center(
                child: SizedBox(
                  width: cropSize,
                  height: cropSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Captured 1:1 square region
                      RepaintBoundary(
                        key: _cropBoundaryKey,
                        child: ClipRect(
                          child: GestureDetector(
                            onScaleStart: _onScaleStart,
                            onScaleUpdate: (d) => _onScaleUpdate(d, cropSize),
                            child: Container(
                              width: cropSize,
                              height: cropSize,
                              color: Colors.grey.shade900,
                              child: Transform.translate(
                                offset: _offset,
                                child: Transform.scale(
                                  scale: _scale,
                                  child: Image.file(
                                    widget.imageFile,
                                    width: cropSize,
                                    height: cropSize,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Visual 1:1 square border + subtle circle avatar guide (not captured)
                      IgnorePointer(
                        child: Container(
                          width: cropSize,
                          height: cropSize,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: Center(
                            child: Container(
                              width: cropSize - 8,
                              height: cropSize - 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withAlpha(140),
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Zoom In / Out Controls
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        color: Colors.white,
                        icon: const Icon(Icons.zoom_out),
                        onPressed: () => _setZoom(_scale - 0.25, cropSize),
                      ),
                      Expanded(
                        child: Slider(
                          value: _scale,
                          min: 1.0,
                          max: 5.0,
                          onChanged: (v) => _setZoom(v, cropSize),
                        ),
                      ),
                      IconButton(
                        color: Colors.white,
                        icon: const Icon(Icons.zoom_in),
                        onPressed: () => _setZoom(_scale + 0.25, cropSize),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '${_scale.toStringAsFixed(1)}x',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white38),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed:
                              _saving ? null : () => Navigator.pop(context),
                          child: const Text('Hủy'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: _saving ? null : _saveCroppedAvatar,
                          child: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Dùng ảnh này (1:1)',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
