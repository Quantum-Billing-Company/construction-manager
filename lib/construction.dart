import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// The amount a client holds back from an invoice [total] at [pct] percent.
double retentionOf(double total, double pct) {
  if (total <= 0 || pct <= 0) return 0;
  return r2(total * pct.clamp(0, 100) / 100);
}

/// A Saudi or resident ID passes the Luhn-style check of the National
/// Information Center.
bool validSaudiIdChecksum(String id) {
  if (!RegExp(r'^[12]\d{9}$').hasMatch(id)) return false;
  var sum = 0;
  for (var i = 0; i < 10; i++) {
    var d = int.parse(id[i]);
    if (i.isEven) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 == 0;
}

/// A Saudi VAT registration number: 15 digits that start and end with 3.
bool validSaudiVat(String? v) => RegExp(r'^3\d{13}3$').hasMatch((v ?? '').trim());

DateTime _at(DateTime day, String hhmm) {
  final parts = hhmm.split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return DateTime(day.year, day.month, day.day, h, m);
}

/// Whether [start]..[start]+[minutes] falls on the staff member's working day and hours.
bool withinHours(Staff s, DateTime start, int minutes) {
  if (!s.days.contains(start.weekday)) return false;
  final from = _at(start, s.from);
  var to = _at(start, s.to);
  if (!to.isAfter(from)) to = to.add(const Duration(days: 1)); // hours past midnight
  final end = start.add(Duration(minutes: minutes));
  return !start.isBefore(from) && !end.isAfter(to);
}

/// The engineer of a new record: the company's engineer in single-engineer mode.
Future<Staff?> defaultEngineer() async {
  final list = await Db.engineers();
  if (list.isEmpty) return null;
  return list.where((d) => d.id == app.engineerId).firstOrNull ?? list.first;
}

/// Days left until [end] (negative when past), or null without an end date.
int? daysLeft(DateTime? end, [DateTime? now]) {
  if (end == null) return null;
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  return DateTime(end.year, end.month, end.day).difference(today).inDays;
}

/// Planned percent of the time between [start] and [end] that has passed on
/// [now], to compare with the real progress; null without both dates.
double? plannedProgress(DateTime? start, DateTime? end, [DateTime? now]) {
  if (start == null || end == null || !end.isAfter(start)) return null;
  final n = now ?? DateTime.now();
  final total = end.difference(start).inHours;
  final gone = n.difference(start).inHours;
  return (gone / total * 100).clamp(0, 100).toDouble();
}

/// Units used on bills of quantities, in the print language's words.
const units = ['unit_m', 'unit_m2', 'unit_m3', 'unit_kg', 'unit_ton', 'unit_no', 'unit_ls', 'unit_day', 'unit_trip'];

/// Tests and inspections most projects need; the company's own most used come first.
const commonTests = [
  'Concrete cube test (7 days)', 'Concrete cube test (28 days)', 'Slump test', 'Soil compaction test',
  'Plate load test', 'Soil investigation', 'Rebar tensile test', 'Block compressive test', 'Asphalt core test',
  'Water test', 'Pressure test (plumbing)', 'Insulation resistance test',
];
const commonInspections = [
  'Excavation & levels', 'Foundation rebar', 'Column rebar', 'Slab rebar before pour', 'Formwork', 'Blockwork',
  'Waterproofing', 'Plastering', 'Electrical first fix', 'Plumbing first fix', 'HVAC ducts', 'Fire fighting',
  'Municipality inspection', 'Civil defense inspection', 'Final handover inspection',
];
