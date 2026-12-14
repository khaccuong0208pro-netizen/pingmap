import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import '../services/external_maps_service.dart';

class ChatScreen extends StatefulWidget {
  final AppController controller;
  const ChatScreen({super.key, required this.controller});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  String? _activeFriendId;
  final TextEditingController _inputCtrl = TextEditingController();

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_refresh);
  }

  @override
  void dispose() {
    c.removeListener(_refresh);
    _inputCtrl.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _sendText() {
    final txt = _inputCtrl.text.trim();
    if (txt.isEmpty || _activeFriendId == null) return;
    c.sendChatMessage(friendId: _activeFriendId!, text: txt);
    _inputCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (_activeFriendId != null) {
      final matches = c.friends.where((f) => f.id == _activeFriendId);
      final friend = matches.isEmpty ? null : matches.first;
      if (friend != null) {
        return _buildChatRoom(context, friend);
      }
    }
    return _buildThreadsList(context);
  }

  Widget _buildThreadsList(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tin nhắn trực tiếp',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'Nhắn tin & gửi ghim vị trí không quảng cáo',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      body: c.friends.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('💬', style: TextStyle(fontSize: 42)),
                    const SizedBox(height: 10),
                    const Text(
                      'Chưa có bạn bè để nhắn tin',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Quét mã QR của bạn bè để kết nối chia sẻ vị trí và chat trực tiếp.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      icon: const Icon(Icons.qr_code_scanner, size: 18),
                      label: const Text('Quét mã QR ngay'),
                      onPressed: () => c.switchTab(2),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: c.friends.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, idx) {
          final f = c.friends[idx];
          final list = c.messagesForFriend(f.id);
          final last = list.isNotEmpty ? list.last : null;
          final dist =
              AppController.formatDistance(c.distanceMetersTo(f.position));

          return ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            tileColor: theme.colorScheme.surfaceContainerLow,
            leading: CircleAvatar(
              backgroundColor: f.color,
              child: Text(
                f.shortLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              f.name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  last?.text ?? 'Bắt đầu trò chuyện...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
                Text(
                  '📏 Cách $dist • ${f.moving ? '${f.speedKmh.round()} km/h' : f.placeName}',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => _activeFriendId = f.id),
          );
        },
      ),
    );
  }

  Widget _buildChatRoom(BuildContext context, FriendItem friend) {
    final theme = Theme.of(context);
    final msgs = c.messagesForFriend(friend.id);
    final dist =
        AppController.formatDistance(c.distanceMetersTo(friend.position));

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => setState(() => _activeFriendId = null),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: friend.color,
              child: Text(
                friend.shortLabel,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    friend.name,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Cách $dist • ${friend.placeName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tìm đường bằng Apple / Google Maps',
            icon: const Icon(Icons.directions),
            onPressed: () => ExternalMapsService.showNavigationChooser(
              context: context,
              controller: c,
              friend: friend,
              onChooseInAppRoutes: () =>
                  c.switchTab(0, focusFriendId: friend.id),
            ),
          ),
          IconButton(
            tooltip: 'Xem trên bản đồ',
            icon: const Icon(Icons.map_outlined),
            onPressed: () => c.switchTab(0, focusFriendId: friend.id),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: msgs.length,
              itemBuilder: (_, idx) {
                final m = msgs[idx];
                return Align(
                  alignment:
                      m.fromMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
                    constraints: const BoxConstraints(maxWidth: 280),
                    decoration: BoxDecoration(
                      color: m.fromMe
                          ? theme.colorScheme.primary
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.text,
                          style: TextStyle(
                            fontSize: 13,
                            color: m.fromMe
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        if (m.pinLocation != null) ...[
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () =>
                                c.switchTab(0, focusFriendId: friend.id),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.black.withAlpha(30),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('📍 '),
                                  Flexible(
                                    child: Text(
                                      m.pinName ?? 'Vị trí đã gửi',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: m.fromMe
                                            ? theme.colorScheme.onPrimary
                                            : theme.colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Quick chips
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                ActionChip(
                  label: const Text('📍 Gửi vị trí hiện tại',
                      style: TextStyle(fontSize: 12)),
                  onPressed: () {
                    c.sendChatMessage(
                      friendId: friend.id,
                      text: 'Mình đang ở ngay vị trí này 👇',
                      pinName:
                          '${c.myPosition.latitude.toStringAsFixed(4)}, ${c.myPosition.longitude.toStringAsFixed(4)}',
                      pinLocation: c.myPosition,
                    );
                  },
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: const Text('⚡ Đang tới!',
                      style: TextStyle(fontSize: 12)),
                  onPressed: () => c.sendChatMessage(
                    friendId: friend.id,
                    text: 'Đang chạy qua nè! 🏍️',
                  ),
                ),
              ],
            ),
          ),

          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      onSubmitted: (_) => _sendText(),
                      decoration: InputDecoration(
                        hintText: 'Nhập tin nhắn...',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _sendText,
                    child: const Text('Gửi'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
