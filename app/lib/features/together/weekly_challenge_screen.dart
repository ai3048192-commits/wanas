import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../shared.dart';

/// التحدي الأسبوعي الجماعي: زي "صوّر حاجة حلوة شفتها النهارده"، والكل يشارك
class WeeklyChallengeScreen extends StatefulWidget {
  const WeeklyChallengeScreen({super.key});

  @override
  State<WeeklyChallengeScreen> createState() => _WeeklyChallengeScreenState();
}

class _WeeklyChallengeScreenState extends State<WeeklyChallengeScreen> {
  Map<String, dynamic>? _data;
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await Api.instance.get('/weekly') as Map);
      if (mounted) setState(() => _data = r);
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _post() async {
    final photosAllowed = asBool(_data?['photos_allowed']);
    final c = TextEditingController();
    XFile? photo;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(22, 20, 22, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${_data?['challenge']?['icon'] ?? ''} ${_data?['challenge']?['prompt'] ?? ''}',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(controller: c, minLines: 2, maxLines: 5, maxLength: 600, decoration: const InputDecoration(hintText: 'اكتب حاجة…')),
              if (photosAllowed) ...[
                if (photo != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('📷 ${photo!.name}', textAlign: TextAlign.center),
                  ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final p = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
                    if (p != null) set(() => photo = p);
                  },
                  icon: const Icon(Icons.photo_outlined),
                  label: Text(photo == null ? 'ضيف صورة' : 'غيّر الصورة'),
                ),
                const SizedBox(height: 6),
                Text('⚠️ متصورش وشك أو أي حاجة تبيّن مكانك. الصور بتتراجع قبل ما تظهر.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              ],
              const SizedBox(height: 12),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('شارك')),
            ],
          ),
        ),
      ),
    );
    if (ok != true || (c.text.trim().isEmpty && photo == null)) return;
    setState(() => _posting = true);
    try {
      final r = await uploadMultipart('/weekly/entries', {'body': c.text.trim()},
          fileField: photo == null ? null : 'photo', filePath: photo?.path);
      if (!mounted) return;
      showMsg(context, r['status'] == 'pending' ? 'اتبعتت 📸 هتظهر بعد مراجعة الصورة' : 'شاركت 🎉');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Future<void> _heart(Map e) async {
    try {
      final r = await Api.instance.post('/weekly/entries/${e['id']}/heart');
      setState(() {
        e['hearted'] = r['hearted'];
        e['hearts'] = r['hearts'];
      });
    } catch (err) {
      if (mounted) showMsg(context, err);
    }
  }

  Future<void> _menu(Map e) async {
    final mine = asBool(e['mine']);
    try {
      if (mine) {
        await Api.instance.delete('/weekly/entries/${e['id']}');
      } else {
        await Api.instance.post('/weekly/entries/${e['id']}/report');
        if (mounted) showMsg(context, 'شكراً 💜 هنراجعها');
      }
      _load();
    } catch (err) {
      if (mounted) showMsg(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _data?['challenge'] as Map?;
    final entries = (_data?['entries'] as List?) ?? const [];
    final ends = asDate(c?['ends_at']);
    final daysLeft = ends == null ? 0 : ends.difference(DateTime.now()).inDays + 1;
    return Scaffold(
      appBar: AppBar(title: const Text('تحدي الأسبوع')),
      floatingActionButton: c == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _posting ? null : _post,
              backgroundColor: AppColors.peach,
              foregroundColor: const Color(0xFF343044),
              icon: _posting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_a_photo_outlined),
              label: const Text('شارك', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
      body: _data == null
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
                children: [
                  if (c != null)
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFF3A995), Color(0xFFF7C6A8)]),
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${c['icon']}', style: const TextStyle(fontSize: 40)),
                        const SizedBox(height: 6),
                        Text('${c['prompt']}',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF343044), height: 1.4)),
                        const SizedBox(height: 6),
                        Text('فاضل $daysLeft يوم • ${entries.length} مشاركة',
                            style: const TextStyle(color: Color(0xFF343044), fontSize: 13.5)),
                      ]),
                    ),
                  const SizedBox(height: 14),
                  if (entries.isEmpty)
                    const EmptyState(emoji: '✨', title: 'كن أول واحد يشارك', subtitle: 'مشاركتك هتشجع غيرك'),
                  ...entries.map((raw) {
                    final e = raw as Map;
                    final pending = e['status'] == 'pending';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SoftCard(
                        color: AppColors.card,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            AvatarBubble(emoji: '${e['avatar']}', color: e['avatar_color'] as String?, size: 34),
                            const SizedBox(width: 8),
                            Expanded(child: Text('${e['nickname']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                            if (pending) Text('⏳ بتتراجع', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                            IconButton(
                              icon: Icon(asBool(e['mine']) ? Icons.delete_outline : Icons.flag_outlined, size: 20, color: AppColors.muted),
                              onPressed: () => _menu(e),
                            ),
                          ]),
                          if (asBool(e['has_photo'])) ...[
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(
                                apiUri('/weekly/entries/${e['id']}/photo').toString(),
                                headers: authHeaders(),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const SizedBox(height: 60, child: Center(child: Text('📷'))),
                              ),
                            ),
                          ],
                          if ('${e['body'] ?? ''}'.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text('${e['body']}', style: const TextStyle(fontSize: 15.5, height: 1.6)),
                          ],
                          Row(children: [
                            Text(timeAgo(asDate(e['created_at'])), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: pending ? null : () => _heart(e),
                              icon: Icon(asBool(e['hearted']) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                  color: AppColors.peach),
                              label: Text('${e['hearts']}'),
                            ),
                          ]),
                        ]),
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}
