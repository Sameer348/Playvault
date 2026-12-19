// Synthesises every sound effect and the background music from scratch
// (pure maths: no samples, no third-party audio), so all audio is original
// and needs no licence. Run from the project root:
//   dart run tool/generate_audio.dart
//   afconvert -f m4af -d aac -b 64000 assets/audio/music.wav assets/audio/music.m4a
//   rm assets/audio/music.wav
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const sr = 44100;
final rng = Random(11);

void main() {
  Directory('assets/audio').createSync(recursive: true);
  _write('tap', _tap(), level: 0.45);
  _write('move', _move(), level: 0.5);
  _write('good', _good(), level: 0.6);
  _write('thud', _thud(), level: 0.55);
  _write('notice', _notice(), level: 0.45);
  _write('win', _win(), level: 0.8);
  _write('lose', _lose(), level: 0.6);
  _write('music', _music(), rate: 22050, level: 0.7);
  stdout.writeln('Audio written to assets/audio/');
}

double _env(double t, double attack, double decay) =>
    t < attack ? t / attack : exp(-(t - attack) / decay);

Float64List _buf(double seconds, [int rate = sr]) =>
    Float64List((seconds * rate).round());

/// Soft marimba-like note: fundamental plus a quickly fading 4th partial.
void _mallet(
  Float64List out,
  double start,
  double f,
  double amp,
  double decay,
) {
  final s0 = (start * sr).round();
  final n = min(out.length - s0, (decay * 7 * sr).round());
  for (var i = 0; i < n; i++) {
    final t = i / sr;
    final v =
        sin(2 * pi * f * t) * exp(-t / decay) +
        0.35 * sin(2 * pi * f * 3.99 * t) * exp(-t / (decay * 0.18));
    out[s0 + i] += amp * v * min(1.0, t / 0.0015);
  }
}

/// Bell with gentle inharmonic partials.
void _bell(Float64List out, double start, double f, double amp, double decay) {
  const partials = [1.0, 2.0, 3.01, 4.17];
  const amps = [1.0, 0.32, 0.12, 0.06];
  final s0 = (start * sr).round();
  final n = min(out.length - s0, (decay * 6 * sr).round());
  for (var i = 0; i < n; i++) {
    final t = i / sr;
    var v = 0.0;
    for (var p = 0; p < partials.length; p++) {
      v +=
          amps[p] *
          sin(2 * pi * f * partials[p] * t) *
          exp(-t / (decay / (1 + p * 0.7)));
    }
    out[s0 + i] += amp * v * min(1.0, t / 0.002);
  }
}

/// Short wooden click for taps and selections.
Float64List _tap() {
  final o = _buf(0.09);
  var lp = 0.0;
  for (var i = 0; i < o.length; i++) {
    final t = i / sr;
    lp += ((rng.nextDouble() * 2 - 1) - lp) * 0.3;
    o[i] =
        0.6 * sin(2 * pi * 1250 * t) * exp(-t / 0.012) +
        0.4 * lp * exp(-t / 0.004);
  }
  return o;
}

/// A piece or card being placed.
Float64List _move() {
  final o = _buf(0.3);
  _mallet(o, 0, 587.33, 0.7, 0.06);
  return o;
}

/// Something good happened (a match, a capture, a completed row).
Float64List _good() {
  final o = _buf(0.7);
  _mallet(o, 0, 783.99, 0.55, 0.09);
  _mallet(o, 0.07, 1174.66, 0.5, 0.12);
  return o;
}

/// Soft low knock for invalid moves and heavy impacts. Never harsh.
Float64List _thud() {
  final o = _buf(0.25);
  var phase = 0.0;
  for (var i = 0; i < o.length; i++) {
    final t = i / sr;
    final f = 150 - 60 * t / 0.25;
    phase += 2 * pi * f / sr;
    o[i] = 0.7 * sin(phase) * _env(t, 0.003, 0.05);
  }
  return o;
}

Float64List _notice() {
  final o = _buf(0.8);
  _bell(o, 0, 1318.51, 0.4, 0.2);
  return o;
}

Float64List _win() {
  final o = _buf(2.2);
  const arp = [523.25, 659.25, 783.99, 1046.5];
  for (var k = 0; k < arp.length; k++) {
    _mallet(o, k * 0.1, arp[k], 0.45, 0.16);
  }
  for (final f in [1046.5, 1318.51, 1567.98]) {
    _bell(o, 0.42, f, 0.2, 0.55);
  }
  for (var k = 0; k < 10; k++) {
    _bell(o, 0.48 + k * 0.07, 2093 + rng.nextDouble() * 1600, 0.04, 0.07);
  }
  return o;
}

Float64List _lose() {
  final o = _buf(1.2);
  _mallet(o, 0, 392.0, 0.5, 0.2);
  _mallet(o, 0.18, 329.63, 0.5, 0.25);
  _mallet(o, 0.36, 261.63, 0.45, 0.4);
  return o;
}

/// Calm lounge loop. Rendered into a circular buffer, so note tails wrap to
/// the start and the loop point is seamless.
Float64List _music() {
  const rate = 22050;
  const bpm = 66.0;
  const beat = 60 / bpm;
  const bars = 8;
  final len = (bars * 4 * beat * rate).round();
  final o = Float64List(len);
  void add(int i, double v) => o[i % len] += v;

  void pad(double start, double dur, List<double> freqs, double amp) {
    final s0 = (start * rate).round();
    final n = ((dur + 2.5) * rate).round();
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      final env = t < 1.4 ? t / 1.4 : (t < dur ? 1.0 : exp(-(t - dur) / 1.0));
      var v = 0.0;
      for (final f in freqs) {
        // Slight detune gives a warm chorus.
        v +=
            sin(2 * pi * f * t) +
            0.6 * sin(2 * pi * f * 1.003 * t + 1.1) +
            0.15 * sin(2 * pi * f * 2 * t);
      }
      add(s0 + i, amp * env * v / freqs.length);
    }
  }

  void bass(double start, double f, double amp) {
    final s0 = (start * rate).round();
    final n = (2.5 * rate).round();
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      add(s0 + i, amp * sin(2 * pi * f * t) * exp(-t / 0.9) * min(1, t / 0.01));
    }
  }

  void keys(double start, double f, double amp) {
    final s0 = (start * rate).round();
    final n = (2.0 * rate).round();
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      final v =
          sin(2 * pi * f * t) * exp(-t / 0.6) +
          0.25 * sin(2 * pi * f * 2 * t) * exp(-t / 0.2);
      add(s0 + i, amp * v * min(1.0, t / 0.004));
    }
  }

  // Dmaj9 – Bm7 – Gmaj7 – A6sus, two passes.
  const chords = [
    [146.83, 185.0, 220.0, 277.18, 329.63],
    [123.47, 146.83, 185.0, 220.0],
    [98.0, 146.83, 185.0, 246.94],
    [110.0, 146.83, 164.81, 185.0],
  ];
  const roots = [73.42, 61.74, 49.0, 55.0];
  const scale = [587.33, 659.25, 739.99, 880.0, 987.77, 1174.66];
  final r = Random(3);
  for (var bar = 0; bar < bars; bar++) {
    final t0 = bar * 4 * beat;
    pad(t0, 4 * beat, chords[bar % 4], 0.13);
    bass(t0, roots[bar % 4], 0.22);
    bass(t0 + 2.5 * beat, roots[bar % 4], 0.12);
    for (var b = 0; b < 8; b++) {
      if (r.nextDouble() < 0.36) {
        keys(t0 + b * beat / 2, scale[r.nextInt(scale.length)], 0.06);
      }
    }
  }
  return o;
}

void _write(
  String name,
  Float64List data, {
  int rate = sr,
  double level = 0.9,
}) {
  var peak = 0.0;
  for (final v in data) {
    peak = max(peak, v.abs());
  }
  final gain = peak > 0 ? level / peak : 1.0;
  final bytes = BytesBuilder();
  final dataLen = data.length * 2;
  void u32(int v) => bytes.add(
    (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List(),
  );
  void u16(int v) => bytes.add(
    (ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List(),
  );
  bytes.add('RIFF'.codeUnits);
  u32(36 + dataLen);
  bytes.add('WAVEfmt '.codeUnits);
  u32(16);
  u16(1);
  u16(1);
  u32(rate);
  u32(rate * 2);
  u16(2);
  u16(16);
  bytes.add('data'.codeUnits);
  u32(dataLen);
  final pcm = ByteData(dataLen);
  for (var i = 0; i < data.length; i++) {
    pcm.setInt16(
      i * 2,
      (data[i] * gain * 32767).round().clamp(-32768, 32767),
      Endian.little,
    );
  }
  bytes.add(pcm.buffer.asUint8List());
  File('assets/audio/$name.wav').writeAsBytesSync(bytes.toBytes());
}
