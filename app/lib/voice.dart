import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:http/http.dart' as http;
import 'package:record/record.dart';

import 'data.dart';

const _sampleRate = 16000;
const _maximumBytes = _sampleRate * 2 * 60;

class VoiceError implements Exception {
  const VoiceError(this.message);

  final String message;
}

class VoiceCapture {
  final _recorder = AudioRecorder();
  final _baseUrl = const String.fromEnvironment('TASKLILT_API_URL');
  final _client = http.Client();
  BytesBuilder _pcm = BytesBuilder(copy: false);
  StreamSubscription<Uint8List>? _audio;
  DateTime? _recordedAt;
  Uint8List? _wav;
  bool _streamFailed = false;

  Uri _endpoint(String action) {
    final path = '/api/v1/$action';
    if (_baseUrl.isEmpty && !kIsWeb) {
      throw const VoiceError(
        'Live voice needs a Cohere key on the server. Try a sample below.',
      );
    }
    return _baseUrl.isEmpty
        ? Uri.base.resolve(path)
        : Uri.parse(_baseUrl).resolve(path);
  }

  Future<void> start() async {
    _wav = null;
    _pcm = BytesBuilder(copy: false);
    _streamFailed = false;
    if (!await _recorder.hasPermission()) {
      throw const VoiceError('Microphone access is needed to record.');
    }

    _recordedAt = DateTime.now();
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _sampleRate,
        numChannels: 1,
      ),
    );
    _audio = stream.listen((bytes) {
      final remaining = _maximumBytes - _pcm.length;
      if (remaining > 0) {
        _pcm.add(
          bytes.length <= remaining ? bytes : bytes.sublist(0, remaining),
        );
      }
    }, onError: (Object _) => _streamFailed = true);
  }

  Future<CaptureResult> stop(List<Project> projects) async {
    try {
      await _recorder.stop();
    } finally {
      await _audio?.cancel();
      _audio = null;
    }
    if (_streamFailed || _pcm.isEmpty) {
      throw const VoiceError('The microphone did not capture audio.');
    }
    _wav = encodeWav(_pcm.takeBytes());
    return retry(projects);
  }

  Future<void> cancel() async {
    try {
      await _recorder.cancel();
    } finally {
      await _audio?.cancel();
      _audio = null;
      _pcm.clear();
      discard();
    }
  }

  bool get canRetry => _wav != null;

  Future<CaptureResult> retry(List<Project> projects) async {
    final audio = _wav;
    final recorded = _recordedAt;
    if (audio == null || recorded == null) {
      throw const VoiceError('The microphone did not capture audio.');
    }

    final timezone = (await FlutterTimezone.getLocalTimezone()).identifier;
    final request = http.MultipartRequest('POST', _endpoint('capture'))
      ..fields.addAll({
        'recorded_at': recorded.toUtc().toIso8601String(),
        'timezone_id': timezone,
        'categories': jsonEncode(
          projects.map((p) => p.toCaptureJson()).toList(),
        ),
      })
      ..files.add(
        http.MultipartFile.fromBytes('audio', audio, filename: 'capture.wav'),
      );

    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 100));
    if (response.statusCode == 503) {
      throw const VoiceError(
        'Live voice needs a Cohere key on the server. Try a sample below.',
      );
    }
    if (response.statusCode != 200) {
      throw const VoiceError('Unable to process the recording. Try again.');
    }

    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final drafts = (data['tasks'] as List)
        .map((draft) => Draft.fromJson(draft as Map<String, dynamic>))
        .toList();
    _wav = null;
    return CaptureResult(data['transcript'] as String, drafts);
  }

  void discard() {
    _wav = null;
    _recordedAt = null;
  }

  Future<void> dispose() async {
    discard();
    _client.close();
    await _audio?.cancel();
    await _recorder.dispose();
  }
}

Uint8List encodeWav(Uint8List pcm) {
  final dataLength = pcm.length & ~1;
  final bytes = Uint8List(44 + dataLength);
  final data = ByteData.sublistView(bytes);
  void word(int index, int value) =>
      data.setUint16(index, value, Endian.little);
  void number(int index, int value) =>
      data.setUint32(index, value, Endian.little);

  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  number(4, bytes.length - 8);
  bytes.setRange(8, 16, 'WAVEfmt '.codeUnits);
  number(16, 16);
  word(20, 1);
  word(22, 1);
  number(24, _sampleRate);
  number(28, _sampleRate * 2);
  word(32, 2);
  word(34, 16);
  bytes.setRange(36, 40, 'data'.codeUnits);
  number(40, dataLength);
  bytes.setRange(44, bytes.length, pcm);
  return bytes;
}
