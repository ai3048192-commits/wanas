import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../shared.dart';

/// مشاركة المقولات كصور: تصميم حلو عليه لوجو ونس، للستوري والواتساب
Future<void> showShareCard(BuildContext context, {required String text, String? footer}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _ShareSheet(text: text, footer: footer),
  );
}

class _ShareSheet extends StatefulWidget {
  final String text;
  final String? footer;
  const _ShareSheet({required this.text, this.footer});

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _key = GlobalKey();
  int _style = 0;
  bool _busy = false;

  static const _styles = [
    [Color(0xFF6556A8), Color(0xFF8574C9)],
    [Color(0xFFF3A995), Color(0xFFF7C6A8)],
    [Color(0xFF2B2550), Color(0xFF4A3F8C)],
    [Color(0xFFA9C7B5), Color(0xFFDCEBE2)],
  ];

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final boundary = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/wanas_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)], text: 'من ونس 💜 $inviteUrl');
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('مقدرناش نعمل الصورة، جرب تاني')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = _styles[_style];
    final dark = _style == 0 || _style == 2;
    final fg = dark ? Colors.white : const Color(0xFF343044);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          RepaintBoundary(
            key: _key,
            child: AspectRatio(
              aspectRatio: 4 / 5,
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors, begin: Alignment.topRight, end: Alignment.bottomLeft),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(children: [
                  Text('❝', style: TextStyle(fontSize: 54, color: fg.withOpacity(.6), height: 1)),
                  Expanded(
                    child: Center(
                      child: Text(widget.text,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: fg, fontSize: 23, height: 1.7, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  if (widget.footer != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(widget.footer!, style: TextStyle(color: fg.withOpacity(.8), fontSize: 13)),
                    ),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Image.asset('assets/images/logo_symbol.png', width: 30),
                    const SizedBox(width: 8),
                    Text('ونس • WANAS', style: TextStyle(color: fg, fontWeight: FontWeight.w800, letterSpacing: 1)),
                  ]),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              _styles.length,
              (i) => GestureDetector(
                onTap: () => setState(() => _style = i),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: _styles[i]),
                    border: Border.all(color: i == _style ? AppColors.text : Colors.transparent, width: 2.5),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _busy ? null : _share,
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text('شارك على الستوري أو واتساب'),
          ),
        ]),
      ),
    );
  }
}

/// "ادعي صاحبك" من غير ما تكشف هويتك
Future<void> inviteFriend(BuildContext context) async {
  const messages = [
    'لقيت تطبيق اسمه ونس، بيجمع ناس حاسة بالوحدة من غير ما حد يعرف التاني. افتكرتك وحبيت أبعتهولك 💜',
    'لو حسيت إنك لوحدك في يوم، في مكان اسمه ونس فيه ناس هتسمعك. جربه 💜',
    'مش لازم تحكي لحد تعرفه… ونس مكان آمن تتكلم فيه من غير اسمك 💜',
  ];
  final pick = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('ادعي حد شايفه وحيد 💌', textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('الرسالة مفيهاش اسمك المستعار ولا أي حاجة عن حسابك. اختار رسالة:',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 12),
          ...messages.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.pop(ctx, m),
                    child: Padding(padding: const EdgeInsets.all(14), child: Text(m, style: const TextStyle(height: 1.6))),
                  ),
                ),
              )),
        ]),
      ),
    ),
  );
  if (pick != null) await Share.share('$pick\n$inviteUrl');
}
