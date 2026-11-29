import 'dart:js_interop';

import 'package:web/web.dart' as web;

web.AudioContext? _audioContext;

/// Synthesizes a soft two-tone chime (C6 -> E6) using the Web Audio API.
Future<void> playWebCompletionChime() async {
  try {
    final ctx = _audioContext ??= web.AudioContext();
    if (ctx.state == 'suspended') {
      await ctx.resume().toDart;
    }

    final now = ctx.currentTime;
    _scheduleTone(ctx, frequency: 1046.50, startTime: now, duration: 0.22);
    _scheduleTone(
      ctx,
      frequency: 1318.51,
      startTime: now + 0.14,
      duration: 0.36,
    );
  } catch (_) {
    // Ignore if browser autoplay policy blocks audio before user gesture.
  }
}

void _scheduleTone(
  web.AudioContext ctx, {
  required double frequency,
  required double startTime,
  required double duration,
}) {
  final osc = ctx.createOscillator();
  final gain = ctx.createGain();

  osc.type = 'sine';
  osc.frequency.setValueAtTime(frequency, startTime);

  gain.gain.setValueAtTime(0.0001, startTime);
  gain.gain.exponentialRampToValueAtTime(0.18, startTime + 0.015);
  gain.gain.exponentialRampToValueAtTime(0.0001, startTime + duration);

  osc.connect(gain);
  gain.connect(ctx.destination);

  osc.start(startTime);
  osc.stop(startTime + duration + 0.02);
}
