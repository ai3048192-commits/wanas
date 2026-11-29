import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';

class RoomChatScreen extends StatefulWidget {
  final int roomId;
  final String title;
  const RoomChatScreen({super.key, required this.roomId, required this.title});

  @override
  State<RoomChatScreen> createState() => _RoomChatScreenState();
}

class _RoomChatScreenState extends State<RoomChatScreen> {
  final List<Map<String, dynamic>> _messages = [];
  final _scroll = ScrollController();
  Timer? _timer;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _fetch();
    _timer = Timer.periodic(AppConfig.pollInterval, (_) => _fetch());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  int get _lastId => _messages.isEmpty ? 0 : asInt(_messages.last['id']);

  Future<void> _fetch() async {
    if (_busy) return;
    _busy = true;
    try {
      final rows = (await Api.instance.get('/rooms/${widget.roomId}/messages', {'after': _lastId})) as List;
      if (!mounted) return;
      if (rows.isNotEmpty || _loading) {
        setState(() {
          _messages.addAll(rows.map((e) => Map<String, dynamic>.from(e as Map)));
          _loading = false;
        });
        _scrollDown();
      }
    } catch (e) {
      if (mounted && _loading) {
        setState(() => _loading = false);
        showMsg(context, e);
      }
    } finally {
      _busy = false;
    }
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<bool> _send(String text) async {
    try {
      final res = await Api.instance.post('/rooms/${widget.roomId}/messages', {'body': text});
      await _fetch();
      // الكلام فيه حاجة عن إيذاء النفس → نظهر أرقام المساعدة على طول
      if (res is Map && asBool(res['crisis']) && mounted) showHelpSheet(context);
      return true;
    } catch (e) {
      if (mounted) showMsg(context, e);
      return false;
    }
  }

  /// أدوات المشرف: مسح رسالة أو كتم صاحبها 24 ساعة
  Future<void> _modActions(Map<String, dynamic> m) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text('🛡️ أدوات المشرف • ${m['nickname']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
              title: const Text('امسح الرسالة دي'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
            ListTile(
              leading: const Icon(Icons.volume_off_outlined, color: AppColors.peach),
              title: const Text('اكتمه 24 ساعة'),
              onTap: () => Navigator.pop(ctx, 'mute'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null) return;
    try {
      if (action == 'delete') {
        await Api.instance.delete('/rooms/${widget.roomId}/messages/${m['id']}');
        if (mounted) setState(() => _messages.removeWhere((x) => x['id'] == m['id']));
      } else {
        await Api.instance.post('/mod/users/${m['user_id']}/mute', {'hours': 24});
      }
      if (mounted) showMsg(context, 'تم ✅');
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Session.instance.userId;
    final staff = Session.instance.isStaff;
    final reversed = _messages.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(icon: const Text('🆘', style: TextStyle(fontSize: 18)), onPressed: () => showHelpSheet(context)),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: AppColors.lavender,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: const Text('🎭 محدش يعرف حد هنا. احكي براحتك واحترم الكل.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 13)),
          ),
          Expanded(
            child: _loading
                ? const LoadingView()
                : _messages.isEmpty
                    ? const EmptyState(emoji: '🌱', title: 'لسه محدش اتكلم هنا', subtitle: 'ابدأ إنت… يمكن كلمتك تفرق مع حد')
                    : ListView.builder(
                        controller: _scroll,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        itemCount: reversed.length,
                        itemBuilder: (_, i) {
                          final m = reversed[i];
                          final uid = asInt(m['user_id']);
                          final badge = (m['badge'] as String?)?.split(' ').first;
                          final mod = m['role'] == 'moderator' || m['role'] == 'admin';
                          final bubble = MessageBubble(
                            body: '${m['body']}',
                            mine: uid == me,
                            time: asDate(m['created_at']),
                            senderName: '${m['nickname']}${mod ? ' 🛡️' : ''}${badge != null ? ' $badge' : ''}',
                            senderAvatar: '${m['avatar']}',
                            senderColor: m['avatar_color'] as String?,
                            isDoctor: m['role'] == 'doctor',
                            onAvatarTap: uid == me
                                ? null
                                : () async {
                                    final blocked = await showUserActions(context,
                                        userId: uid, nickname: '${m['nickname']}', context0: '${m['body']}');
                                    if (blocked && mounted) {
                                      setState(() => _messages.removeWhere((x) => asInt(x['user_id']) == uid));
                                    }
                                  },
                          );
                          if (!staff || uid == me) return bubble;
                          return GestureDetector(onLongPress: () => _modActions(m), child: bubble);
                        },
                      ),
          ),
          ChatInput(onSend: _send),
        ],
      ),
    );
  }
}
