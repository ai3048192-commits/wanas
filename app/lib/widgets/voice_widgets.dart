import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/api.dart';
import '../core/theme.dart';
import 'common.dart';

/// شيت تسجيل رسالة صوتية. بيرجع true لو اتبعتت.
/// الصوت بيتغير على السيرفر (طبقة أتخن/أرفع) قبل ما يتحفظ، والتسجيل الأصلي بيتمسح.
Future<bool> showVoiceRecorder(BuildContext context, int conversationId) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _RecorderSheet(conversationId: conversationId),
  );
  return sent == true;
}

class _RecorderSheet extends StatefulWidget {
  final int conversationId;
  const _RecorderSheet({required this.conversationId});

  @override
  State<_RecorderSheet> createState() => _RecorderSheetState();
}

class _RecorderSheetState extends State<_RecorderSheet> {
  static const maxSeconds = 60;
  final _rec = AudioRecorder();
  Timer? _timer;
  int _seconds = 0;
  bool _recording = false;
  bool _sending = false;
  String? _path;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _rec.dispose();
    if (_path != null) File(_path!).delete().catchError((_) => File(_path!));
    super.dispose();
  }

  Future<void> _start() async {
    if (!await _rec.hasPermission()) {
      if (mounted) {
        showMsg(context, 'محتاجين إذن الميكروفون عشان تسجل');
        Navigator.pop(context, false);
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    _path = '${dir.path}/wanas_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1), path: _path!);
    if (!mounted) return;
    setState(() => _recording = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _seconds++);
      if (_seconds >= maxSeconds) _stopAndSend();
    });
  }

  Future<void> _cancel() async {
    _timer?.cancel();
    if (_recording) await _rec.stop();
    if (mounted) Navigator.pop(context, false);
  }

  Future<void> _stopAndSend() async {
    if (_sending) return;
    _timer?.cancel();
    setState(() => _sending = true);
    final path = await _rec.stop();
    _recording = false;
    if (path == null || _seconds < 1) {
      if (mounted) {
        showMsg(context, 'التسجيل قصير أوي');
        Navigator.pop(context, false);
      }
      return;
    }
    try {
      final bytes = await File(path).readAsBytes();
      await Api.instance.post('/conversations/${widget.conversationId}/voice', {
        'audio': base64Encode(bytes),
        'duration': _seconds.clamp(1, maxSeconds),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        showMsg(context, e);
        Navigator.pop(context, false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mm = (_seconds ~/ 60).toString();
    final ss = (_seconds % 60).toString().padLeft(2, '0');
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.mic_rounded, size: 52, color: _recording ? Colors.redAccent : AppColors.muted),
            const SizedBox(height: 8),
            Text('$mm:$ss', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 6),
            Text('🎭 صوتك هيتغير قبل ما يوصل، عشان محدش يعرفه.\nبرضه متقولش اسمك أو رقمك أو مكانك.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, height: 1.6, fontSize: 13.5)),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: _sending ? null : _cancel, child: const Text('الغي'))),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _sending || !_recording ? null : _stopAndSend,
                    child: _sending
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : const Text('ابعت 🎤'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// فقاعة رسالة صوتية: بتحمّل الملف (بالتوكن) أول ما تدوس تشغيل
class VoiceBubble extends StatefulWidget {
  final int messageId;
  final int duration;
  final bool mine;
  final DateTime? time;
  final bool read;

  const VoiceBubble({super.key, required this.messageId, required this.duration, required this.mine, this.time, this.read = false});

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  AudioPlayer? _player;
  bool _loading = false;
  bool _playing = false;
  Duration _pos = Duration.zero;
  final _subs = <StreamSubscription>[];

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_player != null) {
      if (_playing) {
        await _player!.pause();
      } else {
        if (_player!.processingState == ProcessingState.completed) await _player!.seek(Duration.zero);
        _player!.play();
      }
      return;
    }
    setState(() => _loading = true);
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/wanas_msg_${widget.messageId}.m4a');
      if (!await file.exists()) {
        await file.writeAsBytes(await Api.instance.getBytes('/messages/${widget.messageId}/voice'));
      }
      final p = AudioPlayer();
      await p.setFilePath(file.path);
      _subs.add(p.playerStateStream.listen((s) {
        if (!mounted) return;
        setState(() => _playing = s.playing && s.processingState != ProcessingState.completed);
      }));
      _subs.add(p.positionStream.listen((d) {
        if (mounted) setState(() => _pos = d);
      }));
      _player = p;
      p.play();
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.mine ? Colors.white : AppColors.text;
    final total = widget.duration <= 0 ? 1 : widget.duration;
    final progress = (_pos.inMilliseconds / (total * 1000)).clamp(0.0, 1.0);
    final shown = _player == null ? total : (total - _pos.inSeconds).clamp(0, total);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: widget.mine ? MainAxisAlignment.start : MainAxisAlignment.end,
        children: [
          Container(
            width: 230,
            padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
            decoration: BoxDecoration(
              color: widget.mine ? AppColors.primary : AppColors.card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: _loading ? null : _toggle,
                  icon: _loading
                      ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                      : Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: fg, size: 30),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(4),
                        color: widget.mine ? Colors.white : AppColors.primary,
                        backgroundColor: fg.withOpacity(.2),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text('🎭 0:${shown.toString().padLeft(2, '0')}', style: TextStyle(fontSize: 12, color: fg.withOpacity(.8))),
                          const Spacer(),
                          Text(hhmm(widget.time), style: TextStyle(fontSize: 11, color: fg.withOpacity(.7))),
                          if (widget.mine) ...[
                            const SizedBox(width: 4),
                            Icon(widget.read ? Icons.done_all_rounded : Icons.done_rounded, size: 14, color: Colors.white70),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
