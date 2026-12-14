import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/app_controller.dart';

class QrScanScreen extends StatefulWidget {
  final AppController controller;
  const QrScanScreen({super.key, required this.controller});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _scannerCtrl = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: [BarcodeFormat.qrCode],
  );
  final TextEditingController _manualCtrl = TextEditingController();
  bool _handling = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_refresh);
  }

  @override
  void dispose() {
    c.removeListener(_refresh);
    _scannerCtrl.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _handleCode(String raw) async {
    if (_handling) return;
    _handling = true;
    final result = await c.pairFriendFromQr(raw);
    if (!mounted) return;

    if (result.friend != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã kết nối 2 chiều với ${result.friend!.name}! Cả 2 máy đều tự hiển thị nhau.',
          ),
        ),
      );
      c.switchTab(0, focusFriendId: result.friend!.id);
    } else {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Không thể kết nối bạn bè'),
          content: Text(
            result.errorMessage ?? 'Mã QR không hợp lệ.',
            style: const TextStyle(fontSize: 13),
          ),
          actions: [
            if (!c.supabaseConnected)
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  c.switchTab(4);
                },
                child: const Text('Mở Hồ sơ kết nối Supabase'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    }
    Future.delayed(const Duration(seconds: 2), () => _handling = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quét mã QR kết nối'),
        actions: [
          IconButton(
            tooltip: 'Bật/tắt đèn flash',
            icon: const Icon(Icons.flash_on),
            onPressed: () => _scannerCtrl.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Đổi camera',
            icon: const Icon(Icons.cameraswitch),
            onPressed: () => _scannerCtrl.switchCamera(),
          ),
          TextButton(
            onPressed: () => c.switchTab(4),
            child: const Text('QR của tôi'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!c.supabaseConnected)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.withAlpha(35),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber),
              ),
              child: Row(
                children: [
                  const Text('⚠️ '),
                  const Expanded(
                    child: Text(
                      'Cần kết nối Supabase trong Hồ sơ để 2 máy tự đồng bộ bạn bè 2 chiều khi quét QR.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => c.switchTab(4),
                    child: const Text('Cài đặt', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _scannerCtrl,
                      onDetect: (BarcodeCapture capture) {
                        final raw = capture.barcodes.isNotEmpty
                            ? capture.barcodes.first.rawValue
                            : null;
                        if (raw != null && raw.isNotEmpty) {
                          _handleCode(raw);
                        }
                      },
                    ),
                    Center(
                      child: Container(
                        width: 220,
                        height: 220,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFF10B981),
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Hoặc nhập ID tài khoản PingMap của bạn bè:',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _manualCtrl,
                        decoration: InputDecoration(
                          hintText: 'Ví dụ: PING-654321',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        if (_manualCtrl.text.trim().isNotEmpty) {
                          _handleCode(_manualCtrl.text.trim());
                          _manualCtrl.clear();
                        }
                      },
                      child: const Text('Kết nối'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
