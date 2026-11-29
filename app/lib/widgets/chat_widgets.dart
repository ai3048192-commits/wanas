import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'common.dart';

class MessageBubble extends StatelessWidget {
  final String body;
  final bool mine;
  final DateTime? time;
  final String? senderName;
  final String? senderAvatar;
  final String? senderColor;
  final bool isDoctor;
  final bool read;
  final VoidCallback? onAvatarTap;

  const MessageBubble({
    super.key,
    required this.body,
    required this.mine,
    this.time,
    this.senderName,
    this.senderAvatar,
    this.senderColor,
    this.isDoctor = false,
    this.read = false,
    this.onAvatarTap,
  });

  @override
  Widget build(BuildContext context) {
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .72),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: mine ? AppColors.primary : AppColors.card,
        borderRadius: BorderRadiusDirectional.only(
          topStart: const Radius.circular(20),
          topEnd: const Radius.circular(20),
          bottomStart: Radius.circular(mine ? 6 : 20),
          bottomEnd: Radius.circular(mine ? 20 : 6),
        ),
        boxShadow: [if (!mine) BoxShadow(color: AppColors.primary.withOpacity(.07), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (senderName != null && !mine)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                isDoctor ? '$senderName 🩺' : senderName!,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: hexColor(senderColor)),
              ),
            ),
          Text(body, style: TextStyle(fontSize: 15.5, height: 1.5, color: mine ? Colors.white : AppColors.text)),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(hhmm(time), style: TextStyle(fontSize: 11, color: mine ? Colors.white70 : AppColors.muted)),
              if (mine) ...[
                const SizedBox(width: 4),
                Icon(read ? Icons.done_all_rounded : Icons.done_rounded, size: 14, color: Colors.white70),
              ],
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      // في RTL: رسايلي على اليمين، رسايل الناس على الشمال وجنبها الأفاتار
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.start : MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          bubble,
          if (!mine && senderAvatar != null) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onAvatarTap,
              child: AvatarBubble(emoji: senderAvatar!, color: senderColor, size: 32),
            ),
          ],
        ],
      ),
    );
  }
}

class ChatInput extends StatefulWidget {
  final Future<bool> Function(String text) onSend;
  final List<String> suggestions;

  /// لو موجود، بيظهر زرار الميكروفون (رسالة صوتية بصوت متغير)
  final VoidCallback? onVoice;

  const ChatInput({super.key, required this.onSend, this.suggestions = const [], this.onVoice});

  @override
  State<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends State<ChatInput> {
  final _c = TextEditingController();
  bool _sending = false;

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _c.text).trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final ok = await widget.onSend(text);
    if (ok && preset == null) _c.clear();
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.card,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.suggestions.isNotEmpty)
              SizedBox(
                height: 46,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  itemCount: widget.suggestions.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ActionChip(
                    label: Text(widget.suggestions[i], style: const TextStyle(fontSize: 13)),
                    backgroundColor: AppColors.lavender,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    onPressed: () => _send(widget.suggestions[i]),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _c,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'اكتب اللي جواك…',
                        fillColor: AppColors.background,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  if (widget.onVoice != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'رسالة صوتية (صوتك هيتغير)',
                      onPressed: _sending ? null : widget.onVoice,
                      icon: const Icon(Icons.mic_none_rounded, color: AppColors.primary),
                    ),
                  ],
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: AppColors.primary, fixedSize: const Size(50, 50)),
                    onPressed: _sending ? null : () => _send(),
                    icon: _sending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.send_rounded, color: Colors.white, textDirection: TextDirection.rtl),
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
