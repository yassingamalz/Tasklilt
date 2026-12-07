import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'data.dart';
import 'editor.dart';
import 'reminders.dart';
import 'strings.dart';
import 'voice.dart';

const ink = Color(0xff211c35);
const slate = Color(0xff625d74);
const border = Color(0xffeae7f1);
const accent = Color(0xff6b4bd4);
const background = Color(0xfff8f7fc);
const railColor = Color(0xff19162a);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(Tasklilt(database: TaskDatabase.local()));
}

class Tasklilt extends StatefulWidget {
  const Tasklilt({super.key, required this.database});

  final TaskDatabase database;

  @override
  State<Tasklilt> createState() => _TaskliltState();
}

class _TaskliltState extends State<Tasklilt> {
  late final _locale = widget.database.getSetting('language');
  Locale? _override;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _locale,
    builder: (context, snapshot) {
      final stored = snapshot.data;
      return MaterialApp(
        title: 'Tasklilt',
        debugShowCheckedModeBanner: false,
        locale:
            _override ??
            (stored != null
                ? Locale(stored)
                : (sampleData ? const Locale('en') : null)),
        supportedLocales: const [Locale('en'), Locale('it'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: accent,
            primary: accent,
            onSurface: ink,
            surface: Colors.white,
          ),
          scaffoldBackgroundColor: background,
          fontFamily: 'Manrope',
          fontFamilyFallback: const ['Noto Sans Arabic'],
          textTheme: const TextTheme(
            bodyMedium: TextStyle(color: ink, fontWeight: FontWeight.w500),
            bodySmall: TextStyle(color: slate),
          ),
          inputDecorationTheme: InputDecorationTheme(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          dividerColor: border,
          snackBarTheme: const SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
          ),
        ),
        home: Dashboard(
          database: widget.database,
          onLocale: (locale) async {
            setState(() => _override = Locale(locale));
            await widget.database.setSetting('language', locale);
          },
        ),
      );
    },
  );
}

enum Page { home, inbox, calendar, projects }

enum TaskScope { today, upcoming, overdue }

enum TaskFilter { all, open, completed }

enum CaptureStage { idle, connecting, recording, processing }

const destinations = [
  ('Home', Icons.space_dashboard_outlined),
  ('Inbox', Icons.inbox_outlined),
  ('Calendar', Icons.calendar_today_outlined),
  ('Projects', Icons.folder_outlined),
];

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.database, required this.onLocale});

  final TaskDatabase database;
  final Future<void> Function(String) onLocale;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late final _database = widget.database;
  final _voice = VoiceCapture();
  final _reminders = Reminders();
  final _shownReminders = <(int, int)>{};
  final _pending = <int>{};
  var _page = Page.home;
  var _scope = TaskScope.today;
  var _filter = TaskFilter.all;
  var _stage = CaptureStage.idle;
  var _tasks = <Task>[];
  var _projects = <Project>[];
  var _now = DateTime.now();
  var _day = DateUtils.dateOnly(DateTime.now());
  String? _projectId;
  String? _voiceError;
  var _loading = true;
  var _storageError = false;
  DateTime? _recordingStart;
  Timer? _timer;
  Timer? _captureTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _checkReminders();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _captureTimer?.cancel();
    unawaited(_voice.dispose());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _database.getTasks(),
        _database.getProjects(),
      ]);
      if (!mounted) return;
      setState(() {
        _tasks = results[0] as List<Task>;
        _projects = results[1] as List<Project>;
        _loading = false;
        _storageError = false;
      });
      _checkReminders();
    } catch (error, stack) {
      if (kDebugMode) debugPrintStack(label: '$error', stackTrace: stack);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _storageError = true;
      });
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr(context, message))));
  }

  bool _isToday(DateTime? date) =>
      date != null && DateUtils.isSameDay(date, _now);
  bool _isUpcoming(Task task) =>
      task.date?.isAfter(
            DateUtils.dateOnly(DateTime(_now.year, _now.month, _now.day + 1)),
          ) ==
          true ||
      DateUtils.isSameDay(
        task.date,
        DateTime(_now.year, _now.month, _now.day + 1),
      );
  bool _isOverdue(Task task) => task.draft.due?.isBefore(_now) == true;

  Project? _project(String? id) {
    for (final project in _projects) {
      if (project.id == id) return project;
    }
    return null;
  }

  void _navigate(Page page) => setState(() {
    _page = page;
    _filter = TaskFilter.all;
    _projectId = null;
  });

  void _changeScope(TaskScope scope) => setState(() {
    _scope = scope;
    _filter = TaskFilter.all;
  });

  void _checkReminders() {
    if (!kIsWeb || _tasks.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    for (final task in _tasks) {
      final date = task.draft.reminder;
      if (task.done || date == null || date.isAfter(_now)) continue;
      final age = _now.difference(date);
      if (age > const Duration(days: 1)) continue;
      if (!_shownReminders.add((task.id, date.millisecondsSinceEpoch))) {
        continue;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text('${tr(context, 'Reminder due')} · ${task.draft.title}'),
          action: SnackBarAction(
            label: tr(context, 'Open task'),
            onPressed: () => _editTask(task),
          ),
        ),
      );
    }
  }

  Future<void> _sync(Task task) async {
    final label = tr(context, 'Reminder');
    try {
      if (!await _reminders.sync(task, label)) {
        _notice('Notification could not be updated.');
      }
    } catch (_) {
      _notice('Notification could not be updated.');
    }
  }

  Future<void> _toggle(Task task) async {
    if (!_pending.add(task.id)) return;
    try {
      await _database.setDone(task.id, !task.done);
      await _load();
      if (mounted) await _sync(Task(task.id, task.draft, !task.done));
    } catch (_) {
      _notice('The change could not be saved.');
    } finally {
      _pending.remove(task.id);
    }
  }

  Future<void> _editTask([Task? task]) async {
    final selected = await editDrafts(context, _projects, [
      task?.draft ?? Draft(projectId: _projectId),
    ], editing: task != null);
    if (!mounted || selected == null) return;
    if (task == null) {
      await _save(selected);
      return;
    }
    try {
      await _database.updateTask(task.id, selected.single);
      await _load();
      if (mounted) await _sync(Task(task.id, selected.single, task.done));
    } catch (_) {
      _notice('The change could not be saved.');
    }
  }

  Future<void> _deleteTask(Task task) async {
    if (!await confirmDelete(context, 'Delete task?')) return;
    try {
      await _database.deleteTask(task.id);
      await _load();
    } catch (_) {
      _notice('The change could not be saved.');
      return;
    }
    try {
      await _reminders.cancel(task.id);
    } catch (_) {
      _notice('Notification could not be updated.');
    }
  }

  Future<void> _save(List<Draft> drafts) async {
    try {
      final ids = await _database.addTasks(drafts);
      await _load();
      _notice('Tasks saved');
      for (var index = 0; index < ids.length && mounted; index++) {
        await _sync(Task(ids[index], drafts[index], false));
      }
    } catch (_) {
      _notice('The change could not be saved.');
    }
  }

  Future<void> _editProject([Project? project]) async {
    final edited = await editProject(context, _projects, project);
    if (edited == null) return;
    try {
      await _database.saveProject(edited);
      await _load();
    } catch (_) {
      _notice('The change could not be saved.');
    }
  }

  Future<void> _deleteProject(Project project) async {
    if (!await confirmDelete(
      context,
      'Delete project?',
      'Its tasks will move to Inbox.',
    )) {
      return;
    }
    try {
      await _database.deleteProject(project.id);
      if (!mounted) return;
      if (_projectId == project.id) setState(() => _projectId = null);
      await _load();
    } catch (_) {
      _notice('The change could not be saved.');
    }
  }

  Future<void> _review(CaptureResult result, {bool sample = false}) async {
    if (!mounted) return;
    if (result.drafts.isEmpty) {
      _notice('No tasks were found in this recording.');
      return;
    }
    final drafts = await editDrafts(
      context,
      _projects,
      result.drafts,
      transcript: result.transcript,
      sample: sample,
    );
    if (drafts != null) await _save(drafts);
  }

  Future<void> _capture() async {
    if (_stage == CaptureStage.recording) {
      await _process(() => _voice.stop(_projects));
      return;
    }
    if (_stage != CaptureStage.idle || _storageError || _loading) return;
    setState(() {
      _stage = CaptureStage.connecting;
      _voiceError = null;
    });
    try {
      await _voice.start();
      if (!mounted) return;
      setState(() {
        _stage = CaptureStage.recording;
        _recordingStart = DateTime.now();
      });
      _captureTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _now = DateTime.now());
        if (_now.difference(_recordingStart!).inSeconds >= 60) {
          unawaited(_capture());
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = CaptureStage.idle;
        _voiceError = error is VoiceError
            ? error.message
            : 'Microphone access is needed to record.';
      });
    }
  }

  Future<void> _cancelCapture() async {
    _captureTimer?.cancel();
    setState(() => _stage = CaptureStage.processing);
    try {
      await _voice.cancel();
    } catch (_) {
      _notice('Unable to process the recording. Try again.');
    } finally {
      if (mounted) setState(() => _stage = CaptureStage.idle);
    }
  }

  Future<void> _process(Future<CaptureResult> Function() process) async {
    _captureTimer?.cancel();
    setState(() {
      _stage = CaptureStage.processing;
      _voiceError = null;
    });
    try {
      final result = await process();
      if (!mounted) return;
      setState(() => _stage = CaptureStage.idle);
      await _review(result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = CaptureStage.idle;
        _voiceError = error is VoiceError
            ? error.message
            : 'Unable to process the recording. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 1000;
      final margin = desktop ? 40.0 : 20.0;
      return Scaffold(
        bottomNavigationBar: desktop
            ? null
            : NavigationBar(
                selectedIndex: _page.index,
                onDestinationSelected: (index) => _navigate(Page.values[index]),
                backgroundColor: Colors.white,
                destinations: [
                  for (final (label, icon) in destinations)
                    NavigationDestination(
                      icon: Icon(icon),
                      label: tr(context, label),
                    ),
                ],
              ),
        body: SafeArea(
          bottom: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (desktop) _rail(),
              Expanded(
                child: Column(
                  children: [
                    _topBar(margin, desktop),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          margin,
                          desktop ? 31 : 22,
                          margin,
                          32,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1320),
                            child: _loading
                                ? const Padding(
                                    padding: EdgeInsets.all(48),
                                    child: CircularProgressIndicator(),
                                  )
                                : _storageError
                                ? _storageFailure()
                                : switch (_page) {
                                    Page.home => _home(),
                                    Page.inbox => _inbox(),
                                    Page.calendar => _calendar(),
                                    Page.projects => _projectPage(),
                                  },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _storageFailure() => Panel(
    child: Column(
      children: [
        Text(tr(context, 'Storage could not be opened.')),
        TextButton(onPressed: _load, child: Text(tr(context, 'Retry'))),
      ],
    ),
  );

  Widget _brand({required bool dark}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        height: 36,
        width: 36,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xff30244f),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Image.asset('assets/mark.png'),
      ),
      const SizedBox(width: 11),
      Text(
        'Tasklilt',
        style: TextStyle(
          color: dark ? Colors.white : ink,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.75,
        ),
      ),
    ],
  );

  Widget _rail() {
    final inboxCount = _tasks
        .where((task) => task.draft.projectId == null && !task.done)
        .length;
    return Container(
      width: 224,
      color: railColor,
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 9,
              top: 4,
              bottom: 36,
            ),
            child: _brand(dark: true),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, bottom: 12),
            child: Text(
              tr(context, 'Workspace').toUpperCase(),
              style: const TextStyle(
                color: Color(0xffaea8c0),
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.6,
              ),
            ),
          ),
          for (var index = 0; index < destinations.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _navigate(Page.values[index]),
                child: Container(
                  height: 45,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: index == _page.index
                        ? const Color(0xff30234c)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        destinations[index].$2,
                        size: 19,
                        color: index == _page.index
                            ? const Color(0xffc1aaff)
                            : const Color(0xffaaa2bb),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          tr(context, destinations[index].$1),
                          style: TextStyle(
                            color: index == _page.index
                                ? Colors.white
                                : const Color(0xffc8c0d5),
                            fontWeight: index == _page.index
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (index == Page.inbox.index && inboxCount > 0)
                        Text(
                          '$inboxCount',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xffc8c0d5),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          const Spacer(),
          const Divider(color: Color(0xff382f4a), height: 24),
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: const Color(0xff392d57),
                child: sampleData
                    ? const Text(
                        'YG',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xffe3d6ff),
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    : const Icon(
                        Icons.person_outline_rounded,
                        color: Color(0xffe3d6ff),
                        size: 17,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  sampleData
                      ? tr(context, 'Sample workspace')
                      : tr(context, 'Your tasks'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xffd0c8e0),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _topBar(double margin, bool desktop) => Container(
    height: desktop ? 71 : 64,
    padding: EdgeInsets.symmetric(horizontal: margin),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: border)),
    ),
    child: Row(
      children: [
        if (desktop)
          Text(
            tr(context, destinations[_page.index].$1),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          )
        else
          _brand(dark: false),
        const Spacer(),
        PopupMenuButton<String>(
          tooltip: tr(context, 'Language'),
          onSelected: (language) async {
            try {
              await widget.onLocale(language);
            } catch (_) {
              _notice('The change could not be saved.');
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'en', child: Text('English')),
            PopupMenuItem(value: 'it', child: Text('Italiano')),
            PopupMenuItem(value: 'ar', child: Text('العربية')),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              border: Border.all(color: border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.language_rounded, size: 16, color: slate),
                const SizedBox(width: 6),
                Text(
                  Localizations.localeOf(context).languageCode.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: slate,
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _home() {
    final open = _tasks.where((task) => !task.done);
    final today = open.where((task) => _isToday(task.date)).length;
    final upcoming = open.where(_isUpcoming).length;
    final overdue = open.where(_isOverdue).length;
    final scopeTasks = _tasks.where(switch (_scope) {
      TaskScope.today => (task) => _isToday(task.date),
      TaskScope.upcoming => _isUpcoming,
      TaskScope.overdue => _isOverdue,
    });
    final greeting = _now.hour < 12
        ? 'Good morning'
        : (_now.hour < 18 ? 'Good afternoon' : 'Good evening');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          DateFormat(
            'EEEE, d MMMM',
            Localizations.localeOf(context).languageCode,
          ).format(_now).toUpperCase(),
          style: const TextStyle(
            color: accent,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${tr(context, greeting)}${sampleData ? ', Yassin' : ''}',
          style: heading,
        ),
        const SizedBox(height: 5),
        Text(
          tr(
            context,
            'You have {count} open tasks today.',
          ).replaceFirst('{count}', '$today'),
          style: const TextStyle(color: slate, fontSize: 15),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _stat(
                'Today',
                today,
                Icons.wb_sunny_outlined,
                accent,
                TaskScope.today,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _stat(
                'Upcoming',
                upcoming,
                Icons.date_range_outlined,
                const Color(0xff3973cd),
                TaskScope.upcoming,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _stat(
                'Overdue',
                overdue,
                Icons.schedule_rounded,
                const Color(0xffc05e4a),
                TaskScope.overdue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, widths) {
            final list = _taskPanel(switch (_scope) {
              TaskScope.today => "Today's tasks",
              TaskScope.upcoming => 'Upcoming tasks',
              TaskScope.overdue => 'Overdue tasks',
            }, scopeTasks);
            final voice = _voicePanel();
            final projects = _projects.isEmpty ? null : _projectQuickView();
            if (widths.maxWidth < 760) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  voice,
                  const SizedBox(height: 18),
                  list,
                  if (projects != null) ...[
                    const SizedBox(height: 18),
                    projects,
                  ],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 64, child: list),
                const SizedBox(width: 22),
                Expanded(
                  flex: 36,
                  child: Column(
                    children: [
                      voice,
                      if (projects != null) ...[
                        const SizedBox(height: 18),
                        projects,
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _stat(
    String name,
    int count,
    IconData icon,
    Color color,
    TaskScope scope,
  ) {
    final selected = _scope == scope;
    return Panel(
      onTap: () => _changeScope(scope),
      outline: selected ? const Color(0xffd9cff8) : border,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
      child: LayoutBuilder(
        builder: (context, size) {
          final symbol = Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 18, color: color),
          );
          final labels = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(context, name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: slate,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$count',
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          );
          if (size.maxWidth < 115) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [symbol, const SizedBox(height: 7), labels],
            );
          }
          return Row(
            children: [
              symbol,
              const SizedBox(width: 12),
              Expanded(child: labels),
            ],
          );
        },
      ),
    );
  }

  Widget _voicePanel() {
    final recording = _stage == CaptureStage.recording;
    final busy =
        _stage == CaptureStage.connecting || _stage == CaptureStage.processing;
    final elapsed = recording
        ? _now.difference(_recordingStart!).inSeconds.clamp(0, 60)
        : 0;
    final headline = switch (_stage) {
      CaptureStage.idle => 'Tap to speak',
      CaptureStage.connecting || CaptureStage.processing => 'Processing audio',
      CaptureStage.recording => 'Recording',
    };
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 240,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xff251a4f),
              image: const DecorationImage(
                image: AssetImage('assets/voice-orbit.webp'),
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(
                  Color(0x350e0922),
                  BlendMode.srcOver,
                ),
                alignment: Alignment(.35, .15),
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(17),
              ),
            ),
            child: Stack(
              children: [
                Align(
                  alignment: AlignmentDirectional.topStart,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0x6a21163f),
                      border: Border.all(color: const Color(0x65bca8ee)),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.graphic_eq_rounded,
                          color: Color(0xffd9c7ff),
                          size: 14,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          tr(context, 'Voice capture'),
                          style: const TextStyle(
                            color: Color(0xfff2eaff),
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0x42c8a9ff),
                          border: Border.all(color: const Color(0x55e8d7ff)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(7),
                          child: IconButton.filled(
                            tooltip: tr(
                              context,
                              recording ? 'Stop recording' : 'Tap to speak',
                            ),
                            onPressed: busy ? null : _capture,
                            iconSize: 28,
                            style: IconButton.styleFrom(
                              fixedSize: const Size.square(62),
                              backgroundColor: recording
                                  ? const Color(0xffb94c6a)
                                  : const Color(0xff855ced),
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0xff674aa6),
                            ),
                            icon: busy
                                ? const SizedBox.square(
                                    dimension: 23,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    recording
                                        ? Icons.stop_rounded
                                        : Icons.mic_none_rounded,
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 13),
                      Text(
                        tr(context, headline),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.65,
                          shadows: [
                            Shadow(blurRadius: 10, color: Color(0xff171029)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        recording
                            ? '${(elapsed ~/ 60).toString().padLeft(2, '0')}:${(elapsed % 60).toString().padLeft(2, '0')}'
                            : tr(context, 'Speak naturally in any language.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xffebe2ff),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_voiceError case final error?)
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 12, 13, 0),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    tr(context, error),
                    style: const TextStyle(
                      color: Color(0xff9f324d),
                      fontSize: 12,
                    ),
                  ),
                  if (_voice.canRetry)
                    TextButton(
                      onPressed: () => _process(() => _voice.retry(_projects)),
                      child: Text(tr(context, 'Retry')),
                    ),
                  IconButton(
                    tooltip: tr(context, 'Dismiss'),
                    onPressed: () => setState(() {
                      _voiceError = null;
                      _voice.discard();
                    }),
                    icon: const Icon(Icons.close, size: 17),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 5,
              children: [
                const Text(
                  'Italiano  ·  English  ·  مصري',
                  style: TextStyle(
                    color: slate,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (recording)
                  TextButton(
                    onPressed: _cancelCapture,
                    child: Text(tr(context, 'Cancel')),
                  )
                else
                  TextButton.icon(
                    onPressed: _stage != CaptureStage.idle
                        ? null
                        : () {
                            _voice.discard();
                            setState(() => _voiceError = null);
                            _review(
                              CaptureResult.demo(_projects, DateTime.now()),
                              sample: true,
                            );
                          },
                    icon: const Icon(
                      Icons.play_circle_outline_rounded,
                      size: 16,
                    ),
                    label: Text(tr(context, 'Try a sample')),
                    style: TextButton.styleFrom(
                      textStyle: const TextStyle(
                        fontFamily: 'Manrope',
                        fontFamilyFallback: ['Noto Sans Arabic'],
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _taskPanel(String title, Iterable<Task> source) {
    final tasks = source
        .where(
          (task) => switch (_filter) {
            TaskFilter.all => true,
            TaskFilter.open => !task.done,
            TaskFilter.completed => task.done,
          },
        )
        .toList();

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(19, 16, 17, 7),
            child: Row(
              children: [
                Expanded(child: Text(tr(context, title), style: subheading)),
                IconButton.outlined(
                  tooltip: tr(context, 'New task'),
                  onPressed: _editTask,
                  icon: const Icon(Icons.add_rounded, color: accent, size: 20),
                  style: IconButton.styleFrom(
                    side: const BorderSide(color: border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(19, 2, 19, 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final (label, filter) in [
                  ('All', TaskFilter.all),
                  ('Open', TaskFilter.open),
                  ('Completed', TaskFilter.completed),
                ])
                  ChoiceChip(
                    label: Text(tr(context, label)),
                    selected: _filter == filter,
                    showCheckmark: false,
                    selectedColor: const Color(0xffeee8ff),
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: _filter == filter ? Colors.transparent : border,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    labelStyle: TextStyle(
                      color: _filter == filter ? accent : slate,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  const Icon(Icons.checklist_rounded, color: accent, size: 32),
                  const SizedBox(height: 8),
                  Text(
                    tr(context, 'No tasks here yet'),
                    style: const TextStyle(color: slate),
                  ),
                ],
              ),
            )
          else
            for (var index = 0; index < tasks.length; index++) ...[
              _taskRow(tasks[index]),
              if (index < tasks.length - 1)
                const Divider(height: 1, indent: 18, endIndent: 18),
            ],
          const SizedBox(height: 5),
        ],
      ),
    );
  }

  Widget _taskRow(Task task) {
    final project = _project(task.draft.projectId);
    final color = project == null ? slate : Color(project.color);
    final date = task.date;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: tr(context, task.done ? 'Mark open' : 'Mark complete'),
            onPressed: () => _toggle(task),
            icon: Icon(
              task.done
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: task.done ? accent : const Color(0xffb6afc6),
              size: 22,
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: () => _editTask(task),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.draft.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        decoration: task.done
                            ? TextDecoration.lineThrough
                            : null,
                        color: task.done ? slate : ink,
                      ),
                    ),
                    const SizedBox(height: 5),
                    _projectTag(project?.name ?? tr(context, 'Inbox'), color),
                  ],
                ),
              ),
            ),
          ),
          if (date != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!_isToday(date))
                    Text(
                      dayLabel(context, date),
                      maxLines: 1,
                      style: const TextStyle(fontSize: 10, color: slate),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        task.draft.scheduled != null
                            ? Icons.schedule_rounded
                            : task.draft.due != null
                            ? Icons.flag_outlined
                            : Icons.notifications_none_rounded,
                        size: 12,
                        color: slate,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        timeLabel(context, date),
                        style: const TextStyle(
                          color: slate,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          PopupMenuButton<String>(
            tooltip: tr(context, 'Edit task'),
            icon: const Icon(Icons.more_horiz_rounded, color: slate, size: 19),
            onSelected: (choice) =>
                choice == 'edit' ? _editTask(task) : _deleteTask(task),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'edit',
                child: Text(tr(context, 'Edit task')),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Text(tr(context, 'Delete')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _projectTag(String name, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(radius: 3, backgroundColor: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Color.lerp(color, ink, .23),
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _projectQuickView() => Panel(
    padding: const EdgeInsets.fromLTRB(16, 9, 15, 11),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr(context, 'Projects'),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
            TextButton(
              onPressed: () => _navigate(Page.projects),
              child: Text(tr(context, 'View all')),
            ),
          ],
        ),
        for (final project in _projects.take(3))
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              _navigate(Page.projects);
              setState(() => _projectId = project.id);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 4,
                    backgroundColor: Color(project.color),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      project.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '${_openCount(project)}',
                    style: const TextStyle(fontSize: 11, color: slate),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  int _openCount(Project project) => _tasks
      .where((task) => !task.done && task.draft.projectId == project.id)
      .length;

  Widget _inbox() => _pageContent(
    tr(context, 'Inbox'),
    _taskPanel('Inbox', _tasks.where((task) => task.draft.projectId == null)),
  );

  Widget _calendar() {
    void move(int delta) => setState(
      () => _day = DateTime(_day.year, _day.month, _day.day + delta),
    );
    final tasks = _tasks.where(
      (task) => [
        task.draft.scheduled,
        task.draft.due,
        task.draft.reminder,
      ].any((date) => DateUtils.isSameDay(date, _day)),
    );
    return _pageContent(
      tr(context, 'Calendar'),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Panel(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: tr(context, 'Previous day'),
                      onPressed: () => move(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Text(
                      dayLabel(context, _day),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    IconButton(
                      tooltip: tr(context, 'Next day'),
                      onPressed: () => move(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _day,
                      firstDate: DateTime(_now.year - 20),
                      lastDate: DateTime(_now.year + 20),
                    );
                    if (mounted && picked != null) {
                      setState(() => _day = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text(tr(context, 'Select date')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _taskPanel('Your tasks', tasks),
        ],
      ),
    );
  }

  Widget _projectPage() {
    final selected = _project(_projectId);
    if (selected != null) {
      return _pageContent(
        selected.name,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => setState(() => _projectId = null),
                icon: const BackButtonIcon(),
                label: Text(tr(context, 'All projects')),
              ),
            ),
            const SizedBox(height: 8),
            _taskPanel(
              'Your tasks',
              _tasks.where((task) => task.draft.projectId == selected.id),
            ),
          ],
        ),
      );
    }

    return _pageContent(
      tr(context, 'Projects'),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_projects.isEmpty)
            Panel(child: Center(child: Text(tr(context, 'No projects yet')))),
          for (final project in _projects)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Panel(
                onTap: () => setState(() => _projectId = project.id),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: Color(project.color)
                          .withValues(alpha: .12),
                      child: Icon(
                        Icons.folder_outlined,
                        color: Color(project.color),
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            project.name,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          if (project.aliases.isNotEmpty)
                            Text(
                              project.aliases.join(' · '),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: slate,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      tr(
                        context,
                        '{count} open',
                      ).replaceFirst('{count}', '${_openCount(project)}'),
                      style: const TextStyle(color: slate, fontSize: 12),
                    ),
                    PopupMenuButton<String>(
                      tooltip: tr(context, 'Edit project'),
                      icon: const Icon(Icons.more_horiz_rounded, color: slate),
                      onSelected: (value) => value == 'edit'
                          ? _editProject(project)
                          : _deleteProject(project),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(tr(context, 'Edit project')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(tr(context, 'Delete')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      action: FilledButton.icon(
        onPressed: _editProject,
        icon: const Icon(Icons.add, size: 19),
        label: Text(tr(context, 'New project')),
      ),
    );
  }

  Widget _pageContent(String title, Widget content, {Widget? action}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(title, style: heading),
          ?action,
        ],
      ),
      const SizedBox(height: 20),
      content,
    ],
  );
}

const heading = TextStyle(
  fontSize: 36,
  height: 1.18,
  fontWeight: FontWeight.w800,
  letterSpacing: -1.5,
);
const subheading = TextStyle(
  fontSize: 19,
  fontWeight: FontWeight.w800,
  letterSpacing: -.55,
);

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.outline = border,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color outline;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: BorderSide(color: outline),
    );
    return Material(
      color: Colors.white,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}
