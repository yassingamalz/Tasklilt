import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

String tr(BuildContext context, String text) {
  final language = Localizations.localeOf(context).languageCode;
  final translations = _translations[text];
  return switch (language) {
    'it' => translations?.$1 ?? text,
    'ar' => translations?.$2 ?? text,
    _ => text,
  };
}

String dayLabel(BuildContext context, DateTime date) =>
    DateFormat.MMMEd(Localizations.localeOf(context).languageCode).format(date);

String timeLabel(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat:
          Localizations.localeOf(context).languageCode == 'it',
    );

String dateTimeLabel(BuildContext context, DateTime date) =>
    '${dayLabel(context, date)} · ${timeLabel(context, date)}';

const _translations = {
  'Home': ('Home', 'الرئيسية'),
  'Inbox': ('In arrivo', 'الوارد'),
  'Calendar': ('Calendario', 'التقويم'),
  'Projects': ('Progetti', 'المشاريع'),
  'Workspace': ('Area di lavoro', 'مساحة العمل'),
  'Language': ('Lingua', 'اللغة'),
  'Good morning': ('Buongiorno', 'صباح الخير'),
  'Good afternoon': ('Buon pomeriggio', 'نهارك سعيد'),
  'Good evening': ('Buonasera', 'مساء الخير'),
  'You have {count} open tasks today.': (
    'Hai {count} attività aperte oggi.',
    'عندك {count} مهام مفتوحة النهارده.',
  ),
  'Today': ('Oggi', 'النهارده'),
  'Upcoming': ('In programma', 'القادمة'),
  'Overdue': ('Scadute', 'متأخرة'),
  "Today's tasks": ('Attività di oggi', 'مهام النهارده'),
  'Upcoming tasks': ('Prossime attività', 'المهام القادمة'),
  'Overdue tasks': ('Attività scadute', 'المهام المتأخرة'),
  'All': ('Tutte', 'الكل'),
  'Open': ('Aperte', 'مفتوحة'),
  'Completed': ('Completate', 'مكتملة'),
  'New task': ('Nuova attività', 'مهمة جديدة'),
  'Edit task': ('Modifica attività', 'تعديل المهمة'),
  'Task title': ('Titolo attività', 'عنوان المهمة'),
  'Project': ('Progetto', 'المشروع'),
  'New project': ('Nuovo progetto', 'مشروع جديد'),
  'Edit project': ('Modifica progetto', 'تعديل المشروع'),
  'Project name': ('Nome progetto', 'اسم المشروع'),
  'Aliases, separated by commas': (
    'Alias separati da virgole',
    'الأسماء البديلة مفصولة بفواصل',
  ),
  'Name is already in use.': ('Nome già in uso.', 'الاسم مستخدم بالفعل.'),
  'Enter a name.': ('Inserisci un nome.', 'اكتب اسمًا.'),
  'No projects yet': ('Ancora nessun progetto', 'مفيش مشاريع لسه'),
  'No tasks here yet': ('Qui non ci sono attività', 'مفيش مهام هنا لسه'),
  'Unscheduled': ('Senza data', 'بدون تاريخ'),
  'Select date': ('Seleziona data', 'اختار تاريخ'),
  'Previous day': ('Giorno precedente', 'اليوم السابق'),
  'Next day': ('Giorno successivo', 'اليوم التالي'),
  'View all': ('Vedi tutti', 'عرض الكل'),
  'All projects': ('Tutti i progetti', 'كل المشاريع'),
  '{count} open': ('{count} aperte', '{count} مفتوحة'),
  'Mark complete': ('Segna come completata', 'علّم كمكتملة'),
  'Mark open': ('Riapri attività', 'إعادة فتح المهمة'),
  'Voice capture': ('Cattura vocale', 'التقاط صوتي'),
  'Tap to speak': ('Tocca per parlare', 'اضغط واتكلم'),
  'Speak naturally in any language.': (
    'Parla in modo naturale, in qualsiasi lingua.',
    'اتكلم بطبيعتك بأي لغة.',
  ),
  'Try a sample': ('Prova un esempio', 'جرّب مثال'),
  'Arabic': ('Arabo', 'عربي'),
  'Recording': ('Registrazione', 'جاري التسجيل'),
  'Stop recording': ('Ferma registrazione', 'إيقاف التسجيل'),
  'Processing audio': ('Elaborazione audio', 'جاري معالجة الصوت'),
  'Retry': ('Riprova', 'حاول تاني'),
  'Microphone access is needed to record.': (
    'Consenti l’accesso al microfono per registrare.',
    'اسمح باستخدام الميكروفون للتسجيل.',
  ),
  'The microphone did not capture audio.': (
    'Il microfono non ha rilevato audio.',
    'الميكروفون مسجّلش صوت.',
  ),
  'Live voice needs a Cohere key on the server. Try a sample below.': (
    'La voce richiede una chiave Cohere sul server. Puoi provare l’esempio.',
    'الصوت المباشر محتاج مفتاح Cohere على السيرفر. جرّب المثال.',
  ),
  'Unable to process the recording. Try again.': (
    'Impossibile elaborare la registrazione. Riprova.',
    'معرفناش نعالج التسجيل. حاول تاني.',
  ),
  'No tasks were found in this recording.': (
    'La registrazione non contiene attività riconosciute.',
    'ملقيناش مهام في التسجيل ده.',
  ),
  'Review tasks': ('Rivedi attività', 'راجع المهام'),
  'Sample transcript': ('Trascrizione di esempio', 'نص تجريبي'),
  'Transcript': ('Trascrizione', 'النص'),
  'Review the date or time.': (
    'Controlla la data o l’orario.',
    'راجع التاريخ أو الوقت.',
  ),
  'Deadline': ('Scadenza', 'الموعد النهائي'),
  'Scheduled': ('Pianificata', 'مجدولة'),
  'Reminder': ('Promemoria', 'تذكير'),
  'Reminder due': ('Promemoria in scadenza', 'موعد التذكير'),
  'Open task': ('Apri attività', 'افتح المهمة'),
  'Clear': ('Rimuovi', 'مسح'),
  'Save': ('Salva', 'حفظ'),
  'Save tasks': ('Salva attività', 'احفظ المهام'),
  'Tasks saved': ('Attività salvate', 'تم حفظ المهام'),
  'Cancel': ('Annulla', 'إلغاء'),
  'Delete': ('Elimina', 'حذف'),
  'Delete task?': ('Eliminare l’attività?', 'تحذف المهمة؟'),
  'Delete project?': ('Eliminare il progetto?', 'تحذف المشروع؟'),
  'Its tasks will move to Inbox.': (
    'Le sue attività verranno spostate in In arrivo.',
    'مهامه هتتنقل للوارد.',
  ),
  'Storage could not be opened.': (
    'Impossibile aprire l’archivio locale.',
    'مقدرناش نفتح التخزين المحلي.',
  ),
  'The change could not be saved.': (
    'Impossibile salvare la modifica.',
    'مقدرناش نحفظ التعديل.',
  ),
  'Notification could not be updated.': (
    'Impossibile aggiornare la notifica.',
    'مقدرناش نحدّث الإشعار.',
  ),
  'Dismiss': ('Chiudi', 'إغلاق'),
  'Sample workspace': ('Area di lavoro di esempio', 'مساحة عمل تجريبية'),
  'Your tasks': ('Le tue attività', 'مهامك'),
};
