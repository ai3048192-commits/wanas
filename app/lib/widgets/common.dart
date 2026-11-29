import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/logger.dart';
import '../core/theme.dart';

Color hexColor(String? hex, [Color fallback = AppColors.primary]) {
  if (hex == null || hex.length < 7) return fallback;
  return Color(int.tryParse('FF${hex.substring(1)}', radix: 16) ?? fallback.value);
}

/// 24) بيعرض رسالة لليوزر. أي exception مش متوقع بيتسجل وبتظهر رسالة عامة بدل تفاصيله.
void showMsg(BuildContext context, Object e) {
  final text = e is ApiException ? e.message : AppLogger.userMessage(e);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

String timeAgo(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'دلوقتي';
  if (diff.inMinutes < 60) return 'من ${diff.inMinutes} د';
  if (diff.inHours < 24) return 'من ${diff.inHours} س';
  if (diff.inDays < 7) return 'من ${diff.inDays} يوم';
  return '${d.day}/${d.month}';
}

String hhmm(DateTime? d) {
  if (d == null) return '';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'ص' : 'م'}';
}

class AvatarBubble extends StatelessWidget {
  final String emoji;
  final String? color;
  final double size;
  final bool online;

  const AvatarBubble({super.key, required this.emoji, this.color, this.size = 44, this.online = false});

  @override
  Widget build(BuildContext context) {
    final c = hexColor(color);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.withOpacity(.18),
            shape: BoxShape.circle,
            border: Border.all(color: c.withOpacity(.5), width: 1.5),
          ),
          child: Text(emoji, style: TextStyle(fontSize: size * .48)),
        ),
        if (online)
          Positioned(
            bottom: 0,
            left: 0,
            child: Container(
              width: size * .28,
              height: size * .28,
              decoration: BoxDecoration(
                color: const Color(0xFF5CC28A),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.card, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;

  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? AppColors.card,
      borderRadius: BorderRadius.circular(22),
      shadowColor: AppColors.primary.withOpacity(.15),
      elevation: color == null ? 1.5 : 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String emoji;
  final String title;
  final String? subtitle;
  final Widget? action;

  const EmptyState({super.key, required this.emoji, required this.title, this.subtitle, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 56)),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.6)),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: AppColors.primary));
}

class ErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const ErrorView({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => EmptyState(
        emoji: '😕',
        title: error is ApiException ? (error as ApiException).message : 'حصلت مشكلة',
        action: SizedBox(width: 180, child: OutlinedButton(onPressed: onRetry, child: const Text('جرب تاني'))),
      );
}
