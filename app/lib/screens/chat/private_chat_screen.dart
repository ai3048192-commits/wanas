import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/chat_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';
import '../../widgets/voice_widgets.dart';

class PrivateChatScreen extends StatefulWidget {
  final int conversationId;
  final bool justMatched;
  const PrivateChatScreen({super.key, required this.conversationId, this.justMatched = false});

  @override
  State<PrivateChatScreen> createState() => _PrivateChatScreenState();
}

class _PrivateChatScreenState extends State<PrivateChatScreen> {
  Map<String, dynamic>? _info;
  final List<Map<String, dynamic>> _messages = [];
  final _scroll = ScrollController();
  Timer? _timer;
  bool _busy = false;
  bool _loaded = false;

  static const _iceBreakers = [
    'أهلاً 👋 عامل إيه النهارده؟',
    'إيه أكتر حاجة مضايقاك اليومين دول؟',
    'بتعمل إيه لما تحس إنك لوحدك؟',
    'أنا هنا لو حابب تحكي 🤍',
  ];

  @override
  void initState() {
    super.initState();
    _loadInfo();
    _fetch();
    _timer = Timer.periodic(AppConfig.pollInterval, (_) => _fetch());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadInfo() async {
    try {
      final r = await Api.instance.get('/conversations/${widget.conversationId}');
      if (mounted) setState(() => _info = Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _fetch() async {
    if (_busy) return;
    _busy = true;
    try {
      final after = _messages.isEmpty ? 0 : asInt(_messages.last['id']);
      final rows = (await Api.instance.get('/conversations/${widget.conversationId}/messages', {'after': after})) as List;
      if (!mounted) return;
      if (rows.isNotEmpty || !_loaded) {
        setState(() {
          _messages.addAll(rows.map((e) => Map<String, dynamic>.from(e as Map)));
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted && !_loaded) setState(() => _loaded = true);
    } finally {
      _busy = false;
    }
  }

  Future<bool> _send(String text) async {
    try {
      final res = await Api.instance.post('/conversations/${widget.conversationId}/messages', {'body': text});
      await _fetch();
      if (_scroll.hasClients) _scroll.jumpTo(0);
      // الكلام فيه حاجة عن إيذاء النفس → نظهر أرقام المساعدة على طول
      if (res is Map && asBool(res['crisis']) && mounted) showHelpSheet(context);
      return true;
    } catch (e) {
      if (mounted) showMsg(context, e);
      return false;
    }
  }

  Future<void> _voice() async {
    final sent = await showVoiceRecorder(context, widget.conversationId);
    if (sent) {
      await _fetch();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  Future<void> _thank() async {
    try {
      await Api.instance.post('/conversations/${widget.conversationId}/thanks');
      await _loadInfo();
      if (mounted) showMsg(context, 'وصلته 💜 كلمة شكر صغيرة بتفرق كتير');
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Session.instance.userId;
    final other = _info?['other'] as Map?;
    final shared = (_info?['shared_reasons'] as List?) ?? const [];
    final isDoctor = asBool(_info?['is_doctor']);
    final reversed = _messages.reversed.toList();
    final otherId = other == null ? 0 : asInt(other['id']);
    final theirCount = _messages.where((m) => asInt(m['sender_id']) == otherId).length;
    final canThank = other != null && !asBool(_info?['i_thanked']) && theirCount >= 3;
    final badge = other?['badge'] as String?;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: other == null
            ? const SizedBox()
            : Row(
                children: [
                  AvatarBubble(emoji: '${other['avatar']}', color: other['avatar_color'] as String?, size: 40, online: asBool(other['online'])),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${other['nickname']}${other['role'] == 'doctor' ? ' 🩺' : ''}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text(
                            [asBool(other['online']) ? 'متصل دلوقتي' : 'مش متصل', if (badge != null) badge].join(' • '),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
        actions: [
          if (canThank)
            IconButton(
              tooltip: 'شكراً إنك سمعتني',
              icon: const Text('💜', style: TextStyle(fontSize: 18)),
              onPressed: _thank,
            ),
          IconButton(icon: const Text('🆘', style: TextStyle(fontSize: 18)), onPressed: () => showHelpSheet(context)),
          if (other != null && other['role'] != 'doctor')
            IconButton(
              icon: const Icon(Icons.more_vert_rounded),
              onPressed: () async {
                final blocked = await showUserActions(context,
                    userId: asInt(other['id']),
                    nickname: '${other['nickname']}',
                    context0: _messages.reversed.take(10).map((m) => m['body']).join('\n'));
                if (blocked && mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: Column(
        children: [
          if (shared.isNotEmpty || isDoctor || widget.justMatched)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.lavender, borderRadius: BorderRadius.circular(16)),
              child: Text(
                isDoctor
                    ? '🩺 المحادثة دي مع متخصص. كلامك سري ومحدش هيشوفه غيركم.'
                    : shared.isNotEmpty
                        ? '🤝 انتوا الاتنين: ${shared.map((r) => '${r['icon']} ${r['title_ar']}').join(' • ')}'
                        : '✨ لقينالك حد! خليكم لطاف مع بعض.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, height: 1.5),
              ),
            ),
          Expanded(
            child: !_loaded
                ? const LoadingView()
                : _messages.isEmpty
                    ? const EmptyState(
                        emoji: '👋',
                        title: 'ابدأ الكلام',
                        subtitle: 'متقلقش، محدش يعرف إنت مين. ابدأ بحاجة بسيطة.',
                      )
                    : ListView.builder(
                        controller: _scroll,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        itemCount: reversed.length,
                        itemBuilder: (_, i) {
                          final m = reversed[i];
                          final mine = asInt(m['sender_id']) == me;
                          if (m['kind'] == 'voice') {
                            return VoiceBubble(
                              messageId: asInt(m['id']),
                              duration: asInt(m['duration']),
                              mine: mine,
                              time: asDate(m['created_at']),
                              read: m['read_at'] != null,
                            );
                          }
                          return MessageBubble(
                            body: '${m['body']}',
                            mine: mine,
                            time: asDate(m['created_at']),
                            read: m['read_at'] != null,
                          );
                        },
                      ),
          ),
          if (canThank && theirCount == 3)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: ActionChip(
                avatar: const Text('💜'),
                label: const Text('قول شكراً إنك سمعتني'),
                backgroundColor: AppColors.lavender,
                side: BorderSide.none,
                onPressed: _thank,
              ),
            ),
          ChatInput(
            onSend: _send,
            onVoice: asBool(_info?['can_voice']) ? _voice : null,
            suggestions: _messages.isEmpty && !isDoctor ? _iceBreakers : const [],
          ),
        ],
      ),
    );
  }
}
