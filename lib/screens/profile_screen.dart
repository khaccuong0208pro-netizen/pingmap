import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import 'avatar_crop_screen.dart';

class ProfileScreen extends StatefulWidget {
  final AppController controller;
  const ProfileScreen({super.key, required this.controller});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _emojis = ['PM', '🏍️', '😎', '🦊', '🚀', '⚡', '🎧'];
  static const _colors = [
    0xFF2563EB,
    0xFF7C3AED,
    0xFFEC4899,
    0xFF10B981,
    0xFFF59E0B,
    0xFFEF4444,
  ];

  late TextEditingController _nameCtrl;
  final ImagePicker _picker = ImagePicker();

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: c.profile.displayName);
    c.addListener(_refresh);
  }

  @override
  void dispose() {
    c.removeListener(_refresh);
    _nameCtrl.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _pickAvatarPhoto() async {
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 92,
      );
      if (file == null || !mounted) return;

      // Open 1:1 Zoom In/Out & Crop screen before applying avatar
      final String? croppedPath = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => AvatarCropScreen(imageFile: File(file.path)),
        ),
      );
      if (croppedPath != null) {
        await c.updateProfile(c.profile.copyWith(avatarImagePath: croppedPath));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Đã cập nhật ảnh đại diện 1:1 mới!')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không chọn được ảnh: $e')),
        );
      }
    }
  }

  void _openSupabaseDialog() {
    final urlCtrl = TextEditingController(text: c.supabaseUrl ?? '');
    final keyCtrl = TextEditingController(text: c.supabaseAnonKey ?? '');
    bool testing = false;
    String? liveError = c.supabaseLastError;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Kết nối Supabase (Đồng bộ 2 chiều)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Dán Project URL & Anon Public Key (từ Supabase → Project Settings → API) và nhớ chạy file supabase/schema.sql trong SQL Editor.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Supabase Project URL',
                    hintText: 'https://xxxx.supabase.co',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Supabase Anon Key',
                    hintText: 'eyJhbGciOi...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (liveError != null && liveError!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.withAlpha(25),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.red.withAlpha(130)),
                    ),
                    child: Text(
                      'Lỗi thực tế:\n$liveError',
                      style: const TextStyle(fontSize: 12, color: Colors.red),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: testing ? null : () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: testing
                  ? null
                  : () async {
                      setDlgState(() {
                        testing = true;
                        liveError = null;
                      });
                      final err =
                          await c.connectSupabase(urlCtrl.text, keyCtrl.text);
                      if (!ctx.mounted) return;
                      if (err == null) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              '✅ Kết nối Supabase thành công! Quét QR sẽ tự đồng bộ 2 chiều.',
                            ),
                          ),
                        );
                      } else {
                        setDlgState(() {
                          testing = false;
                          liveError = err;
                        });
                      }
                    },
              child: testing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Lưu & Kiểm tra'),
            ),
          ],
        ),
      ),
    );
  }

  void _openMapboxTokenDialog() {
    final ctrl = TextEditingController(text: c.mapboxToken);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nhập Mapbox Public Token'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Access Token (pk.ey...)',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () async {
              await c.setMapboxToken(ctrl.text);
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ctrl.text.trim().isEmpty
                          ? 'Đã xóa Mapbox Token.'
                          : 'Đã bật bản đồ Mapbox HD!',
                    ),
                  ),
                );
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = c.profile;
    final hasPhoto =
        p.avatarImagePath != null && File(p.avatarImagePath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hồ sơ & Cài đặt tài khoản',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'ID cố định: ${p.accountCode}',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cấu hình Supabase Cloud',
            icon: Icon(
              c.supabaseConnected ? Icons.cloud_done : Icons.cloud_off,
              color: c.supabaseConnected ? Colors.green : Colors.amber,
            ),
            onPressed: _openSupabaseDialog,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // 0. Supabase Connection Diagnostics Card
          _sectionCard(
            theme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      c.supabaseConnected ? Icons.cloud_done : Icons.cloud_off,
                      color: c.supabaseConnected ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.supabaseConnected
                            ? 'Đã kết nối Supabase (Đồng bộ 2 chiều)'
                            : 'Chưa kết nối máy chủ Supabase',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: _openSupabaseDialog,
                      child: Text(
                        c.supabaseConnected ? 'Cài đặt' : 'Kết nối',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                if (c.supabaseLastError != null &&
                    c.supabaseLastError!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Chi tiết lỗi: ${c.supabaseLastError}',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ] else if (c.supabaseConnected) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Sẵn sàng quét QR kết bạn 2 chiều, chia sẻ GPS và chat giữa nhiều máy.',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 1. Name & Avatar Editor (with 1:1 Zoom & Crop)
          _sectionCard(
            theme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: _pickAvatarPhoto,
                      child: hasPhoto
                          ? CircleAvatar(
                              radius: 30,
                              backgroundImage:
                                  FileImage(File(p.avatarImagePath!)),
                            )
                          : CircleAvatar(
                              radius: 30,
                              backgroundColor: p.color,
                              child: Text(
                                p.avatarText,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _nameCtrl,
                        decoration: InputDecoration(
                          labelText: 'Tên hiển thị của bạn',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onChanged: (v) {
                          if (v.trim().isNotEmpty) {
                            c.updateProfile(p.copyWith(displayName: v.trim()));
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Đặt Avatar (Icon / Màu / Ảnh 1:1)',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    TextButton.icon(
                      onPressed: _pickAvatarPhoto,
                      icon: const Icon(Icons.crop, size: 16),
                      label: const Text('Chọn & Cắt ảnh 1:1',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  children: _emojis.map((em) {
                    return ChoiceChip(
                      selected: !hasPhoto && p.avatarText == em,
                      label: Text(em),
                      onSelected: (_) => c.updateProfile(
                        p.copyWith(avatarText: em, clearAvatarImage: true),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: _colors.map((colVal) {
                    final sel = p.avatarColorValue == colVal;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () => c.updateProfile(
                            p.copyWith(avatarColorValue: colVal)),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(colVal),
                            border: sel
                                ? Border.all(
                                    color: theme.colorScheme.onSurface,
                                    width: 2.5,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 2. Permanent Account QR Card (1 Account = 1 QR)
          _sectionCard(
            theme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mã QR riêng của tài khoản',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        Text(
                          'Bạn bè quét mã này -> Cả 2 tự động kết bạn',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: p.accountCode));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text('Đã sao chép ${p.accountCode}')),
                          );
                        }
                      },
                      child: const Text('Sao chép ID'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: QrImageView(
                        data: p.qrPayload,
                        size: 112,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p.accountCode,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Người kia chỉ cần quét 1 lần, máy bạn cũng tự hiện người kia.',
                            style: TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.refresh, size: 15),
                            label: const Text(
                              'Đổi mã bảo mật',
                              style: TextStyle(fontSize: 12),
                            ),
                            onPressed: () {
                              c.resetQrSecret();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Đã tạo mã bảo mật QR mới cho tài khoản.'),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 3. Location Sharing Policy
          _sectionCard(
            theme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Quyền chia sẻ vị trí thực',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                RadioListTile<SharePolicy>(
                  contentPadding: EdgeInsets.zero,
                  value: SharePolicy.always,
                  groupValue: p.sharePolicy,
                  title: const Text(
                    '🌍 Toàn thời gian (24/7)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: const Text(
                    'Cập nhật vị trí liên tục kể cả khi tắt màn hình.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) {
                      c.updateProfile(p.copyWith(sharePolicy: v),
                          restartGps: true);
                    }
                  },
                ),
                RadioListTile<SharePolicy>(
                  contentPadding: EdgeInsets.zero,
                  value: SharePolicy.whileUsing,
                  groupValue: p.sharePolicy,
                  title: const Text(
                    '📱 Chỉ khi đang dùng ứng dụng',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: const Text(
                    'Thoát app hoặc khóa máy sẽ tự tạm dừng gửi vị trí.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) {
                    if (v != null) {
                      c.updateProfile(p.copyWith(sharePolicy: v),
                          restartGps: true);
                    }
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 4. Privacy History Toggle + Background GPS + Mapbox Key
          _sectionCard(
            theme,
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: p.allowHistoryView,
                  title: const Text(
                    'Cho phép xem lịch sử hành trình',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: const Text(
                    'Người khác có thể check vạch xanh & điểm dừng 30 ngày của bạn.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) =>
                      c.updateProfile(p.copyWith(allowHistoryView: v)),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: p.bgEnabled,
                  title: const Text(
                    'Cho phép chạy ngầm GPS',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: const Text(
                    'Android Foreground Service & iOS Background Location.',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) => c.updateProfile(p.copyWith(bgEnabled: v),
                      restartGps: true),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _bgModeChip('⚡ Tiết kiệm', BgTrackingMode.smart),
                    const SizedBox(width: 6),
                    _bgModeChip('🎯 Siêu mượt', BgTrackingMode.high),
                    const SizedBox(width: 6),
                    _bgModeChip('👻 Làm mờ', BgTrackingMode.ghost),
                  ],
                ),
                const Divider(height: 22),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Mapbox Token HD (Tùy chọn)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: Text(
                    c.mapboxToken.isEmpty
                        ? 'Đang dùng bản đồ Esri/Vệ tinh miễn phí không cần key'
                        : 'Đã gắn Mapbox Token',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: TextButton(
                    onPressed: _openMapboxTokenDialog,
                    child: const Text('Nhập key'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bgModeChip(String label, BgTrackingMode mode) {
    return Expanded(
      child: ChoiceChip(
        selected: c.profile.bgMode == mode,
        label: Text(label, style: const TextStyle(fontSize: 12)),
        onSelected: (_) =>
            c.updateProfile(c.profile.copyWith(bgMode: mode), restartGps: true),
      ),
    );
  }

  Widget _sectionCard(ThemeData theme, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: child,
    );
  }
}
