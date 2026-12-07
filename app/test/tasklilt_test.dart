import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasklilt/data.dart';
import 'package:tasklilt/voice.dart';

void main() {
  test('a batch persists atomically and invalid project rolls back', () async {
    final database = TaskDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await database.saveProject(const Project('wind', 'Windchill', 0xff4376d7));

    await expectLater(
      database.addTasks(const [
        Draft(title: 'Do not persist this'),
        Draft(title: 'Missing project', projectId: 'missing'),
      ]),
      throwsA(isA<Exception>()),
    );
    expect(await database.getTasks(), isEmpty);

    final ids = await database.addTasks(const [
      Draft(title: 'Review report', projectId: 'wind'),
      Draft(title: 'Call Marco'),
    ]);
    await database.setDone(ids.first, true);
    await database.deleteProject('wind');
    final tasks = await database.getTasks();
    expect(tasks, hasLength(2));
    expect(tasks.first.draft.title, 'Review report');
    expect(tasks.first.draft.projectId, isNull);
    expect(tasks.first.done, isTrue);
  });

  test('trilingual sample uses known category IDs and independent dates', () {
    final result = CaptureResult.demo(const [
      Project('l', 'Lamborghini', 0),
      Project('w', 'Windchill', 0),
    ], DateTime(2026, 12, 7, 16));
    expect(result.drafts, hasLength(3));
    expect(result.drafts.first.projectId, 'l');
    expect(result.drafts.first.scheduled, DateTime(2026, 12, 8, 9));
    expect(result.drafts[1].projectId, 'w');
    expect(result.drafts[1].due, DateTime(2026, 12, 10, 23, 59, 59));
    expect(result.drafts.last.projectId, isNull);
    expect(result.drafts.last.reminder, DateTime(2026, 12, 8, 15));
  });

  test('capture is encoded as 16 kHz mono PCM WAV', () {
    final wav = encodeWav(Uint8List.fromList([1, 2, 3, 4, 5]));
    final header = ByteData.sublistView(wav);
    expect(String.fromCharCodes(wav.take(4)), 'RIFF');
    expect(header.getUint32(4, Endian.little), 40);
    expect(header.getUint16(22, Endian.little), 1);
    expect(header.getUint32(24, Endian.little), 16000);
    expect(header.getUint16(34, Endian.little), 16);
    expect(header.getUint32(40, Endian.little), 4);
    expect(wav.skip(44), [1, 2, 3, 4]);
  });
}
