import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../widgets/captcha_field.dart';
import '../../widgets/common.dart';

class CreateMeetupScreen extends StatefulWidget {
  const CreateMeetupScreen({super.key});

  @override
  State<CreateMeetupScreen> createState() => _CreateMeetupScreenState();
}

class _CreateMeetupScreenState extends State<CreateMeetupScreen> {
  final _title = TextEditingController();
  final _place = TextEditingController();
  final _city = TextEditingController();
  final _desc = TextEditingController();
  DateTime? _when;
  double _max = 6;
  bool _loading = false;
  final _captcha = CaptchaController();

  @override
  void dispose() {
    for (final c in [_title, _place, _city, _desc]) {
      c.dispose();
    }
    _captcha.dispose();
    super.dispose();
  }

  static const _ideas = ['☕ قعدة قهوة', '🚶 تمشية', '📚 مكتبة ومذاكرة', '🏋️ جيم', '🎬 سينما', '⚽ ماتش كورة'];

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 17, minute: 0));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _submit() async {
    if (_title.text.trim().length < 3 || _place.text.trim().isEmpty || _city.text.trim().isEmpty || _when == null) {
      return showMsg(context, 'كمّل العنوان والمكان والمدينة والميعاد');
    }
    if (!_captcha.ready) return showMsg(context, 'اكتب الحروف اللي في الصورة');
    setState(() => _loading = true);
    try {
      await Api.instance.post('/meetups', {
        'title': _title.text.trim(),
        'place': _place.text.trim(),
        'city': _city.text.trim(),
        'description': _desc.text.trim(),
        'meet_at': _when!.toUtc().toIso8601String(),
        'max_people': _max.round(),
        ..._captcha.fields,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      await _captcha.handleError(e);
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('خروجة جديدة')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _ideas
                .map((i) => ActionChip(
                      label: Text(i),
                      backgroundColor: AppColors.lavender,
                      side: BorderSide.none,
                      onPressed: () => setState(() => _title.text = i.substring(i.indexOf(' ') + 1)),
                    ))
                .toList(),
          ),
          const SizedBox(height: 16),
          TextField(controller: _title, decoration: const InputDecoration(hintText: 'هنعمل إيه؟')),
          const SizedBox(height: 12),
          TextField(controller: _place, decoration: const InputDecoration(hintText: 'المكان (كافيه، نادي، مول…)', prefixIcon: Icon(Icons.place_outlined))),
          const SizedBox(height: 12),
          TextField(controller: _city, decoration: const InputDecoration(hintText: 'المدينة', prefixIcon: Icon(Icons.location_city_outlined))),
          const SizedBox(height: 12),
          SoftCard(
            onTap: _pickDate,
            child: Row(
              children: [
                const Icon(Icons.event_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                Text(
                  _when == null ? 'اختار اليوم والساعة' : '${DateFormat('EEEE d MMMM', 'ar').format(_when!)} — ${hhmm(_when)}',
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('أقصى عدد: ${_max.round()} أشخاص', style: const TextStyle(fontWeight: FontWeight.w700)),
          Slider(
            value: _max,
            min: 2,
            max: 15,
            divisions: 13,
            activeColor: AppColors.primary,
            onChanged: (v) => setState(() => _max = v),
          ),
          TextField(
            controller: _desc,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'تفاصيل (اختياري) — من غير أرقام تليفون أو حسابات'),
          ),
          const SizedBox(height: 16),
          SoftCard(
            color: AppColors.peach.withOpacity(.3),
            child: const Text('🛡️ اختار مكان عام وزحمة، ومتديش حد عنوان بيتك.', style: TextStyle(height: 1.6)),
          ),
          const SizedBox(height: 16),
          CaptchaField(controller: _captcha),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _loading ? null : _submit,
            child: _loading
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('انشر الخروجة'),
          ),
        ],
      ),
    );
  }
}
