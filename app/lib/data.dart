import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

const sampleData = bool.fromEnvironment('TASKLILT_SAMPLE_DATA');
const projectColors = [
  0xff259c76,
  0xff4376d7,
  0xff7756d8,
  0xffad6a1a,
  0xffc34f83,
  0xffd25a56,
];

class Project {
  const Project(this.id, this.name, this.color, [this.aliases = const []]);

  final String id;
  final String name;
  final int color;
  final List<String> aliases;

  Map<String, Object> toCaptureJson() => {
    'id': id,
    'name': name,
    'aliases': aliases,
  };
}

class Draft {
  const Draft({
    this.title = '',
    this.projectId,
    this.due,
    this.scheduled,
    this.reminder,
    this.note = '',
  });

  factory Draft.fromJson(Map<String, dynamic> json) => Draft(
    title: json['title'] as String,
    projectId: json['category_id'] as String?,
    due: _parseDate(json['due_at']),
    scheduled: _parseDate(json['scheduled_at']),
    reminder: _parseDate(json['reminder_at']),
    note: json['temporal_note'] as String,
  );

  final String title;
  final String? projectId;
  final DateTime? due;
  final DateTime? scheduled;
  final DateTime? reminder;
  final String note;

  static DateTime? _parseDate(Object? value) =>
      value == null ? null : DateTime.parse(value as String).toLocal();
}

class Task {
  const Task(this.id, this.draft, this.done);

  final int id;
  final Draft draft;
  final bool done;

  DateTime? get date => draft.scheduled ?? draft.due ?? draft.reminder;
}

class CaptureResult {
  const CaptureResult(this.transcript, this.drafts);

  final String transcript;
  final List<Draft> drafts;

  factory CaptureResult.demo(List<Project> projects, DateTime now) {
    String? match(String name) {
      for (final project in projects) {
        if (project.name.toLowerCase() == name.toLowerCase()) return project.id;
      }
      return null;
    }

    final daysToThursday = (DateTime.thursday - now.weekday + 7) % 7;
    final deadline = DateTime(
      now.year,
      now.month,
      now.day + daysToThursday,
      23,
      59,
      59,
    );
    final reminder = deadline.subtract(const Duration(hours: 24));
    final nextThree = DateTime(
      now.year,
      now.month,
      now.day + (now.hour >= 15 ? 1 : 0),
      15,
    );
    return CaptureResult(
      'بكرة لازم أراجع الـ document بتاع Lamborghini وبعد كده per Windchill devo mandare il report entro giovedì, and remind me to call Marco at 3 PM.',
      [
        Draft(
          title: 'أراجع المستند',
          projectId: match('Lamborghini'),
          scheduled: DateTime(now.year, now.month, now.day + 1, 9),
        ),
        Draft(
          title: 'Mandare il report',
          projectId: match('Windchill'),
          due: deadline,
          reminder: reminder.isAfter(now) ? reminder : null,
        ),
        Draft(title: 'Call Marco', reminder: nextThree),
      ],
    );
  }
}

class TaskDatabase extends GeneratedDatabase {
  TaskDatabase(super.executor);

  factory TaskDatabase.local() => TaskDatabase(
    driftDatabase(
      name: 'tasklilt',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    ),
  );

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
    onCreate: (_) async {
      await customStatement('''
        CREATE TABLE projects (
          id TEXT PRIMARY KEY NOT NULL,
          name TEXT NOT NULL COLLATE NOCASE UNIQUE,
          color INTEGER NOT NULL,
          aliases TEXT NOT NULL
        )
      ''');
      await customStatement('''
        CREATE TABLE tasks (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          project_id TEXT REFERENCES projects(id) ON DELETE SET NULL,
          due INTEGER,
          scheduled INTEGER,
          reminder INTEGER,
          noted TEXT NOT NULL DEFAULT '',
          done INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await customStatement(
        'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
      if (sampleData) await _addExamples();
    },
  );

  Future<void> _addExamples() async {
    const projects = [
      Project('lambo', 'Lamborghini', 0xff259c76, ['Lambo', 'لامبورجيني']),
      Project('wind', 'Windchill', 0xff4376d7, ['Winchel', 'PTC']),
      Project('quanta', 'Quanta System', 0xff7756d8, ['Quanta', 'QS']),
      Project('rateel', 'Rateel', 0xffad6a1a, ['رتّل', 'Tajweed']),
      Project('personal', 'Personal', 0xffc34f83, ['Personale', 'شخصي']),
      Project('home', 'Casa', 0xffd25a56, ['Home', 'البيت']),
    ];
    for (final project in projects) {
      await saveProject(project);
    }
    final now = DateTime.now();
    DateTime at(int hour, [int days = 0]) =>
        DateTime(now.year, now.month, now.day + days, hour);
    for (final draft in [
      Draft(
        title: 'Review deployment plan',
        projectId: 'lambo',
        scheduled: at(9),
      ),
      Draft(title: 'Send upgrade report', projectId: 'wind', scheduled: at(12)),
      Draft(
        title: 'Call project manager',
        projectId: 'quanta',
        scheduled: at(15),
      ),
      Draft(title: 'Review new lesson', projectId: 'rateel', scheduled: at(18)),
      Draft(
        title: 'Check apartment documents',
        projectId: 'personal',
        scheduled: at(20),
      ),
      Draft(
        title: 'Prepare validation checklist',
        projectId: 'lambo',
        due: at(17, 1),
      ),
      Draft(
        title: 'Share rollout notes',
        projectId: 'wind',
        scheduled: at(10, 2),
      ),
      Draft(
        title: 'Book service appointment',
        projectId: 'home',
        due: at(17, -1),
      ),
      const Draft(title: 'Follow up with Marco'),
    ]) {
      await _insertTask(draft);
    }
  }

  Future<List<Project>> getProjects() async {
    final rows = await customSelect('SELECT * FROM projects ORDER BY rowid')
        .get();
    return rows
        .map(
          (row) => Project(
            row.read<String>('id'),
            row.read<String>('name'),
            row.read<int>('color'),
            (jsonDecode(row.read<String>('aliases')) as List).cast<String>(),
          ),
        )
        .toList();
  }

  Future<void> saveProject(Project project) => customStatement(
    '''
    INSERT INTO projects (id, name, color, aliases) VALUES (?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET name = excluded.name, color = excluded.color,
      aliases = excluded.aliases
  ''',
    [project.id, project.name, project.color, jsonEncode(project.aliases)],
  );

  Future<void> deleteProject(String id) =>
      customStatement('DELETE FROM projects WHERE id = ?', [id]);

  Future<List<Task>> getTasks() async {
    final rows = await customSelect('''
      SELECT * FROM tasks ORDER BY COALESCE(scheduled, due, reminder) IS NULL,
        COALESCE(scheduled, due, reminder), id
    ''').get();
    return rows.map((row) {
      DateTime? date(String column) {
        final value = row.readNullable<int>(column);
        return value == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(value);
      }

      return Task(
        row.read<int>('id'),
        Draft(
          title: row.read<String>('title'),
          projectId: row.readNullable<String>('project_id'),
          due: date('due'),
          scheduled: date('scheduled'),
          reminder: date('reminder'),
          note: row.read<String>('noted'),
        ),
        row.read<int>('done') != 0,
      );
    }).toList();
  }

  List<Object?> _values(Draft draft) => [
    draft.title.trim(),
    draft.projectId,
    draft.due?.millisecondsSinceEpoch,
    draft.scheduled?.millisecondsSinceEpoch,
    draft.reminder?.millisecondsSinceEpoch,
    draft.note,
  ];

  Future<int> _insertTask(Draft draft) => customInsert(
    '''
    INSERT INTO tasks (title, project_id, due, scheduled, reminder, noted)
    VALUES (?, ?, ?, ?, ?, ?)
  ''',
    variables: _values(draft).map((value) => Variable<Object>(value)).toList(),
  );

  Future<List<int>> addTasks(List<Draft> drafts) => transaction(() async {
    final ids = <int>[];
    for (final draft in drafts) {
      ids.add(await _insertTask(draft));
    }
    return ids;
  });

  Future<void> updateTask(int id, Draft draft) => customStatement(
    '''
    UPDATE tasks SET title = ?, project_id = ?, due = ?, scheduled = ?, reminder = ?,
      noted = ? WHERE id = ?
  ''',
    [..._values(draft), id],
  );

  Future<void> setDone(int id, bool done) => customStatement(
    'UPDATE tasks SET done = ? WHERE id = ?',
    [done ? 1 : 0, id],
  );

  Future<void> deleteTask(int id) =>
      customStatement('DELETE FROM tasks WHERE id = ?', [id]);

  Future<String?> getSetting(String key) async {
    final row = await customSelect(
      'SELECT value FROM settings WHERE key = ?',
      variables: [Variable(key)],
    ).getSingleOrNull();
    return row?.read<String>('value');
  }

  Future<void> setSetting(String key, String value) => customStatement(
    'INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)',
    [key, value],
  );
}
