import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:construction_manager/booking.dart';
import 'package:construction_manager/models.dart';

void main() {
  setUpAll(() => initializeDateFormatting());

  // No settings loaded: Arabic is the default language and the built-in
  // message wording is used.
  test('confirmation and reminder fill every field', () {
    final a = Appointment(
      start: DateTime(2026, 12, 9, 16, 5),
      name: 'Ali',
      phone: '0500000000',
      title: 'Slab pour level 2',
      staffName: 'Sara',
      projectName: 'Villa Al Nakheel',
      kind: 'inspection',
    );
    final confirm = bookingMessage(a);
    final remind = bookingMessage(a, reminder: true);
    for (final m in [confirm, remind]) {
      expect(m, contains('Ali'));
      expect(m, contains('2026/12/09'));
      expect(m, contains('16:05'));
      expect(m, contains('Slab pour level 2'));
      expect(m, contains('Sara'));
      expect(m, contains('Villa Al Nakheel'));
      expect(m, isNot(contains('{')));
      expect(m, isNot(contains('kind_')));
    }
    expect(confirm, isNot(remind));
  });

  test('a booking without a title, engineer or project leaves no gaps', () {
    final m = bookingMessage(Appointment(start: DateTime(2026, 1, 2, 9), name: 'Mona'));
    expect(m, isNot(contains('{')));
    expect(m, isNot(contains('  ')));
    expect(m, isNot(endsWith(' ')));
  });

  test('appointment end time and map round trip', () {
    final a = Appointment(
        start: DateTime(2026, 12, 9, 23, 30),
        minutes: 45,
        name: 'X',
        staffId: 2,
        projectId: 4,
        title: 'Handover walk',
        reminded: true,
        kind: 'handover');
    expect(a.end, DateTime(2026, 12, 10, 0, 15));
    final b = Appointment.fromMap({...a.toMap(), 'id': 5, 'project_name': 'Tower A'});
    expect(b.id, 5);
    expect(b.minutes, 45);
    expect(b.staffId, 2);
    expect(b.projectId, 4);
    expect(b.projectName, 'Tower A');
    expect(b.title, 'Handover walk');
    expect(b.reminded, isTrue);
    expect(b.status, 'booked');
    expect(b.kind, 'handover');
    expect(b.open, isTrue);
    expect(Appointment.fromMap({'start': '2026-01-01T08:00:00.000'}).kind, 'site_visit');
  });

  test('a sale line keeps its staff member and commission rate', () {
    final it = SaleItem(name: 'Site supervision', qty: 1, price: 50, cost: 0, staffId: 3, commissionPct: 12.5);
    final back = SaleItem.fromMap({...it.toMap(), 'staff_name': 'Sara'});
    expect(back.staffId, 3);
    expect(back.commissionPct, 12.5);
    expect(back.staffName, 'Sara');
  });
}
