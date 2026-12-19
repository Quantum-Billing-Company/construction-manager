double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
DateTime? _dt(Object? v) => v == null || (v as String).isEmpty ? null : DateTime.tryParse(v);
double? _dn(Object? v) => (v as num?)?.toDouble();
String? _s(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();
String? _day(DateTime? d) => d?.toIso8601String().substring(0, 10);

/// A material, a piece of equipment hire or a service the company bills.
/// Services do not track stock.
class Product {
  int? id;
  String name;
  String? barcode;
  String? category;
  double price;
  double cost;
  double stock;
  String? unit;
  double lowStock;
  bool trackStock;

  Product({
    this.id,
    required this.name,
    this.barcode,
    this.category,
    this.price = 0,
    this.cost = 0,
    this.stock = 0,
    this.unit,
    this.lowStock = 0,
    this.trackStock = true,
  });

  bool get isLow => trackStock && stock <= lowStock;

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        name: m['name'] as String,
        barcode: m['barcode'] as String?,
        category: m['category'] as String?,
        price: _d(m['price']),
        cost: _d(m['cost']),
        stock: _d(m['stock']),
        unit: m['unit'] as String?,
        lowStock: _d(m['low_stock']),
        trackStock: (m['track_stock'] as int? ?? 1) == 1,
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'barcode': (barcode ?? '').isEmpty ? null : barcode,
        'category': (category ?? '').isEmpty ? null : category,
        'price': price,
        'cost': cost,
        'stock': stock,
        'unit': unit,
        'low_stock': lowStock,
        'track_stock': trackStock ? 1 : 0,
      };
}

/// A client (kind 'C'), a supplier ('S') or a subcontractor ('B').
class Party {
  int? id;
  String kind;
  String name;
  String? phone;
  String? email;
  String? address;
  String? note;
  double balance;

  /// Client number, given automatically.
  String? code;

  /// National ID or iqama, for a client who is a person.
  String? nationalId;

  /// Commercial registration and VAT numbers, for a company.
  String? crNo;
  String? vatNo;

  /// Who to deal with at a company.
  String? contact;

  /// A subcontractor's trade, e.g. electrical or plumbing.
  String? trade;

  /// The percent a client holds back from each progress invoice until
  /// handover (retention), 0 = none.
  double retention;

  Party({
    this.id,
    required this.kind,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.note,
    this.balance = 0,
    this.code,
    this.nationalId,
    this.crNo,
    this.vatNo,
    this.contact,
    this.trade,
    this.retention = 0,
  });

  bool get isClient => kind == 'C';

  factory Party.fromMap(Map<String, Object?> m) => Party(
        id: m['id'] as int?,
        kind: m['kind'] as String,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        address: m['address'] as String?,
        note: m['note'] as String?,
        balance: _d(m['balance']),
        code: m['code'] as String?,
        nationalId: m['national_id'] as String?,
        crNo: m['cr_no'] as String?,
        vatNo: m['vat_no'] as String?,
        contact: m['contact'] as String?,
        trade: m['trade'] as String?,
        retention: _d(m['retention']),
      );

  Map<String, Object?> toMap() => {
        'kind': kind,
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'note': note,
        'balance': balance,
        'code': _s(code),
        'national_id': _s(nationalId),
        'cr_no': _s(crNo),
        'vat_no': _s(vatNo),
        'contact': _s(contact),
        'trade': _s(trade),
        'retention': retention,
      };
}

class SaleItem {
  int? productId;
  String name;
  double qty;
  double price;
  double cost;

  /// Who did the work (optional), the staff member's commission rate at the
  /// time of the sale, and their name for display.
  int? staffId;
  double commissionPct;
  String? staffName;

  SaleItem({
    this.productId,
    required this.name,
    required this.qty,
    required this.price,
    required this.cost,
    this.staffId,
    this.commissionPct = 0,
    this.staffName,
  });

  double get total => qty * price;

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        qty: _d(m['qty']),
        price: _d(m['price']),
        cost: _d(m['cost']),
        staffId: m['staff_id'] as int?,
        commissionPct: _d(m['commission_pct']),
        staffName: m['staff_name'] as String?,
      );

  Map<String, Object?> toMap() => {
        'product_id': productId,
        'name': name,
        'qty': qty,
        'price': price,
        'cost': cost,
        'staff_id': staffId,
        'commission_pct': commissionPct,
      };
}

/// An invoice to a client: materials, services or a progress payment.
class Sale {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  double subtotal;
  double discount;
  double service;
  double tax;
  double total;
  double paid;
  String method;
  String? note;
  bool voided;
  List<SaleItem> items;

  /// The engineer in charge and the project billed.
  int? staffId;
  String? staffName;
  int? projectId;
  String? projectName;

  /// The part of [total] the client holds back until handover, and whether
  /// it has been released (then the client owes it too).
  double retention;
  bool retentionReleased;

  Sale({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    required this.subtotal,
    this.discount = 0,
    this.service = 0,
    this.tax = 0,
    required this.total,
    required this.paid,
    this.method = 'cash',
    this.note,
    this.voided = false,
    this.items = const [],
    this.staffId,
    this.staffName,
    this.projectId,
    this.projectName,
    this.retention = 0,
    this.retentionReleased = false,
  });

  /// Retention still held by the client.
  double get heldRetention => retentionReleased ? 0 : retention;

  /// What the client has to pay now: the total less retention still held.
  double get billed => total - heldRetention;

  /// What the client still owes now.
  double get due => billed - paid;

  factory Sale.fromMap(Map<String, Object?> m, List<SaleItem> items) => Sale(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        subtotal: _d(m['subtotal']),
        discount: _d(m['discount']),
        service: _d(m['service']),
        tax: _d(m['tax']),
        total: _d(m['total']),
        paid: _d(m['paid']),
        method: (m['method'] as String?) ?? 'cash',
        note: m['note'] as String?,
        voided: (m['voided'] as int? ?? 0) == 1,
        items: items,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        projectId: m['project_id'] as int?,
        projectName: m['project_name'] as String?,
        retention: _d(m['retention']),
        retentionReleased: (m['retention_released'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'subtotal': subtotal,
        'discount': discount,
        'service': service,
        'tax': tax,
        'total': total,
        'paid': paid,
        'method': method,
        'note': note,
        'staff_id': staffId,
        'project_id': projectId,
        'retention': retention,
        'retention_released': retentionReleased ? 1 : 0,
      };
}

class PurchaseItem {
  int? productId;
  String name;
  double qty;
  double cost;

  PurchaseItem({this.productId, required this.name, required this.qty, required this.cost});

  double get total => qty * cost;

  factory PurchaseItem.fromMap(Map<String, Object?> m) => PurchaseItem(
      productId: m['product_id'] as int?, name: m['name'] as String, qty: _d(m['qty']), cost: _d(m['cost']));

  Map<String, Object?> toMap() => {'product_id': productId, 'name': name, 'qty': qty, 'cost': cost};
}

/// A bill from a supplier or a subcontractor, optionally for a project.
class Purchase {
  int? id;
  DateTime date;
  int? partyId;
  String? partyName;
  double total;
  double paid;
  String? note;
  List<PurchaseItem> items;
  int? projectId;
  String? projectName;

  Purchase({
    this.id,
    required this.date,
    this.partyId,
    this.partyName,
    required this.total,
    required this.paid,
    this.note,
    this.items = const [],
    this.projectId,
    this.projectName,
  });

  factory Purchase.fromMap(Map<String, Object?> m, List<PurchaseItem> items) => Purchase(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        total: _d(m['total']),
        paid: _d(m['paid']),
        note: m['note'] as String?,
        items: items,
        projectId: m['project_id'] as int?,
        projectName: m['project_name'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'party_id': partyId,
        'total': total,
        'paid': paid,
        'note': note,
        'project_id': projectId,
      };
}

/// A running cost, optionally charged to a project.
class Expense {
  int? id;
  DateTime date;
  String? category;
  double amount;
  String? note;
  int? projectId;
  String? projectName;

  Expense({this.id, required this.date, this.category, required this.amount, this.note, this.projectId, this.projectName});

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        category: m['category'] as String?,
        amount: _d(m['amount']),
        note: m['note'] as String?,
        projectId: m['project_id'] as int?,
        projectName: m['project_name'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'category': category,
        'amount': amount,
        'note': note,
        'project_id': projectId,
      };
}

class Report {
  final int count;
  final double sales, tax, discount, collected, cogs, gross, expenses, purchases;
  final double receivable, payable, stockCost, stockValue;
  final List<(String, double, double)> top;
  final List<(String, double)> expenseByCategory;

  const Report({
    required this.count,
    required this.sales,
    required this.tax,
    required this.discount,
    required this.collected,
    required this.cogs,
    required this.gross,
    required this.expenses,
    required this.purchases,
    required this.receivable,
    required this.payable,
    required this.stockCost,
    required this.stockValue,
    required this.top,
    required this.expenseByCategory,
  });

  double get net => gross - expenses;
}

/// An engineer or another member of the company's staff. Staff may earn a
/// commission on what they bill.
class Staff {
  int? id;
  String name;
  String? phone;
  double commission;
  bool active;

  /// engineer, supervisor, foreman, worker, accountant or other.
  String role;

  /// Discipline or trade, e.g. civil, electrical, steel fixer.
  String? specialty;

  /// Engineers: Saudi Council of Engineers (or other) membership number.
  String? license;

  /// Daily wage, used to cost the days worked on a project.
  double rate;

  /// Working days (DateTime.monday..sunday) and hours ('HH:mm').
  List<int> days;
  String from;
  String to;

  Staff({
    this.id,
    required this.name,
    this.phone,
    this.commission = 0,
    this.active = true,
    this.role = 'engineer',
    this.specialty,
    this.license,
    this.rate = 0,
    List<int>? days,
    this.from = '07:00',
    this.to = '17:00',
  }) : days = days ?? const [1, 2, 3, 4, 6, 7];

  bool get isEngineer => role == 'engineer';

  static const roles = ['engineer', 'supervisor', 'foreman', 'worker', 'accountant', 'other'];

  factory Staff.fromMap(Map<String, Object?> m) => Staff(
        id: m['id'] as int?,
        name: m['name'] as String,
        phone: m['phone'] as String?,
        commission: _d(m['commission']),
        active: (m['active'] as int? ?? 1) == 1,
        role: m['role'] as String? ?? 'engineer',
        specialty: m['specialty'] as String?,
        license: m['license'] as String?,
        rate: _d(m['rate']),
        days: [
          for (final p in ((m['days'] as String?) ?? '1,2,3,4,6,7').split(','))
            if (int.tryParse(p) != null) int.parse(p)
        ],
        from: m['hours_from'] as String? ?? '07:00',
        to: m['hours_to'] as String? ?? '17:00',
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'phone': phone,
        'commission': commission,
        'active': active ? 1 : 0,
        'role': role,
        'specialty': _s(specialty),
        'license': _s(license),
        'rate': rate,
        'days': days.join(','),
        'hours_from': from,
        'hours_to': to,
      };
}

/// A construction project for a client: where, what, when and for how much.
class Project {
  int? id;
  String code;
  String name;
  int? partyId;
  String? partyName;
  String? location;

  /// residential, commercial, industrial, infrastructure, renovation or fitout.
  String type;

  /// planning, active, on_hold, completed or cancelled.
  String status;
  int? managerId;
  String? managerName;
  DateTime? start;
  DateTime? end;

  /// The agreed contract value, before VAT.
  double contractValue;

  /// Percent complete, 0..100.
  double progress;
  String? permitNo;
  String? note;

  Project({
    this.id,
    this.code = '',
    required this.name,
    this.partyId,
    this.partyName,
    this.location,
    this.type = 'residential',
    this.status = 'planning',
    this.managerId,
    this.managerName,
    this.start,
    this.end,
    this.contractValue = 0,
    this.progress = 0,
    this.permitNo,
    this.note,
  });

  static const types = ['residential', 'commercial', 'industrial', 'infrastructure', 'renovation', 'fitout'];
  static const statuses = ['planning', 'active', 'on_hold', 'completed', 'cancelled'];

  /// Still being worked on or about to start.
  bool get open => status == 'planning' || status == 'active' || status == 'on_hold';

  /// Past its planned end and not finished.
  bool isLate([DateTime? now]) => open && end != null && end!.isBefore(now ?? DateTime.now());

  factory Project.fromMap(Map<String, Object?> m) => Project(
        id: m['id'] as int?,
        code: m['code'] as String? ?? '',
        name: m['name'] as String,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        location: m['location'] as String?,
        type: m['type'] as String? ?? 'residential',
        status: m['status'] as String? ?? 'planning',
        managerId: m['manager_id'] as int?,
        managerName: m['manager_name'] as String?,
        start: _dt(m['start']),
        end: _dt(m['end_date']),
        contractValue: _d(m['contract_value']),
        progress: _d(m['progress']),
        permitNo: m['permit_no'] as String?,
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'code': code,
        'name': name,
        'party_id': partyId,
        'location': _s(location),
        'type': type,
        'status': status,
        'manager_id': managerId,
        'start': _day(start),
        'end_date': _day(end),
        'contract_value': contractValue,
        'progress': progress,
        'permit_no': _s(permitNo),
        'note': _s(note),
      };
}

/// A project's money: what was agreed, billed, collected and spent.
class ProjectMoney {
  final double contract, invoiced, collected, retention, materials, purchases, expenses, labour;
  const ProjectMoney({
    required this.contract,
    required this.invoiced,
    required this.collected,
    required this.retention,
    required this.materials,
    required this.purchases,
    required this.expenses,
    required this.labour,
  });

  /// Everything spent on the project.
  double get cost => materials + purchases + expenses + labour;

  /// Billed (without VAT) less spent.
  double get profit => invoiced - cost;

  /// Contract value not invoiced yet.
  double get toInvoice => contract - invoiced;
}

/// A booked time on the schedule: a site visit, a meeting with a client, an
/// inspection, a delivery or a handover, usually with an engineer.
class Appointment {
  int? id;
  DateTime start;
  int minutes;
  int? partyId;
  String name;
  String? phone;
  String? email;

  /// What it is about, e.g. "Slab pour level 2".
  String? title;
  int? staffId;
  String? staffName;
  int? projectId;
  String? projectName;

  /// booked, confirmed, done, cancelled or no_show.
  String status;
  String? note;
  bool reminded;

  /// site_visit, meeting, inspection, delivery or handover.
  String kind;

  Appointment({
    this.id,
    required this.start,
    this.minutes = 60,
    this.partyId,
    required this.name,
    this.phone,
    this.email,
    this.title,
    this.staffId,
    this.staffName,
    this.projectId,
    this.projectName,
    this.status = 'booked',
    this.note,
    this.reminded = false,
    this.kind = 'site_visit',
  });

  DateTime get end => start.add(Duration(minutes: minutes));

  /// Still to happen.
  bool get open => status == 'booked' || status == 'confirmed';

  static const statuses = ['booked', 'confirmed', 'done', 'cancelled', 'no_show'];
  static const kinds = ['site_visit', 'meeting', 'inspection', 'delivery', 'handover'];

  factory Appointment.fromMap(Map<String, Object?> m) => Appointment(
        id: m['id'] as int?,
        start: DateTime.parse(m['start'] as String),
        minutes: m['minutes'] as int? ?? 60,
        partyId: m['party_id'] as int?,
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        title: m['title'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        projectId: m['project_id'] as int?,
        projectName: m['project_name'] as String?,
        status: m['status'] as String? ?? 'booked',
        note: m['note'] as String?,
        reminded: (m['reminded'] as int? ?? 0) == 1,
        kind: m['kind'] as String? ?? 'site_visit',
      );

  Map<String, Object?> toMap() => {
        'start': start.toIso8601String(),
        'minutes': minutes,
        'party_id': partyId,
        'name': name,
        'phone': phone,
        'email': email,
        'title': title,
        'staff_id': staffId,
        'project_id': projectId,
        'status': status,
        'note': note,
        'reminded': reminded ? 1 : 0,
        'kind': kind,
      };
}

/// One staff member's work in a period: sale lines, net sales and commission.
class StaffCommission {
  final int staffId;
  final String name;
  final double services, net, commission;
  const StaffCommission(this.staffId, this.name, this.services, this.net, this.commission);
}

/// A daily site report: who and what was on site, the work done, problems,
/// safety and the plan for the next day.
class SiteReport {
  int? id;
  DateTime date;
  int projectId;
  String? projectName;
  int? partyId;
  String? partyName;
  int? staffId;
  String? staffName;
  int? appointmentId;

  /// sunny, cloudy, windy, rain, dust or hot.
  String? weather;
  String? workDone;
  String? materials;
  String? issues;
  String? safety;
  String? plan;
  DateTime? nextVisit;

  // Site figures; null when not counted.
  double? workers;
  double? engineers;
  double? equipment;
  double? hours;
  double? temp; // °C
  double? concrete; // m³ poured
  double? progress; // project % complete

  SiteReport({
    this.id,
    required this.date,
    required this.projectId,
    this.projectName,
    this.partyId,
    this.partyName,
    this.staffId,
    this.staffName,
    this.appointmentId,
    this.weather,
    this.workDone,
    this.materials,
    this.issues,
    this.safety,
    this.plan,
    this.nextVisit,
    this.workers,
    this.engineers,
    this.equipment,
    this.hours,
    this.temp,
    this.concrete,
    this.progress,
  });

  static const metricKeys = ['workers', 'engineers', 'equipment', 'hours', 'temp', 'concrete', 'progress'];
  static const weathers = ['sunny', 'cloudy', 'windy', 'rain', 'dust', 'hot'];

  double? metric(String k) => switch (k) {
        'workers' => workers,
        'engineers' => engineers,
        'equipment' => equipment,
        'hours' => hours,
        'temp' => temp,
        'concrete' => concrete,
        'progress' => progress,
        _ => null,
      };

  void setMetric(String k, double? v) {
    switch (k) {
      case 'workers':
        workers = v;
      case 'engineers':
        engineers = v;
      case 'equipment':
        equipment = v;
      case 'hours':
        hours = v;
      case 'temp':
        temp = v;
      case 'concrete':
        concrete = v;
      case 'progress':
        progress = v;
    }
  }

  /// Worker-days: workers on site times hours over an 8-hour day.
  double get manDays => (workers ?? 0) * ((hours ?? 8) / 8);

  factory SiteReport.fromMap(Map<String, Object?> m) => SiteReport(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        projectId: m['project_id'] as int,
        projectName: m['project_name'] as String?,
        partyId: m['party_id'] as int?,
        partyName: m['party_name'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        appointmentId: m['appointment_id'] as int?,
        weather: m['weather'] as String?,
        workDone: m['work_done'] as String?,
        materials: m['materials'] as String?,
        issues: m['issues'] as String?,
        safety: m['safety'] as String?,
        plan: m['plan'] as String?,
        nextVisit: _dt(m['next_visit']),
        workers: _dn(m['workers']),
        engineers: _dn(m['engineers']),
        equipment: _dn(m['equipment']),
        hours: _dn(m['hours']),
        temp: _dn(m['temp']),
        concrete: _dn(m['concrete']),
        progress: _dn(m['progress']),
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'project_id': projectId,
        'staff_id': staffId,
        'appointment_id': appointmentId,
        'weather': _s(weather),
        'work_done': _s(workDone),
        'materials': _s(materials),
        'issues': _s(issues),
        'safety': _s(safety),
        'plan': _s(plan),
        'next_visit': _day(nextVisit),
        for (final k in metricKeys) k: metric(k),
      };
}

/// One line of a quotation's bill of quantities.
class QuoteItem {
  String description;
  String? unit;
  double qty;
  double rate;
  String? note;

  QuoteItem({required this.description, this.unit, this.qty = 1, this.rate = 0, this.note});

  double get total => qty * rate;

  factory QuoteItem.fromMap(Map<String, Object?> m) => QuoteItem(
        description: m['description'] as String,
        unit: m['unit'] as String?,
        qty: _d(m['qty']),
        rate: _d(m['rate']),
        note: m['note'] as String?,
      );

  Map<String, Object?> toMap() => {
        'description': description,
        'unit': _s(unit),
        'qty': qty,
        'rate': rate,
        'note': _s(note),
      };

  QuoteItem copy() => QuoteItem.fromMap(toMap());
}

/// A quotation (bill of quantities) for a client, before or during a project.
class Quotation {
  int? id;
  DateTime date;
  int partyId;
  String? partyName;
  int? projectId;
  String? projectName;
  int? staffId;
  String? staffName;
  String? title;

  /// Terms: payment schedule, exclusions, validity.
  String? note;
  int validDays;

  /// draft, sent, accepted or rejected.
  String status;
  double discount;
  List<QuoteItem> items;

  Quotation({
    this.id,
    required this.date,
    required this.partyId,
    this.partyName,
    this.projectId,
    this.projectName,
    this.staffId,
    this.staffName,
    this.title,
    this.note,
    this.validDays = 30,
    this.status = 'draft',
    this.discount = 0,
    List<QuoteItem>? items,
  }) : items = items ?? [];

  static const statuses = ['draft', 'sent', 'accepted', 'rejected'];

  double get subtotal => items.fold(0.0, (a, i) => a + i.total);
  DateTime get validUntil => date.add(Duration(days: validDays));

  factory Quotation.fromMap(Map<String, Object?> m, List<QuoteItem> items) => Quotation(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        partyId: m['party_id'] as int,
        partyName: m['party_name'] as String?,
        projectId: m['project_id'] as int?,
        projectName: m['project_name'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        title: m['title'] as String?,
        note: m['note'] as String?,
        validDays: m['valid_days'] as int? ?? 30,
        status: m['status'] as String? ?? 'draft',
        discount: _d(m['discount']),
        items: items,
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'party_id': partyId,
        'project_id': projectId,
        'staff_id': staffId,
        'title': _s(title),
        'note': _s(note),
        'valid_days': validDays,
        'status': status,
        'discount': discount,
      };
}

/// A priced work item in the company's own rate book, so a quotation line
/// takes one tap.
class WorkItem {
  int? id;
  String name;
  String? unit;
  double rate;
  String? category;
  String? description;

  WorkItem({this.id, required this.name, this.unit, this.rate = 0, this.category, this.description});

  factory WorkItem.fromMap(Map<String, Object?> m) => WorkItem(
        id: m['id'] as int?,
        name: m['name'] as String,
        unit: m['unit'] as String?,
        rate: _d(m['rate']),
        category: m['category'] as String?,
        description: m['description'] as String?,
      );

  Map<String, Object?> toMap() => {
        'name': name,
        'unit': _s(unit),
        'rate': rate,
        'category': _s(category),
        'description': _s(description),
      };

  QuoteItem toItem() => QuoteItem(description: name, unit: unit, qty: 1, rate: rate, note: description);
}

/// A material test (concrete cubes, soil compaction...) or an inspection
/// (rebar before a pour, MEP, municipality...) on a project, and its result.
class Inspection {
  int? id;
  DateTime date;
  int projectId;
  String? projectName;
  int? staffId;
  String? staffName;
  int? reportId;

  /// test or inspection.
  String kind;
  String name;

  /// Where on site, e.g. "Level 2 slab".
  String? location;

  /// requested, passed or failed.
  String status;
  String? result;
  DateTime? resultDate;

  Inspection({
    this.id,
    required this.date,
    required this.projectId,
    this.projectName,
    this.staffId,
    this.staffName,
    this.reportId,
    this.kind = 'test',
    required this.name,
    this.location,
    this.status = 'requested',
    this.result,
    this.resultDate,
  });

  bool get done => status == 'passed' || status == 'failed';

  factory Inspection.fromMap(Map<String, Object?> m) => Inspection(
        id: m['id'] as int?,
        date: DateTime.parse(m['date'] as String),
        projectId: m['project_id'] as int,
        projectName: m['project_name'] as String?,
        staffId: m['staff_id'] as int?,
        staffName: m['staff_name'] as String?,
        reportId: m['report_id'] as int?,
        kind: m['kind'] as String? ?? 'test',
        name: m['name'] as String,
        location: m['location'] as String?,
        status: m['status'] as String? ?? 'requested',
        result: m['result'] as String?,
        resultDate: _dt(m['result_date']),
      );

  Map<String, Object?> toMap() => {
        'date': date.toIso8601String(),
        'project_id': projectId,
        'staff_id': staffId,
        'report_id': reportId,
        'kind': kind,
        'name': name,
        'location': _s(location),
        'status': status,
        'result': _s(result),
        'result_date': resultDate?.toIso8601String(),
      };
}
