import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/rules_sheet.dart';

/// "يومياتي": اللي بتكتبه هنا بيتحفظ على موبايلك بس — مبيتبعتش للسيرفر ولا حد يشوفه.
class JournalStore {
  static const _key = 'wanas_journal_v1';

  static Future<List<Map<String, dynamic>>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<Map<String, dynamic>> entries) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(entries));
  }

  static Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
  }
}

/// نفس فكرة الكشف اللي على السيرفر، بس على الموبايل (اليوميات مبتتبعتش)
bool mentionsSelfHarm(String text) {
  var s = text.toLowerCase();
  s = s.replaceAll(RegExp('[ً-ٰٟـ]'), '');
  s = s.replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ة', 'ه').replaceAll('ى', 'ي');
  s = s.replaceAllMapped(RegExp(r'(\p{L})\1+', unicode: true), (m) => m[1]!);
  const phrases = [
    'نتحر', 'انتحار', 'اموت نفسي', 'اقتل نفسي', 'عايز اموت', 'عاوز اموت', 'عايزه اموت', 'نفسي اموت',
    'مش عايز اعيش', 'مش عاوز اعيش', 'مش عايزه اعيش', 'الحياه ملهاش لازمه', 'حياتي ملهاش لازمه',
    'انهي حياتي', 'اخلص من نفسي', 'اجرح نفسي', 'بجرح نفسي', 'اذي نفسي', 'باذي نفسي', 'هيرتاحوا مني',
    'kill myself', 'want to die', 'suicide',
  ];
  return phrases.any(s.contains);
}

class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key});

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  List<Map<String, dynamic>>? _entries;

  static const _prompts = [
    'إيه أكتر حاجة شاغلة بالك النهارده؟',
    'حاجة صغيرة حلوة حصلت النهارده…',
    'لو هتقول لنفسك كلمة طيبة، هتقول إيه؟',
    'إيه اللي محتاجه دلوقتي؟',
    'مين الشخص اللي نفسك تكلمه؟ وليه؟',
  ];

  @override
  void initState() {
    super.initState();
    JournalStore.load().then((e) {
      if (mounted) setState(() => _entries = e.reversed.toList());
    });
  }

  Future<void> _persist() => JournalStore.save(_entries!.reversed.toList());

  Future<void> _edit([Map<String, dynamic>? entry]) async {
    final text = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => _EntryEditor(initial: entry?['text'] as String?, prompt: _prompts[DateTime.now().day % _prompts.length])),
    );
    if (text == null || !mounted) return;
    setState(() {
      if (entry != null) {
        if (text.trim().isEmpty) {
          _entries!.remove(entry);
        } else {
          entry['text'] = text;
          entry['edited_at'] = DateTime.now().toIso8601String();
        }
      } else if (text.trim().isNotEmpty) {
        _entries!.insert(0, {'id': DateTime.now().microsecondsSinceEpoch, 'text': text, 'at': DateTime.now().toIso8601String()});
      }
    });
    await _persist();
    if (mounted && mentionsSelfHarm(text)) {
      await showHelpSheet(context);
    }
  }

  Future<void> _delete(Map<String, dynamic> entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تمسح الصفحة دي؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('امسح', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _entries!.remove(entry));
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('يومياتي 📔')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _edit(),
        icon: const Icon(Icons.edit_rounded),
        label: const Text('اكتب', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: _entries == null
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
              children: [
                SoftCard(
                  color: AppColors.lavender,
                  child: Row(
                    children: [
                      const Text('🔒', style: TextStyle(fontSize: 22)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('اللي بتكتبه هنا ليك إنت بس. بيتحفظ على موبايلك ومبيتبعتش لأي حد — ولا حتى لينا.',
                            style: TextStyle(height: 1.6, fontSize: 14, color: AppColors.text)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_entries!.isEmpty)
                  const EmptyState(emoji: '📝', title: 'صفحة بيضا', subtitle: 'اكتب اللي جواك… مفيش صح وغلط هنا'),
                ..._entries!.map((e) {
                  final at = DateTime.tryParse('${e['at']}')?.toLocal();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SoftCard(
                      onTap: () => _edit(e),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(at == null ? '' : '${at.day}/${at.month}/${at.year} • ${hhmm(at)}',
                                    style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                              ),
                              InkWell(
                                onTap: () => _delete(e),
                                child: Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('${e['text']}', maxLines: 6, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, height: 1.7)),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}

class _EntryEditor extends StatefulWidget {
  final String? initial;
  final String prompt;
  const _EntryEditor({this.initial, required this.prompt});

  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor> {
  late final _c = TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.initial == null ? 'صفحة جديدة' : 'تعديل'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, _c.text), child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.w800))),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: TextField(
          controller: _c,
          autofocus: true,
          maxLines: null,
          expands: true,
          textAlignVertical: TextAlignVertical.top,
          style: const TextStyle(fontSize: 17, height: 1.8),
          decoration: InputDecoration(hintText: widget.prompt),
        ),
      ),
    );
  }
}
