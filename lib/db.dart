import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

double r2(num v) => (v * 100).roundToDouble() / 100;

/// All data lives in one local SQLite file. Nothing leaves the device.
class Db {
  Db._();
  static Database? _db;
  static const _name = 'quantum_construction.db';

  /// Set at start-up on Windows (lib/windows_data.dart) and in tests; null uses sqflite's folder.
  static String? overridePath;

  static Future<String> path() async => overridePath ?? p.join(await getDatabasesPath(), _name);

  static Future<Database> get db async => _db ??= await _open();

  static Future<Database> _open() async {
    return openDatabase(await path(), version: 1, onCreate: (d, v) async {
      final b = d.batch();
      for (final sql in schema) {
        b.execute(sql);
      }
      await b.commit(noResult: true);
    });
  }

  /// The whole database, version 1.
  static const schema = [
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)',
    // Materials, equipment hire and services; services do not track stock.
    '''CREATE TABLE products(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, barcode TEXT, category TEXT,
        price REAL NOT NULL DEFAULT 0, cost REAL NOT NULL DEFAULT 0, stock REAL NOT NULL DEFAULT 0,
        unit TEXT, low_stock REAL NOT NULL DEFAULT 0, track_stock INTEGER NOT NULL DEFAULT 1,
        active INTEGER NOT NULL DEFAULT 1)''',
    'CREATE INDEX idx_products_barcode ON products(barcode)',
    // Clients (C), suppliers (S) and subcontractors (B).
    '''CREATE TABLE parties(
        id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, name TEXT NOT NULL,
        phone TEXT, email TEXT, address TEXT, note TEXT, balance REAL NOT NULL DEFAULT 0,
        code TEXT, national_id TEXT, cr_no TEXT, vat_no TEXT, contact TEXT, trade TEXT,
        retention REAL NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_parties_kind ON parties(kind, name)',
    '''CREATE TABLE projects(
        id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, name TEXT NOT NULL, party_id INTEGER,
        location TEXT, type TEXT NOT NULL DEFAULT 'residential', status TEXT NOT NULL DEFAULT 'planning',
        manager_id INTEGER, start TEXT, end_date TEXT, contract_value REAL NOT NULL DEFAULT 0,
        progress REAL NOT NULL DEFAULT 0, permit_no TEXT, note TEXT)''',
    'CREATE INDEX idx_projects_party ON projects(party_id)',
    '''CREATE TABLE sales(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER,
        subtotal REAL NOT NULL, discount REAL NOT NULL DEFAULT 0, tax REAL NOT NULL DEFAULT 0,
        total REAL NOT NULL, paid REAL NOT NULL, method TEXT, note TEXT,
        voided INTEGER NOT NULL DEFAULT 0, service REAL NOT NULL DEFAULT 0,
        staff_id INTEGER, project_id INTEGER, retention REAL NOT NULL DEFAULT 0,
        retention_released INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_sales_date ON sales(date)',
    'CREATE INDEX idx_sales_project ON sales(project_id)',
    '''CREATE TABLE sale_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, qty REAL NOT NULL, price REAL NOT NULL, cost REAL NOT NULL,
        staff_id INTEGER, commission_pct REAL NOT NULL DEFAULT 0)''',
    // Signed ZATCA documents: the invoice (388) of a sale, and the credit
    // note (381) issued when a signed sale is voided.
    '''CREATE TABLE zatca_docs(
        id INTEGER PRIMARY KEY AUTOINCREMENT, sale_id INTEGER NOT NULL, type TEXT NOT NULL,
        uuid TEXT NOT NULL, icv INTEGER NOT NULL, hash TEXT NOT NULL, qr TEXT NOT NULL,
        xml TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'pending', message TEXT, created TEXT NOT NULL)''',
    '''CREATE TABLE staff(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT,
        commission REAL NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1,
        role TEXT NOT NULL DEFAULT 'engineer', specialty TEXT, license TEXT, rate REAL NOT NULL DEFAULT 0,
        days TEXT, hours_from TEXT, hours_to TEXT)''',
    '''CREATE TABLE appointments(
        id INTEGER PRIMARY KEY AUTOINCREMENT, start TEXT NOT NULL, minutes INTEGER NOT NULL DEFAULT 60,
        party_id INTEGER, name TEXT NOT NULL, phone TEXT, email TEXT, title TEXT, staff_id INTEGER,
        project_id INTEGER, status TEXT NOT NULL DEFAULT 'booked', note TEXT, reminded INTEGER NOT NULL DEFAULT 0,
        kind TEXT NOT NULL DEFAULT 'site_visit')''',
    'CREATE INDEX idx_appointments_start ON appointments(start)',
    '''CREATE TABLE site_reports(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, project_id INTEGER NOT NULL,
        staff_id INTEGER, appointment_id INTEGER, weather TEXT, work_done TEXT, materials TEXT, issues TEXT,
        safety TEXT, plan TEXT, next_visit TEXT, workers REAL, engineers REAL, equipment REAL, hours REAL,
        temp REAL, concrete REAL, progress REAL)''',
    'CREATE INDEX idx_reports_project ON site_reports(project_id, date)',
    'CREATE INDEX idx_reports_date ON site_reports(date)',
    '''CREATE TABLE quotations(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER NOT NULL,
        project_id INTEGER, staff_id INTEGER, title TEXT, note TEXT, valid_days INTEGER NOT NULL DEFAULT 30,
        status TEXT NOT NULL DEFAULT 'draft', discount REAL NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_quotes_party ON quotations(party_id, date)',
    '''CREATE TABLE quote_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, quote_id INTEGER NOT NULL, description TEXT NOT NULL,
        unit TEXT, qty REAL NOT NULL DEFAULT 1, rate REAL NOT NULL DEFAULT 0, note TEXT)''',
    '''CREATE TABLE work_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, unit TEXT, rate REAL NOT NULL DEFAULT 0,
        category TEXT, description TEXT, active INTEGER NOT NULL DEFAULT 1)''',
    '''CREATE TABLE inspections(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, project_id INTEGER NOT NULL,
        staff_id INTEGER, report_id INTEGER, kind TEXT NOT NULL DEFAULT 'test', name TEXT NOT NULL,
        location TEXT, status TEXT NOT NULL DEFAULT 'requested', result TEXT, result_date TEXT)''',
    'CREATE INDEX idx_inspections_project ON inspections(project_id, date)',
    '''CREATE TABLE purchases(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER,
        total REAL NOT NULL, paid REAL NOT NULL, note TEXT, project_id INTEGER)''',
    '''CREATE TABLE purchase_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT, purchase_id INTEGER NOT NULL, product_id INTEGER,
        name TEXT NOT NULL, qty REAL NOT NULL, cost REAL NOT NULL)''',
    '''CREATE TABLE expenses(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, category TEXT,
        amount REAL NOT NULL, note TEXT, project_id INTEGER)''',
    '''CREATE TABLE payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL, party_id INTEGER NOT NULL,
        amount REAL NOT NULL, note TEXT)''',
  ];

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Replaces the database with [file] (a backup). Returns false if it is not one.
  static Future<bool> restore(File file) async {
    try {
      final test = await openReadOnlyDatabase(file.path);
      final t = await test.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name IN ('sales','projects')");
      await test.close();
      if (t.length < 2) return false;
    } catch (_) {
      return false;
    }
    await close();
    await file.copy(await path());
    return true;
  }

  // ---------- settings ----------
  static Future<Map<String, String>> settings() async {
    final rows = await (await db).query('settings');
    return {for (final r in rows) r['key'] as String: (r['value'] ?? '') as String};
  }

  static Future<void> setSetting(String key, String value) async {
    await (await db).insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- categories ----------
  static Future<List<String>> categories() async {
    final rows = await (await db).query('categories', orderBy: 'name');
    return rows.map((r) => r['name'] as String).toList();
  }

  static Future<void> addCategory(String name) async {
    await (await db).insert('categories', {'name': name}, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  static Future<void> deleteCategory(String name) async {
    await (await db).delete('categories', where: 'name=?', whereArgs: [name]);
  }

  // ---------- products ----------
  static Future<List<Product>> products({String q = '', String? category, bool lowOnly = false}) async {
    final where = <String>['active=1'];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      where.add('(name LIKE ? OR barcode = ?)');
      args.addAll(['%$q%', q]);
    }
    if (category != null) {
      where.add('category=?');
      args.add(category);
    }
    if (lowOnly) where.add('track_stock=1 AND stock<=low_stock');
    final rows = await (await db).query('products', where: where.join(' AND '), whereArgs: args, orderBy: 'name');
    return rows.map(Product.fromMap).toList();
  }

  static Future<Product?> productByBarcode(String code) async {
    final rows = await (await db).query('products', where: 'barcode=? AND active=1', whereArgs: [code], limit: 1);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Ticks when products change outside the products screen (a web import).
  static final productsChanged = ValueNotifier<int>(0);

  static Future<void> saveProduct(Product pr) async {
    final d = await db;
    if (pr.id == null) {
      pr.id = await d.insert('products', pr.toMap());
    } else {
      await d.update('products', pr.toMap(), where: 'id=?', whereArgs: [pr.id]);
    }
    if ((pr.category ?? '').isNotEmpty) await addCategory(pr.category!);
  }

  /// Products are hidden, not deleted, so old invoices keep their lines.
  static Future<void> deleteProduct(int id) async {
    await (await db).update('products', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> adjustStock(int id, double delta) async {
    await (await db).rawUpdate('UPDATE products SET stock=stock+? WHERE id=?', [delta, id]);
  }

  // ---------- parties (clients, suppliers, subcontractors) ----------
  /// Clients are found by name, phone, client number, ID, CR or VAT number.
  static Future<List<Party>> parties(String kind, {String q = '', int limit = 500}) async {
    final rows = await (await db).rawQuery(
        'SELECT * FROM parties WHERE kind=?'
        '${q.isEmpty ? '' : ' AND (name LIKE ? OR phone LIKE ? OR code=? OR national_id LIKE ? OR cr_no LIKE ? OR vat_no LIKE ? OR trade LIKE ?)'}'
        ' ORDER BY name LIMIT $limit',
        q.isEmpty ? [kind] : [kind, '%$q%', '%$q%', q, '$q%', '$q%', '$q%', '%$q%']);
    return rows.map(Party.fromMap).toList();
  }

  static Future<Party?> party(int id) async {
    final rows = await (await db).query('parties', where: 'id=?', whereArgs: [id]);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  /// The next client number: one more than the largest so far.
  static Future<String> nextClientNo() async {
    final r = (await (await db).rawQuery(
            "SELECT MAX(CAST(code AS INTEGER)) m FROM parties WHERE kind='C' AND code GLOB '[0-9]*'"))
        .first;
    return '${((r['m'] as num?)?.toInt() ?? 0) + 1}';
  }

  /// Another client with the same ID, CR or VAT number, if any.
  static Future<Party?> clientByNumber(String number, {int? except}) async {
    final rows = await (await db).query('parties',
        where: "kind='C' AND (national_id=? OR cr_no=? OR vat_no=?) AND id<>?",
        whereArgs: [number, number, number, except ?? -1],
        limit: 1);
    return rows.isEmpty ? null : Party.fromMap(rows.first);
  }

  static Future<int> saveParty(Party pa) async {
    final d = await db;
    if (pa.isClient && (pa.code ?? '').trim().isEmpty) pa.code = await nextClientNo();
    final m = pa.toMap()..remove('balance');
    if (pa.id == null) return pa.id = await d.insert('parties', m);
    await d.update('parties', m, where: 'id=?', whereArgs: [pa.id]);
    return pa.id!;
  }

  /// Deletes a party with no balance and nothing recorded against it.
  static Future<bool> deleteParty(int id) async {
    final d = await db;
    final p = await party(id);
    if (p == null) return true;
    if (p.balance.abs() > 0.004) return false;
    for (final t in ['projects', 'quotations', 'sales', 'purchases']) {
      final n = await d.rawQuery('SELECT 1 FROM $t WHERE party_id=? LIMIT 1', [id]);
      if (n.isNotEmpty) return false;
    }
    await d.delete('parties', where: 'id=?', whereArgs: [id]);
    return true;
  }

  /// Positive balance = the party owes us (client) / we owe them (supplier,
  /// subcontractor).
  static Future<void> addPayment(int partyId, double amount, String note) async {
    final d = await db;
    await d.transaction((t) async {
      await t.insert('payments', {
        'date': DateTime.now().toIso8601String(),
        'party_id': partyId,
        'amount': amount,
        'note': note,
      });
      await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [amount, partyId]);
    });
  }

  static Future<List<Map<String, Object?>>> partyLedger(Party pa) async {
    final d = await db;
    final docs = pa.kind == 'C'
        // What each invoice asks for now: retention still held is not due yet.
        ? await d.rawQuery(
            "SELECT 'sale' AS type, id, date, total-(CASE WHEN retention_released=1 THEN 0 ELSE retention END) AS amount, paid "
            'FROM sales WHERE party_id=? AND voided=0',
            [pa.id])
        : await d.rawQuery(
            "SELECT 'purchase' AS type, id, date, total AS amount, paid FROM purchases WHERE party_id=?", [pa.id]);
    final pays = await d.rawQuery(
        "SELECT 'payment' AS type, id, date, amount, note FROM payments WHERE party_id=?", [pa.id]);
    final all = [...docs, ...pays];
    all.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    return all;
  }

  // ---------- sales ----------
  static Future<int> saveSale(Sale s) async {
    final d = await db;
    return d.transaction((t) async {
      final id = await t.insert('sales', s.toMap()..remove('id'));
      for (final it in s.items) {
        await t.insert('sale_items', {...it.toMap(), 'sale_id': id});
        if (it.productId != null) {
          await t.rawUpdate(
              'UPDATE products SET stock=stock-? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
        }
      }
      final due = r2(s.due);
      if (s.partyId != null && due != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [due, s.partyId]);
      }
      return id;
    });
  }

  /// Voids an invoice: returns its items to stock and reverses any debt.
  static Future<void> voidSale(int id) async {
    final d = await db;
    final s = await sale(id);
    if (s == null || s.voided) return;
    await d.transaction((t) async {
      await t.update('sales', {'voided': 1}, where: 'id=?', whereArgs: [id]);
      for (final it in s.items) {
        if (it.productId != null) {
          await t.rawUpdate(
              'UPDATE products SET stock=stock+? WHERE id=? AND track_stock=1', [it.qty, it.productId]);
        }
      }
      final due = r2(s.due);
      if (s.partyId != null && due != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance-? WHERE id=?', [due, s.partyId]);
      }
    });
  }

  /// Handover: the client now owes the retention held on invoice [id].
  /// Returns false when there is nothing to release.
  static Future<bool> releaseRetention(int id) async {
    final d = await db;
    final s = await sale(id);
    if (s == null || s.voided || s.retentionReleased || s.retention <= 0) return false;
    await d.transaction((t) async {
      await t.update('sales', {'retention_released': 1}, where: 'id=?', whereArgs: [id]);
      if (s.partyId != null) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [r2(s.retention), s.partyId]);
      }
    });
    return true;
  }

  /// Releases the retention of every invoice of [projectId]; returns the amount.
  static Future<double> releaseProjectRetention(int projectId) async {
    final rows = await (await db).query('sales',
        columns: ['id', 'retention'],
        where: 'project_id=? AND voided=0 AND retention_released=0 AND retention>0',
        whereArgs: [projectId]);
    var total = 0.0;
    for (final r in rows) {
      if (await releaseRetention(r['id'] as int)) total += (r['retention'] as num).toDouble();
    }
    return r2(total);
  }

  static Future<Sale?> sale(int id) async {
    final d = await db;
    final rows = await d.rawQuery('${_saleSelect}WHERE s.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.rawQuery(
        'SELECT i.*, st.name AS staff_name FROM sale_items i LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE i.sale_id=? ORDER BY i.id',
        [id]);
    return Sale.fromMap(rows.first, items.map(SaleItem.fromMap).toList());
  }

  static const _saleSelect = 'SELECT s.*, p.name AS party_name, st.name AS staff_name, pr.name AS project_name '
      'FROM sales s LEFT JOIN parties p ON p.id=s.party_id LEFT JOIN staff st ON st.id=s.staff_id '
      'LEFT JOIN projects pr ON pr.id=s.project_id ';

  static Future<List<Sale>> sales(DateTime from, DateTime to, {int? partyId, int? projectId}) async {
    final rows = await (await db).rawQuery(
        '${_saleSelect}WHERE s.date>=? AND s.date<?'
        '${partyId == null ? '' : ' AND s.party_id=$partyId'}${projectId == null ? '' : ' AND s.project_id=$projectId'}'
        ' ORDER BY s.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map((r) => Sale.fromMap(r, const [])).toList();
  }

  static DateTime get _ever => DateTime(2000);
  static DateTime get _tomorrow => DateTime.now().add(const Duration(days: 1));

  /// A client's invoices, newest first.
  static Future<List<Sale>> clientSales(int partyId) => sales(_ever, _tomorrow, partyId: partyId);

  /// A project's invoices, newest first.
  static Future<List<Sale>> projectSales(int projectId) => sales(_ever, _tomorrow, projectId: projectId);

  /// SQL for a sale line's net value (sale_items i JOIN sales s): after the
  /// invoice discount, with its share of the service charge, without tax.
  static const netLine = 'i.qty*i.price'
      ' * (CASE WHEN s.subtotal>0 THEN (s.subtotal-s.discount)/s.subtotal ELSE 1 END)'
      ' * (CASE WHEN (s.subtotal-s.discount+s.service)>0'
      ' THEN (s.total-s.tax)/(s.subtotal-s.discount+s.service) ELSE 1 END)';

  // ---------- staff ----------
  static Future<List<Staff>> staff({bool all = false, bool engineers = false}) async {
    final where = [if (!all) 'active=1', if (engineers) "role='engineer'"];
    final rows = await (await db).query('staff', where: where.isEmpty ? null : where.join(' AND '), orderBy: 'name');
    return rows.map(Staff.fromMap).toList();
  }

  static Future<List<Staff>> engineers() => staff(engineers: true);

  static Future<Staff?> staffMember(int? id) async {
    if (id == null) return null;
    final rows = await (await db).query('staff', where: 'id=?', whereArgs: [id]);
    return rows.isEmpty ? null : Staff.fromMap(rows.first);
  }

  static Future<int> saveStaff(Staff st) async {
    final d = await db;
    if (st.id == null) return st.id = await d.insert('staff', st.toMap());
    await d.update('staff', st.toMap(), where: 'id=?', whereArgs: [st.id]);
    return st.id!;
  }

  /// Staff are hidden, not deleted, so past invoices keep their names.
  static Future<void> deleteStaff(int id) async {
    await (await db).update('staff', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  /// Each staff member's sale lines in [from]..[to]: the line after the
  /// invoice discount and without tax, and the commission at the rate saved
  /// with the sale.
  static Future<List<StaffCommission>> commissions(DateTime from, DateTime to) async {
    final rows = await (await db).rawQuery(
        'SELECT i.staff_id id, COALESCE(st.name, \'#\' || i.staff_id) name, SUM(i.qty) q, SUM($netLine) n, '
        'SUM($netLine * i.commission_pct / 100) c '
        'FROM sale_items i JOIN sales s ON s.id=i.sale_id LEFT JOIN staff st ON st.id=i.staff_id '
        'WHERE s.voided=0 AND i.staff_id IS NOT NULL AND s.date>=? AND s.date<? '
        'GROUP BY i.staff_id ORDER BY c DESC, n DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    return [
      for (final r in rows) StaffCommission(r['id'] as int, r['name'] as String, n(r['q']), r2(n(r['n'])), r2(n(r['c']))),
    ];
  }

  // ---------- schedule ----------
  static const _apptSelect = 'SELECT a.*, st.name AS staff_name, pr.name AS project_name FROM appointments a '
      'LEFT JOIN staff st ON st.id=a.staff_id LEFT JOIN projects pr ON pr.id=a.project_id ';

  static Future<List<Appointment>> appointments(DateTime from, DateTime to, {int? staffId, int? partyId}) async {
    final rows = await (await db).rawQuery(
        '${_apptSelect}WHERE a.start>=? AND a.start<?'
        '${staffId == null ? '' : ' AND a.staff_id=$staffId'}${partyId == null ? '' : ' AND a.party_id=$partyId'}'
        ' ORDER BY a.start',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// A client's bookings, newest first.
  static Future<List<Appointment>> clientAppointments(int partyId) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.party_id=? ORDER BY a.start DESC', [partyId]);
    return rows.map(Appointment.fromMap).toList();
  }

  /// A project's bookings, newest first.
  static Future<List<Appointment>> projectAppointments(int projectId) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.project_id=? ORDER BY a.start DESC', [projectId]);
    return rows.map(Appointment.fromMap).toList();
  }

  static Future<Appointment?> appointment(int id) async {
    final rows = await (await db).rawQuery('${_apptSelect}WHERE a.id=?', [id]);
    return rows.isEmpty ? null : Appointment.fromMap(rows.first);
  }

  static Future<int> saveAppointment(Appointment a) async {
    final d = await db;
    if (a.id == null) return a.id = await d.insert('appointments', a.toMap());
    await d.update('appointments', a.toMap(), where: 'id=?', whereArgs: [a.id]);
    return a.id!;
  }

  static Future<void> setAppointment(int id, Map<String, Object?> values) async {
    await (await db).update('appointments', values, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> deleteAppointment(int id) async {
    await (await db).delete('appointments', where: 'id=?', whereArgs: [id]);
  }

  /// Another live booking of the same staff member overlapping [a].
  static Future<Appointment?> clash(Appointment a) async {
    if (a.staffId == null) return null;
    // Bookings never last more than a day, so look one day back.
    final rows = await (await db).rawQuery(
        "${_apptSelect}WHERE a.staff_id=? AND a.status IN ('booked','confirmed','done') AND a.id<>? AND a.start<? AND a.start>=?",
        [a.staffId, a.id ?? -1, a.end.toIso8601String(), a.start.subtract(const Duration(days: 1)).toIso8601String()]);
    for (final r in rows) {
      final o = Appointment.fromMap(r);
      if (o.end.isAfter(a.start)) return o;
    }
    return null;
  }

  /// Ticks when bookings change outside the schedule screen.
  static final appointmentsChanged = ValueNotifier<int>(0);

  // ---------- ZATCA documents ----------
  static Future<int> addZatcaDoc(Map<String, Object?> row) async => (await db).insert('zatca_docs', row);

  static Future<Map<String, Object?>?> zatcaDoc(int saleId, String type) async {
    final rows = await (await db).query('zatca_docs',
        where: 'sale_id=? AND type=?', whereArgs: [saleId, type], orderBy: 'id DESC', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Documents not yet accepted by ZATCA, oldest first.
  static Future<List<Map<String, Object?>>> zatcaPending() async =>
      (await db).query('zatca_docs', where: "status<>'reported'", orderBy: 'id');

  static Future<void> setZatcaStatus(int id, String status, String message) async {
    await (await db).update('zatca_docs', {'status': status, 'message': message}, where: 'id=?', whereArgs: [id]);
  }

  // ---------- projects ----------
  static const _projectSelect = 'SELECT pr.*, p.name AS party_name, st.name AS manager_name FROM projects pr '
      'LEFT JOIN parties p ON p.id=pr.party_id LEFT JOIN staff st ON st.id=pr.manager_id ';

  /// Projects, open ones first, then newest; [q] matches the name, code,
  /// location or client.
  static Future<List<Project>> projects(
      {String q = '', int? partyId, int? managerId, bool openOnly = false, String? status, int limit = 500}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      where.add('(pr.name LIKE ? OR pr.code=? OR pr.location LIKE ? OR p.name LIKE ?)');
      args.addAll(['%$q%', q, '%$q%', '%$q%']);
    }
    if (partyId != null) {
      where.add('pr.party_id=?');
      args.add(partyId);
    }
    if (managerId != null) {
      where.add('pr.manager_id=?');
      args.add(managerId);
    }
    if (openOnly) where.add("pr.status IN ('planning','active','on_hold')");
    if (status != null) {
      where.add('pr.status=?');
      args.add(status);
    }
    final rows = await (await db).rawQuery(
        '$_projectSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}'
        "ORDER BY CASE pr.status WHEN 'active' THEN 0 WHEN 'planning' THEN 1 WHEN 'on_hold' THEN 2 ELSE 3 END, pr.id DESC "
        'LIMIT $limit',
        args);
    return rows.map(Project.fromMap).toList();
  }

  static Future<Project?> project(int? id) async {
    if (id == null) return null;
    final rows = await (await db).rawQuery('${_projectSelect}WHERE pr.id=?', [id]);
    return rows.isEmpty ? null : Project.fromMap(rows.first);
  }

  /// The next project code: P-0001, P-0002...
  static Future<String> nextProjectCode() async {
    final r = (await (await db).rawQuery(
            "SELECT MAX(CAST(substr(code,3) AS INTEGER)) m FROM projects WHERE code GLOB 'P-[0-9]*'"))
        .first;
    return 'P-${(((r['m'] as num?)?.toInt() ?? 0) + 1).toString().padLeft(4, '0')}';
  }

  static Future<int> saveProject(Project pr) async {
    final d = await db;
    if (pr.code.trim().isEmpty) pr.code = await nextProjectCode();
    pr.progress = pr.progress.clamp(0, 100).toDouble();
    if (pr.id == null) return pr.id = await d.insert('projects', pr.toMap());
    await d.update('projects', pr.toMap(), where: 'id=?', whereArgs: [pr.id]);
    return pr.id!;
  }

  /// Deletes a project with no invoices, bills, expenses or quotations;
  /// its site reports, tests and bookings go with it.
  static Future<bool> deleteProject(int id) async {
    final d = await db;
    for (final t in ['sales', 'purchases', 'expenses', 'quotations']) {
      final n = await d.rawQuery('SELECT 1 FROM $t WHERE project_id=? LIMIT 1', [id]);
      if (n.isNotEmpty) return false;
    }
    await d.transaction((t) async {
      await t.delete('site_reports', where: 'project_id=?', whereArgs: [id]);
      await t.delete('inspections', where: 'project_id=?', whereArgs: [id]);
      await t.rawUpdate('UPDATE appointments SET project_id=NULL WHERE project_id=?', [id]);
      await t.delete('projects', where: 'id=?', whereArgs: [id]);
    });
    return true;
  }

  /// A project's contract, billing and costs. Labour is the worker-days in
  /// its site reports at the average daily rate of the company's workers.
  static Future<ProjectMoney> projectMoney(int id) async {
    final d = await db;
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    final pr = await project(id);
    final s = (await d.rawQuery(
            'SELECT SUM(total-tax) t, SUM(paid) p, SUM(CASE WHEN retention_released=1 THEN 0 ELSE retention END) r '
            'FROM sales WHERE voided=0 AND project_id=?',
            [id]))
        .first;
    final mat = (await d.rawQuery(
            'SELECT SUM(i.qty*i.cost) c FROM sale_items i JOIN sales s ON s.id=i.sale_id '
            'WHERE s.voided=0 AND s.project_id=?',
            [id]))
        .first;
    final pur = (await d.rawQuery('SELECT SUM(total) t FROM purchases WHERE project_id=?', [id])).first;
    final exp = (await d.rawQuery('SELECT SUM(amount) t FROM expenses WHERE project_id=?', [id])).first;
    return ProjectMoney(
      contract: pr?.contractValue ?? 0,
      invoiced: r2(n(s['t'])),
      collected: r2(n(s['p'])),
      retention: r2(n(s['r'])),
      materials: r2(n(mat['c'])),
      purchases: r2(n(pur['t'])),
      expenses: r2(n(exp['t'])),
      labour: r2(await labourCost(id)),
    );
  }

  /// Worker-days in [projectId]'s site reports times the average daily rate
  /// of active workers and foremen (0 when no rate is set).
  static Future<double> labourCost(int projectId) async {
    final d = await db;
    final days = (await d.rawQuery(
            'SELECT SUM(COALESCE(workers,0) * COALESCE(hours,8) / 8.0) w FROM site_reports WHERE project_id=?',
            [projectId]))
        .first['w'];
    final rate = (await d.rawQuery(
            "SELECT AVG(rate) r FROM staff WHERE active=1 AND rate>0 AND role IN ('worker','foreman')"))
        .first['r'];
    return ((days as num?)?.toDouble() ?? 0) * ((rate as num?)?.toDouble() ?? 0);
  }

  // ---------- site reports ----------
  static const _reportSelect = 'SELECT r.*, pr.name AS project_name, pr.party_id AS party_id, p.name AS party_name, '
      'st.name AS staff_name FROM site_reports r LEFT JOIN projects pr ON pr.id=r.project_id '
      'LEFT JOIN parties p ON p.id=pr.party_id LEFT JOIN staff st ON st.id=r.staff_id ';

  static Future<List<SiteReport>> siteReports(
      {int? projectId, int? partyId, DateTime? from, DateTime? to, int? staffId, int limit = 500}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (projectId != null) {
      where.add('r.project_id=?');
      args.add(projectId);
    }
    if (partyId != null) {
      where.add('pr.party_id=?');
      args.add(partyId);
    }
    if (staffId != null) {
      where.add('r.staff_id=?');
      args.add(staffId);
    }
    if (from != null && to != null) {
      where.add('r.date>=? AND r.date<?');
      args.addAll([from.toIso8601String(), to.toIso8601String()]);
    }
    final rows = await (await db).rawQuery(
        '$_reportSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}ORDER BY r.date DESC LIMIT $limit', args);
    return rows.map(SiteReport.fromMap).toList();
  }

  static Future<SiteReport?> siteReport(int id) async {
    final rows = await (await db).rawQuery('${_reportSelect}WHERE r.id=?', [id]);
    return rows.isEmpty ? null : SiteReport.fromMap(rows.first);
  }

  /// The project's latest report, to start a new one from its figures.
  static Future<SiteReport?> lastSiteReport(int projectId) async {
    final rows =
        await (await db).rawQuery('${_reportSelect}WHERE r.project_id=? ORDER BY r.date DESC LIMIT 1', [projectId]);
    return rows.isEmpty ? null : SiteReport.fromMap(rows.first);
  }

  /// Saves the report, closes its booking, and moves the project's progress
  /// (and an untouched planned project to active) when the report has one.
  static Future<int> saveSiteReport(SiteReport r) async {
    final d = await db;
    if (r.id == null) {
      r.id = await d.insert('site_reports', r.toMap());
    } else {
      await d.update('site_reports', r.toMap(), where: 'id=?', whereArgs: [r.id]);
    }
    if (r.appointmentId != null) {
      await d.update('appointments', {'status': 'done'},
          where: "id=? AND status IN ('booked','confirmed')", whereArgs: [r.appointmentId]);
    }
    if (r.progress != null) {
      await d.update('projects', {'progress': r.progress!.clamp(0, 100)}, where: 'id=?', whereArgs: [r.projectId]);
    }
    await d.rawUpdate("UPDATE projects SET status='active' WHERE id=? AND status='planning'", [r.projectId]);
    return r.id!;
  }

  static Future<void> deleteSiteReport(int id) async {
    final d = await db;
    await d.transaction((t) async {
      await t.delete('inspections', where: "report_id=? AND status='requested'", whereArgs: [id]);
      await t.rawUpdate('UPDATE inspections SET report_id=NULL WHERE report_id=?', [id]);
      await t.delete('site_reports', where: 'id=?', whereArgs: [id]);
    });
  }

  // ---------- quotations ----------
  static const _quoteSelect = 'SELECT q.*, p.name AS party_name, pr.name AS project_name, st.name AS staff_name '
      'FROM quotations q LEFT JOIN parties p ON p.id=q.party_id LEFT JOIN projects pr ON pr.id=q.project_id '
      'LEFT JOIN staff st ON st.id=q.staff_id ';

  static Future<List<QuoteItem>> _quoteItems(int quoteId) async {
    final rows = await (await db).query('quote_items', where: 'quote_id=?', whereArgs: [quoteId], orderBy: 'id');
    return rows.map(QuoteItem.fromMap).toList();
  }

  static Future<Quotation?> quotation(int id) async {
    final rows = await (await db).rawQuery('${_quoteSelect}WHERE q.id=?', [id]);
    return rows.isEmpty ? null : Quotation.fromMap(rows.first, await _quoteItems(id));
  }

  /// Quotations with their lines, newest first; [q] matches the client's
  /// name or number, the title or a line.
  static Future<List<Quotation>> quotations(
      {int? partyId, int? projectId, DateTime? from, DateTime? to, String q = '', String? status, int limit = 300}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (partyId != null) {
      where.add('q.party_id=?');
      args.add(partyId);
    }
    if (projectId != null) {
      where.add('q.project_id=?');
      args.add(projectId);
    }
    if (status != null) {
      where.add('q.status=?');
      args.add(status);
    }
    if (from != null && to != null) {
      where.add('q.date>=? AND q.date<?');
      args.addAll([from.toIso8601String(), to.toIso8601String()]);
    }
    if (q.isNotEmpty) {
      where.add('(p.name LIKE ? OR p.code=? OR q.title LIKE ? OR q.id IN '
          '(SELECT quote_id FROM quote_items WHERE description LIKE ?))');
      args.addAll(['%$q%', q, '%$q%', '%$q%']);
    }
    final rows = await (await db).rawQuery(
        '$_quoteSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}ORDER BY q.date DESC LIMIT $limit', args);
    return [for (final r in rows) Quotation.fromMap(r, await _quoteItems(r['id'] as int))];
  }

  /// Saves the quotation and its lines (replacing earlier ones).
  static Future<int> saveQuotation(Quotation qt) async {
    final d = await db;
    return d.transaction((t) async {
      if (qt.id == null) {
        qt.id = await t.insert('quotations', qt.toMap());
      } else {
        await t.update('quotations', qt.toMap(), where: 'id=?', whereArgs: [qt.id]);
        await t.delete('quote_items', where: 'quote_id=?', whereArgs: [qt.id]);
      }
      for (final it in qt.items) {
        await t.insert('quote_items', {...it.toMap(), 'quote_id': qt.id});
      }
      return qt.id!;
    });
  }

  static Future<void> setQuotationStatus(int id, String status) async {
    await (await db).update('quotations', {'status': status}, where: 'id=?', whereArgs: [id]);
  }

  static Future<void> deleteQuotation(int id) async {
    final d = await db;
    await d.transaction((t) async {
      await t.delete('quote_items', where: 'quote_id=?', whereArgs: [id]);
      await t.delete('quotations', where: 'id=?', whereArgs: [id]);
    });
  }

  // ---------- rate book ----------
  static Future<List<WorkItem>> workItems({String q = ''}) async {
    final rows = await (await db).query('work_items',
        where: q.isEmpty ? 'active=1' : 'active=1 AND (name LIKE ? OR category LIKE ?)',
        whereArgs: q.isEmpty ? null : ['%$q%', '%$q%'],
        orderBy: 'category, name');
    return rows.map(WorkItem.fromMap).toList();
  }

  static Future<int> saveWorkItem(WorkItem w) async {
    final d = await db;
    if (w.id == null) return w.id = await d.insert('work_items', w.toMap());
    await d.update('work_items', w.toMap(), where: 'id=?', whereArgs: [w.id]);
    return w.id!;
  }

  static Future<void> deleteWorkItem(int id) async {
    await (await db).update('work_items', {'active': 0}, where: 'id=?', whereArgs: [id]);
  }

  // ---------- tests and inspections ----------
  static const _inspSelect = 'SELECT i.*, pr.name AS project_name, st.name AS staff_name FROM inspections i '
      'LEFT JOIN projects pr ON pr.id=i.project_id LEFT JOIN staff st ON st.id=i.staff_id ';

  /// [done] true: passed or failed; false: still requested.
  static Future<List<Inspection>> inspections(
      {int? projectId, int? partyId, int? reportId, bool? done, int limit = 500}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (projectId != null) {
      where.add('i.project_id=?');
      args.add(projectId);
    }
    if (partyId != null) {
      where.add('pr.party_id=?');
      args.add(partyId);
    }
    if (reportId != null) {
      where.add('i.report_id=?');
      args.add(reportId);
    }
    if (done != null) where.add(done ? "i.status IN ('passed','failed')" : "i.status='requested'");
    final rows = await (await db).rawQuery(
        '$_inspSelect${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} '}ORDER BY i.date DESC, i.id LIMIT $limit',
        args);
    return rows.map(Inspection.fromMap).toList();
  }

  static Future<int> saveInspection(Inspection o) async {
    final d = await db;
    if (o.id == null) return o.id = await d.insert('inspections', o.toMap());
    await d.update('inspections', o.toMap(), where: 'id=?', whereArgs: [o.id]);
    return o.id!;
  }

  static Future<void> deleteInspection(int id) async {
    await (await db).delete('inspections', where: 'id=?', whereArgs: [id]);
  }

  /// Names requested before, most used first, for suggestions.
  static Future<List<String>> inspectionNames(String kind) async {
    final rows = await (await db).rawQuery(
        'SELECT name, COUNT(*) c FROM inspections WHERE kind=? GROUP BY name ORDER BY c DESC LIMIT 60', [kind]);
    return [for (final r in rows) r['name'] as String];
  }

  // ---------- dashboard ----------
  /// Today's figures: (open projects, bookings today, site reports today, revenue today).
  static Future<(int, int, int, double)> today() async {
    final d = await db;
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day).toIso8601String();
    final to = DateTime(now.year, now.month, now.day + 1).toIso8601String();
    int c(List<Map<String, Object?>> r) => (r.first['c'] as int?) ?? 0;
    final open = c(await d.rawQuery("SELECT COUNT(*) c FROM projects WHERE status IN ('planning','active','on_hold')"));
    final appts = c(await d.rawQuery(
        "SELECT COUNT(*) c FROM appointments WHERE start>=? AND start<? AND status NOT IN ('cancelled')", [from, to]));
    final reports = c(await d.rawQuery('SELECT COUNT(*) c FROM site_reports WHERE date>=? AND date<?', [from, to]));
    final rev = (await d.rawQuery('SELECT SUM(total) t FROM sales WHERE voided=0 AND date>=? AND date<?', [from, to]))
        .first['t'];
    return (open, appts, reports, (rev as num?)?.toDouble() ?? 0);
  }

  // ---------- purchases ----------
  static Future<int> savePurchase(Purchase pu, {bool updateCost = true}) async {
    final d = await db;
    return d.transaction((t) async {
      final id = await t.insert('purchases', pu.toMap()..remove('id'));
      for (final it in pu.items) {
        await t.insert('purchase_items', {...it.toMap(), 'purchase_id': id});
        if (it.productId != null) {
          await t.rawUpdate('UPDATE products SET stock=stock+? WHERE id=?', [it.qty, it.productId]);
          if (updateCost) {
            await t.rawUpdate('UPDATE products SET cost=? WHERE id=?', [it.cost, it.productId]);
          }
        }
      }
      final due = r2(pu.total - pu.paid);
      if (pu.partyId != null && due != 0) {
        await t.rawUpdate('UPDATE parties SET balance=balance+? WHERE id=?', [due, pu.partyId]);
      }
      return id;
    });
  }

  static const _purchaseSelect = 'SELECT u.*, p.name AS party_name, pr.name AS project_name FROM purchases u '
      'LEFT JOIN parties p ON p.id=u.party_id LEFT JOIN projects pr ON pr.id=u.project_id ';

  static Future<List<Purchase>> purchases(DateTime from, DateTime to, {int? projectId}) async {
    final rows = await (await db).rawQuery(
        '${_purchaseSelect}WHERE u.date>=? AND u.date<?${projectId == null ? '' : ' AND u.project_id=$projectId'} '
        'ORDER BY u.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map((r) => Purchase.fromMap(r, const [])).toList();
  }

  static Future<List<Purchase>> projectPurchases(int projectId) => purchases(_ever, _tomorrow, projectId: projectId);

  static Future<Purchase?> purchase(int id) async {
    final d = await db;
    final rows = await d.rawQuery('${_purchaseSelect}WHERE u.id=?', [id]);
    if (rows.isEmpty) return null;
    final items = await d.query('purchase_items', where: 'purchase_id=?', whereArgs: [id], orderBy: 'id');
    return Purchase.fromMap(rows.first, items.map(PurchaseItem.fromMap).toList());
  }

  // ---------- expenses ----------
  static Future<void> saveExpense(Expense e) async {
    final d = await db;
    if (e.id == null) {
      e.id = await d.insert('expenses', e.toMap()..remove('id'));
    } else {
      await d.update('expenses', e.toMap(), where: 'id=?', whereArgs: [e.id]);
    }
  }

  static Future<void> deleteExpense(int id) async {
    await (await db).delete('expenses', where: 'id=?', whereArgs: [id]);
  }

  static Future<List<Expense>> expenses(DateTime from, DateTime to, {int? projectId}) async {
    final rows = await (await db).rawQuery(
        'SELECT e.*, pr.name AS project_name FROM expenses e LEFT JOIN projects pr ON pr.id=e.project_id '
        'WHERE e.date>=? AND e.date<?${projectId == null ? '' : ' AND e.project_id=$projectId'} ORDER BY e.date DESC',
        [from.toIso8601String(), to.toIso8601String()]);
    return rows.map(Expense.fromMap).toList();
  }

  static Future<List<Expense>> projectExpenses(int projectId) => expenses(_ever, _tomorrow, projectId: projectId);

  // ---------- reports ----------
  static Future<Report> report(DateTime from, DateTime to) async {
    final d = await db;
    final a = [from.toIso8601String(), to.toIso8601String()];
    double n(Object? v) => (v as num?)?.toDouble() ?? 0;
    final s = (await d.rawQuery(
        'SELECT COUNT(*) c, SUM(total) t, SUM(discount) dis, SUM(tax) tax, SUM(paid) paid '
        'FROM sales WHERE voided=0 AND date>=? AND date<?',
        a))
        .first;
    final cogs = (await d.rawQuery(
        'SELECT SUM(i.qty*i.cost) c FROM sale_items i JOIN sales s ON s.id=i.sale_id '
        'WHERE s.voided=0 AND s.date>=? AND s.date<?',
        a))
        .first;
    final exp = (await d.rawQuery('SELECT SUM(amount) t FROM expenses WHERE date>=? AND date<?', a)).first;
    final pur = (await d.rawQuery('SELECT SUM(total) t FROM purchases WHERE date>=? AND date<?', a)).first;
    final top = await d.rawQuery(
        'SELECT i.name, SUM(i.qty) q, SUM(i.qty*i.price) t FROM sale_items i JOIN sales s ON s.id=i.sale_id '
        'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY i.name ORDER BY t DESC LIMIT 10',
        a);
    final byExp = await d.rawQuery(
        "SELECT COALESCE(NULLIF(category,''),'-') c, SUM(amount) t FROM expenses WHERE date>=? AND date<? "
        'GROUP BY c ORDER BY t DESC',
        a);
    final recv = (await d.rawQuery("SELECT SUM(balance) t FROM parties WHERE kind='C'")).first;
    final payable = (await d.rawQuery("SELECT SUM(balance) t FROM parties WHERE kind IN ('S','B')")).first;
    final stock = (await d.rawQuery(
            'SELECT SUM(stock*cost) c, SUM(stock*price) p FROM products WHERE active=1 AND track_stock=1 AND stock>0'))
        .first;
    // Sales are stored tax-inclusive; revenue excludes tax collected.
    final revenue = n(s['t']) - n(s['tax']);
    return Report(
      count: (s['c'] as int?) ?? 0,
      sales: n(s['t']),
      tax: n(s['tax']),
      discount: n(s['dis']),
      collected: n(s['paid']),
      cogs: n(cogs['c']),
      gross: revenue - n(cogs['c']),
      expenses: n(exp['t']),
      purchases: n(pur['t']),
      receivable: n(recv['t']),
      payable: n(payable['t']),
      stockCost: n(stock['c']),
      stockValue: n(stock['p']),
      top: top.map((r) => (r['name'] as String, n(r['q']), n(r['t']))).toList(),
      expenseByCategory: byExp.map((r) => (r['c'] as String, n(r['t']))).toList(),
    );
  }

  /// Sales totals across [from]..[to] (to exclusive): one bar a day for up to
  /// 62 days, otherwise one a month. Returns (bucket start, total, monthly).
  static Future<(List<(DateTime, double)>, bool)> series(DateTime from, DateTime to) async {
    final monthly = to.difference(from).inDays > 62;
    final len = monthly ? 7 : 10;
    final rows = await (await db).rawQuery(
        'SELECT substr(date,1,$len) d, SUM(total) t FROM sales WHERE voided=0 AND date>=? AND date<? GROUP BY d',
        [from.toIso8601String(), to.toIso8601String()]);
    final m = {for (final r in rows) r['d'] as String: (r['t'] as num?)?.toDouble() ?? 0};
    final out = <(DateTime, double)>[];
    var d = monthly ? DateTime(from.year, from.month) : DateTime(from.year, from.month, from.day);
    while (d.isBefore(to) && out.length < 400) {
      out.add((d, m[d.toIso8601String().substring(0, len)] ?? 0));
      d = monthly ? DateTime(d.year, d.month + 1) : DateTime(d.year, d.month, d.day + 1);
    }
    return (out, monthly);
  }

  /// Daily totals for the last [days] days (oldest first).
  static Future<List<(DateTime, double)>> daily(int days) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: days - 1));
    final rows = await (await db).rawQuery(
        'SELECT substr(date,1,10) d, SUM(total) t FROM sales WHERE voided=0 AND date>=? GROUP BY d',
        [start.toIso8601String()]);
    final m = {for (final r in rows) r['d'] as String: (r['t'] as num).toDouble()};
    return List.generate(days, (i) {
      final day = start.add(Duration(days: i));
      final k = day.toIso8601String().substring(0, 10);
      return (day, m[k] ?? 0);
    });
  }
}
