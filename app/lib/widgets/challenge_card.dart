import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/theme.dart';
import 'common.dart';

/// تحدي النهارده الصغير ("كلّم حد النهارده"، "اتمشى 10 دقايق"...) + عداد الأيام ورا بعض
class ChallengeCard extends StatefulWidget {
  const ChallengeCard({super.key});

  @override
  State<ChallengeCard> createState() => ChallengeCardState();
}

class ChallengeCardState extends State<ChallengeCard> {
  Map<String, dynamic>? _data;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final r = await Api.instance.get('/challenges/today');
      if (mounted) setState(() => _data = Map<String, dynamic>.from(r as Map));
    } catch (_) {}
  }

  Future<void> _done() async {
    setState(() => _busy = true);
    try {
      await Api.instance.post('/challenges/today/done');
      await reload();
      if (mounted) showMsg(context, 'برافو عليك 🎉 خطوة صغيرة بتفرق');
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _data?['challenge'] as Map?;
    if (c == null) return const SizedBox.shrink();
    final done = asBool(_data!['done']);
    final streak = asInt(_data!['streak']);

    return SoftCard(
      color: done ? AppColors.green.withOpacity(AppColors.dark ? .25 : .45) : null,
      child: Row(
        children: [
          Text('${c['icon']}', style: const TextStyle(fontSize: 34)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(done ? 'عملت تحدي النهارده ✅' : '🎯 تحدي النهارده',
                    style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text('${c['body']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.5)),
                if (streak > 1) ...[
                  const SizedBox(height: 4),
                  Text('🔥 $streak أيام ورا بعض', style: const TextStyle(fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!done)
            IconButton.filled(
              tooltip: 'عملته',
              style: IconButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: _busy ? null : _done,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded, color: Colors.white),
            ),
        ],
      ),
    );
  }
}
