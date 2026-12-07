import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'strings.dart';

Future<bool> confirmDelete(
  BuildContext context,
  String title, [
  String? detail,
]) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, title)),
        content: detail == null ? null : Text(tr(context, detail)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, 'Delete')),
          ),
        ],
      ),
    ) ??
    false;

Future<List<Draft>?> editDrafts(
  BuildContext context,
  List<Project> projects,
  List<Draft> drafts, {
  String? transcript,
  bool sample = false,
  bool editing = false,
}) => showDialog<List<Draft>>(
  context: context,
  builder: (context) => _DraftDialog(
    projects: projects,
    drafts: drafts,
    transcript: transcript,
    sample: sample,
    editing: editing,
  ),
);

class _DraftDialog extends StatefulWidget {
  const _DraftDialog({
    required this.projects,
    required this.drafts,
    required this.transcript,
    required this.sample,
    required this.editing,
  });

  final List<Project> projects;
  final List<Draft> drafts;
  final String? transcript;
  final bool sample;
  final bool editing;

  @override
  State<_DraftDialog> createState() => _DraftDialogState();
}

class _DraftDialogState extends State<_DraftDialog> {
  late final _drafts = [...widget.drafts];
  late final _selected = List.filled(_drafts.length, true);
  final _form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final review = widget.transcript != null;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
      title: Text(
        tr(
          context,
          review ? 'Review tasks' : (widget.editing ? 'Edit task' : 'New task'),
        ),
      ),
      content: SizedBox(
        width: 575,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.transcript case final transcript?) ...[
                  Text(
                    tr(
                      context,
                      widget.sample ? 'Sample transcript' : 'Transcript',
                    ),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(transcript),
                  const SizedBox(height: 18),
                ],
                for (var index = 0; index < _drafts.length; index++)
                  _DraftFields(
                    draft: _drafts[index],
                    projects: widget.projects,
                    enabled: _selected[index],
                    onSelect: review
                        ? (selected) =>
                              setState(() => _selected[index] = selected)
                        : null,
                    onChanged: (draft) => _drafts[index] = draft,
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, 'Cancel')),
        ),
        FilledButton(
          onPressed: !_selected.contains(true)
              ? null
              : () {
                  if (!_form.currentState!.validate()) return;
                  Navigator.pop(context, [
                    for (var index = 0; index < _drafts.length; index++)
                      if (_selected[index]) _drafts[index],
                  ]);
                },
          child: Text(tr(context, review ? 'Save tasks' : 'Save')),
        ),
      ],
    );
  }
}

class _DraftFields extends StatefulWidget {
  const _DraftFields({
    required this.draft,
    required this.projects,
    required this.enabled,
    required this.onChanged,
    required this.onSelect,
  });

  final Draft draft;
  final List<Project> projects;
  final bool enabled;
  final ValueChanged<Draft> onChanged;
  final ValueChanged<bool>? onSelect;

  @override
  State<_DraftFields> createState() => _DraftFieldsState();
}

class _DraftFieldsState extends State<_DraftFields> {
  late final _text = TextEditingController(text: widget.draft.title);
  late String? _projectId =
      widget.projects.any((p) => p.id == widget.draft.projectId)
      ? widget.draft.projectId
      : null;
  late final _dates = <String, DateTime?>{
    'Deadline': widget.draft.due,
    'Scheduled': widget.draft.scheduled,
    'Reminder': widget.draft.reminder,
  };
  late String _note = widget.draft.note;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(
    Draft(
      title: _text.text,
      projectId: _projectId,
      due: _dates['Deadline'],
      scheduled: _dates['Scheduled'],
      reminder: _dates['Reminder'],
      note: _note,
    ),
  );

  Future<void> _pick(String field) async {
    final initial = _dates[field] ?? DateTime.now();
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year - 20),
      lastDate: DateTime(initial.year + 20),
    );
    if (!mounted || selectedDate == null) return;
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted || selectedTime == null) return;
    setState(() {
      _dates[field] = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
        selectedTime.hour,
        selectedTime.minute,
      );
      _note = '';
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xffe6e5f0)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (widget.onSelect case final onSelect?)
              Checkbox(
                value: widget.enabled,
                onChanged: (value) => onSelect(value ?? false),
              ),
            Expanded(
              child: TextFormField(
                controller: _text,
                enabled: widget.enabled,
                decoration: InputDecoration(
                  labelText: tr(context, 'Task title'),
                ),
                onChanged: (_) => _emit(),
                validator: (value) =>
                    widget.enabled && (value ?? '').trim().isEmpty
                    ? tr(context, 'Enter a name.')
                    : null,
                maxLength: 240,
                buildCounter: (
                  _, {
                  required currentLength,
                  required isFocused,
                  maxLength,
                }) => null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _projectId ?? '',
          decoration: InputDecoration(labelText: tr(context, 'Project')),
          isExpanded: true,
          items: [
            DropdownMenuItem(value: '', child: Text(tr(context, 'Inbox'))),
            ...widget.projects.map(
              (p) => DropdownMenuItem(value: p.id, child: Text(p.name)),
            ),
          ],
          onChanged: !widget.enabled
              ? null
              : (value) {
                  _projectId = value == '' ? null : value;
                  _emit();
                },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final entry in _dates.entries)
              InputChip(
                avatar: Icon(switch (entry.key) {
                  'Reminder' => Icons.notifications_none_rounded,
                  'Deadline' => Icons.flag_outlined,
                  _ => Icons.calendar_today_outlined,
                }, size: 15),
                label: Text(
                  entry.value == null
                      ? tr(context, entry.key)
                      : '${tr(context, entry.key)} · ${dateTimeLabel(context, entry.value!)}',
                ),
                onPressed: widget.enabled ? () => _pick(entry.key) : null,
                deleteButtonTooltipMessage: tr(context, 'Clear'),
                onDeleted: !widget.enabled || entry.value == null
                    ? null
                    : () {
                        setState(() => _dates[entry.key] = null);
                        _emit();
                      },
              ),
          ],
        ),
        if (_note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _note == 'review_time'
                  ? tr(context, 'Review the date or time.')
                  : _note,
              style: const TextStyle(color: Color(0xffa0591a)),
            ),
          ),
      ],
    ),
  );
}

Future<Project?> editProject(
  BuildContext context,
  List<Project> projects, [
  Project? project,
]) => showDialog<Project>(
  context: context,
  builder: (context) => _ProjectDialog(projects: projects, project: project),
);

class _ProjectDialog extends StatefulWidget {
  const _ProjectDialog({required this.projects, this.project});

  final List<Project> projects;
  final Project? project;

  @override
  State<_ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends State<_ProjectDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.project?.name ?? '');
  late final _aliases = TextEditingController(
    text: widget.project?.aliases.join(', ') ?? '',
  );
  late int _color =
      widget.project?.color ??
      projectColors[widget.projects.length % projectColors.length];

  @override
  void dispose() {
    _name.dispose();
    _aliases.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      tr(context, widget.project == null ? 'New project' : 'Edit project'),
    ),
    content: SizedBox(
      width: 425,
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _name,
                maxLength: 100,
                decoration: InputDecoration(
                  labelText: tr(context, 'Project name'),
                ),
                validator: (input) {
                  final name = (input ?? '').trim().toLowerCase();
                  if (name.isEmpty) return tr(context, 'Enter a name.');
                  if (widget.projects.any(
                    (p) =>
                        p.id != widget.project?.id &&
                        p.name.toLowerCase() == name,
                  )) {
                    return tr(context, 'Name is already in use.');
                  }
                  return null;
                },
              ),
              TextField(
                controller: _aliases,
                maxLines: 2,
                maxLength: 800,
                decoration: InputDecoration(
                  labelText: tr(context, 'Aliases, separated by commas'),
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final color in projectColors)
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _color = color),
                      child: CircleAvatar(
                        radius: 15,
                        backgroundColor: Color(color),
                        child: color == _color
                            ? const Icon(
                                Icons.check,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr(context, 'Cancel')),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          final aliases = _aliases.text
              .split(RegExp('[,،]'))
              .map((alias) => alias.trim())
              .where((alias) => alias.isNotEmpty)
              .toSet()
              .take(25)
              .map((alias) => alias.characters.take(100).join())
              .toList();
          Navigator.pop(
            context,
            Project(
              widget.project?.id ??
                  DateTime.now().microsecondsSinceEpoch.toString(),
              _name.text.trim(),
              _color,
              aliases,
            ),
          );
        },
        child: Text(tr(context, 'Save')),
      ),
    ],
  );
}
