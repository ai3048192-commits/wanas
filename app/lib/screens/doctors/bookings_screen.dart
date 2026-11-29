import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../chat/private_chat_screen.dart';

const _weekdays = ['الاتنين', 'التلات', 'الأربع', 'الخميس', 'الجمعة', 'السبت', 'الحد'];

String slotLabel(DateTime? d) => d == null ? '' : '${_weekdays[d.weekday - 1]} ${d.day}/${d.month} • ${hhmm(d)}';

const bookingStatus = {
  'awaiting_payment': ('💳 مستني الدفع', AppColors.peach),
  'confirmed': ('✅ متأكد', AppColors.green),
  'cancelled': ('ملغي', Colors.grey),
  'done': ('خلصت', Colors.grey),
};

/// شيت حجز جلسة مع دكتور
Future<void> showBookingSheet(BuildContext context, Map doctor) async {
  final booked = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _BookingSheet(doctor: doctor),
  );
  if (booked == true && context.mounted) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen()));
  }
}

class _BookingSheet extends StatefulWidget {
  final Map doctor;
  const _BookingSheet({required this.doctor});

  @override
  State<_BookingSheet> createState() => _BookingSheetState();
}

class _BookingSheetState extends State<_BookingSheet> {
  List<dynamic>? _slots;
  int? _selected;
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Api.instance.get('/doctors/${widget.doctor['user_id']}/slots').then((r) {
      if (mounted) setState(() => _slots = r as List);
    }).catchError((e) {
      if (mounted) {
        setState(() => _slots = []);
        showMsg(context, e);
      }
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _book() async {
    if (_selected == null) return;
    setState(() => _busy = true);
    try {
      final r = await Api.instance.post('/slots/$_selected/book', {'note': _note.text.trim()});
      if (!mounted) return;
      final instructions = r['payment_instructions'] as String?;
      if (instructions != null) {
        await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('الحجز مستني الدفع 💳'),
            content: Text('$instructions\n\nبعد ما تحوّل، افتح "مواعيدي" واكتب رقم العملية.', style: const TextStyle(height: 1.7)),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
          ),
        );
      } else {
        showMsg(context, 'اتحجزت ✅ هنفكرك قبل الجلسة');
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.doctor;
    final price = asInt(d['session_price']);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('احجز مع ${d['full_name']}', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 4),
            Text('${asInt(d['session_minutes'])} دقيقة • ${price > 0 ? '$price جنيه' : 'مجاناً'} • الجلسة بتكون شات في ونس',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 16),
            if (_slots == null)
              const Padding(padding: EdgeInsets.all(24), child: LoadingView())
            else if (_slots!.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text('مفيش مواعيد فاضية دلوقتي. جرب بعدين أو ابدأ محادثة عادية مع الدكتور.',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.6)),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _slots!.map((s) {
                      final id = asInt(s['id']);
                      final sel = id == _selected;
                      return ChoiceChip(
                        selected: sel,
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(color: sel ? Colors.white : AppColors.text, fontWeight: FontWeight.w600),
                        label: Text(slotLabel(asDate(s['starts_at']))),
                        onSelected: (_) => setState(() => _selected = id),
                      );
                    }).toList(),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(hintText: 'حابب تقول للدكتور حاجة قبل الجلسة؟ (اختياري)'),
            ),
            ElevatedButton(
              onPressed: _busy || _selected == null ? null : _book,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(price > 0 ? 'احجز ($price جنيه)' : 'احجز'),
            ),
          ],
        ),
      ),
    );
  }
}

/// "مواعيدي": جلسات المستخدم (ولو دكتور، الجلسات اللي معاه كمان)
class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  List<dynamic>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = (await Api.instance.get('/bookings')) as List;
      if (mounted) setState(() {
        _items = r;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _cancel(Map b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تلغي الجلسة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('الغي', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await Api.instance.post('/bookings/${b['id']}/cancel');
      if (mounted) showMsg(context, (r['refund_note'] as String?) ?? 'اتلغت');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _pay(Map b) async {
    final c = TextEditingController();
    final ref = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رقم عملية التحويل'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'مثلاً: آخر 4 أرقام أو رقم العملية')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('الغي')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('ابعت')),
        ],
      ),
    );
    c.dispose();
    if (ref == null || ref.isEmpty) return;
    try {
      await Api.instance.post('/bookings/${b['id']}/payment', {'payment_ref': ref});
      if (mounted) showMsg(context, 'وصلنا 💜 هنأكد الحجز أول ما نراجع التحويل');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مواعيدي 📅')),
      body: Builder(builder: (_) {
        if (_error != null) return ErrorView(error: _error!, onRetry: _load);
        if (_items == null) return const LoadingView();
        if (_items!.isEmpty) {
          return const EmptyState(emoji: '📅', title: 'مفيش جلسات', subtitle: 'تقدر تحجز جلسة مع دكتور من "دكتور نفسي"');
        }
        return RefreshIndicator(
          onRefresh: _load,
          child: ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: _items!.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) {
              final b = _items![i] as Map;
              final asDoctor = asBool(b['as_doctor']);
              final at = asDate(b['starts_at']);
              final status = '${b['status']}';
              final st = bookingStatus[status] ?? ('', Colors.grey);
              final upcoming = at != null && at.isAfter(DateTime.now());
              final active = status == 'confirmed' || status == 'awaiting_payment';
              return SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(slotLabel(at), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(color: st.$2.withOpacity(.25), borderRadius: BorderRadius.circular(10)),
                          child: Text(st.$1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.text)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      asDoctor
                          ? 'مع ${b['patient_avatar']} ${b['patient_nickname']}'
                          : 'مع ${b['doctor_name']} • ${b['specialty']}',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    if (asInt(b['price']) > 0)
                      Text('${b['price']} جنيه${'${b['payment_ref'] ?? ''}'.isNotEmpty ? ' • رقم العملية: ${b['payment_ref']}' : ''}',
                          style: TextStyle(color: AppColors.muted, fontSize: 13)),
                    if (asDoctor && '${b['note'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('📝 ${b['note']}', style: const TextStyle(height: 1.6)),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (b['conversation_id'] != null && status != 'cancelled')
                          FilledButton.tonalIcon(
                            onPressed: () => Navigator.push(context,
                                MaterialPageRoute(builder: (_) => PrivateChatScreen(conversationId: asInt(b['conversation_id'])))),
                            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                            label: const Text('المحادثة'),
                          ),
                        if (!asDoctor && status == 'awaiting_payment')
                          FilledButton.icon(
                            onPressed: () => _pay(b),
                            icon: const Icon(Icons.payments_outlined, size: 18),
                            label: Text('${b['payment_ref'] ?? ''}'.isEmpty ? 'دفعت' : 'غيّر رقم العملية'),
                          ),
                        if (active && upcoming)
                          TextButton(onPressed: () => _cancel(b), child: const Text('الغي', style: TextStyle(color: Colors.redAccent))),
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

/// أدوات الدكتور: مواعيده، السعر، ومتاح ولا لأ
class DoctorToolsScreen extends StatefulWidget {
  const DoctorToolsScreen({super.key});

  @override
  State<DoctorToolsScreen> createState() => _DoctorToolsScreenState();
}

class _DoctorToolsScreenState extends State<DoctorToolsScreen> {
  Map<String, dynamic>? _profile;
  List<dynamic>? _slots;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([Api.instance.get('/doctor/profile'), Api.instance.get('/doctor/slots')]);
      if (mounted) setState(() {
        _profile = Map<String, dynamic>.from(r[0] as Map);
        _slots = r[1] as List;
      });
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _update(Map<String, dynamic> changes) async {
    try {
      await Api.instance.put('/doctor/profile', changes);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _addSlot() async {
    final now = DateTime.now();
    final date = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 60)), initialDate: now);
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 18, minute: 0));
    if (time == null || !mounted) return;
    var weeks = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('تكرر الميعاد؟'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('نفس اليوم والساعة لمدة $weeks ${weeks == 1 ? 'أسبوع' : 'أسابيع'}'),
              Slider(value: weeks.toDouble(), min: 1, max: 8, divisions: 7, onChanged: (v) => setD(() => weeks = v.round())),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('الغي')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ضيف')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    try {
      final r = await Api.instance.post('/doctor/slots', {'starts_at': start.toUtc().toIso8601String(), 'repeat_weeks': weeks});
      if (mounted) showMsg(context, 'اتضاف ${r['added']} ميعاد ✅');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
  }

  Future<void> _editPrice() async {
    final c = TextEditingController(text: '${_profile?['session_price'] ?? 0}');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('سعر الجلسة (جنيه)'),
        content: TextField(controller: c, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: '0 = مجاني')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('الغي')),
          TextButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.trim()) ?? 0), child: const Text('حفظ')),
        ],
      ),
    );
    c.dispose();
    if (v != null) _update({'session_price': v});
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    return Scaffold(
      appBar: AppBar(title: const Text('مواعيدي كدكتور 🩺')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: _addSlot,
        icon: const Icon(Icons.add_rounded),
        label: const Text('ميعاد جديد'),
      ),
      body: p == null
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                children: [
                  SoftCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        SwitchListTile(
                          value: asBool(p['available']),
                          activeColor: AppColors.primary,
                          title: const Text('متاح للمحادثات', style: TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('لو قفلته، محدش يقدر يبدأ محادثة جديدة معاك'),
                          onChanged: (v) => _update({'available': v}),
                        ),
                        ListTile(
                          leading: const Icon(Icons.payments_outlined),
                          title: const Text('سعر الجلسة'),
                          trailing: Text(asInt(p['session_price']) > 0 ? '${p['session_price']} جنيه' : 'مجاني',
                              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
                          onTap: _editPrice,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_note_rounded),
                    title: const Text('كل الحجوزات', style: TextStyle(fontWeight: FontWeight.w700)),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyBookingsScreen())),
                  ),
                  const SizedBox(height: 6),
                  Text('المواعيد الجاية', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: AppColors.text)),
                  const SizedBox(height: 10),
                  if ((_slots ?? []).isEmpty)
                    Text('مفيش مواعيد. دوس "ميعاد جديد" عشان الناس تقدر تحجز.', style: TextStyle(color: AppColors.muted)),
                  ...(_slots ?? []).map((s) {
                    final booked = s['booking_id'] != null;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SoftCard(
                        color: booked ? AppColors.lavender : null,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(slotLabel(asDate(s['starts_at'])), style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text(booked ? 'محجوز • ${s['patient_nickname']} • ${bookingStatus[s['status']]?.$1 ?? ''}' : 'فاضي',
                                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                                ],
                              ),
                            ),
                            if (!booked)
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                onPressed: () async {
                                  try {
                                    await Api.instance.delete('/doctor/slots/${s['id']}');
                                    _load();
                                  } catch (e) {
                                    if (mounted) showMsg(context, e);
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}

