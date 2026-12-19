import 'package:intl/intl.dart';

import 'app_state.dart';
import 'models.dart';

String timeText(DateTime d) => DateFormat('HH:mm', 'en').format(d);

/// The confirmation or reminder text for [a], from the company's own wording
/// in Settings or the built-in one.
/// Fields: {name} {store} {date} {time} {service} {project} {kind}.
String bookingMessage(Appointment a, {bool reminder = false}) {
  final key = reminder ? 'remind_msg' : 'booking_msg';
  final template = app.get(key).isEmpty ? tr(key) : app.get(key);
  final service = [
    if ((a.title ?? '').isNotEmpty) a.title!,
    if ((a.staffName ?? '').isNotEmpty) '${tr('with_staff')} ${a.staffName}',
  ].join(' ');
  return template
      .replaceAll('{name}', a.name)
      .replaceAll('{store}', app.storeName.isEmpty ? tr('app') : app.storeName)
      .replaceAll('{date}', app.date(a.start))
      .replaceAll('{time}', timeText(a.start))
      .replaceAll('{service}', service)
      .replaceAll('{project}', a.projectName ?? '')
      .replaceAll('{kind}', tr('kind_${a.kind}'))
      .replaceAll(RegExp(r' {2,}'), ' ')
      .trim();
}

String bookingSubject(Appointment a) =>
    '${app.storeName.isEmpty ? tr('app') : app.storeName} - ${tr('kind_${a.kind}')} ${app.date(a.start)} ${timeText(a.start)}';
