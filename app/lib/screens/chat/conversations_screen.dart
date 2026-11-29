import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'match_screen.dart';
import 'private_chat_screen.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  List<dynamic>? _items;
  Object? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = (await Api.instance.get('/conversations')) as List;
      if (mounted) setState(() {
        _items = r;
        _error = null;
      });
    } catch (e) {
      if (mounted && _items == null) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('رسايلي')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.peach,
        foregroundColor: AppColors.ink,
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MatchScreen())).then((_) => _load()),
        icon: const Icon(Icons.favorite_rounded),
        label: const Text('حد جديد يونسني', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Builder(builder: (context) {
        if (_error != null) return ErrorView(error: _error!, onRetry: _load);
        if (_items == null) return const LoadingView();
        if (_items!.isEmpty) {
          return const EmptyState(
            emoji: '💌',
            title: 'لسه مفيش محادثات',
            subtitle: 'دوس على "حد جديد يونسني" وهنوصلك بحد حاسس زيك',
          );
        }
        return RefreshIndicator(
          onRefresh: _load,
          color: AppColors.primary,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            itemCount: _items!.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final c = _items![i];
              final unread = asInt(c['unread']);
              final isDoc = asBool(c['is_doctor']);
              return SoftCard(
                padding: const EdgeInsets.all(14),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PrivateChatScreen(conversationId: asInt(c['id']))),
                ).then((_) => _load()),
                child: Row(
                  children: [
                    AvatarBubble(
                      emoji: '${c['other_avatar']}',
                      color: c['other_color'] as String?,
                      size: 50,
                      online: asBool(c['other_online']),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text('${c['other_nickname']}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                              ),
                              if (isDoc) const Text(' 🩺'),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            (c['last_body'] as String?) ?? 'قول أهلاً 👋',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unread > 0 ? AppColors.text : AppColors.muted,
                              fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(timeAgo(asDate(c['last_at'])), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        const SizedBox(height: 6),
                        if (unread > 0)
                          CircleAvatar(
                            radius: 11,
                            backgroundColor: AppColors.primary,
                            child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 11.5)),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        );
      }),
    );
  }
}
