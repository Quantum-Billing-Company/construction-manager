import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'app_state.dart';
import 'db.dart';
import 'models.dart';
import 'receipt.dart';
import 'screens/pdf_preview.dart';

/// A4 papers for the client and the site: quotation, daily site report,
/// test request and result, and the project statement. They use the print
/// language from Settings, which can differ from the app's.

pw.Font? _lalezar;
Future<pw.Font> _titleFont(String lang) async => lang == 'ar'
    ? _lalezar ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Lalezar-Regular.ttf'))
    : cairoFont();

const _accent = PdfColor.fromInt(0xFFB23C00);
const _line = PdfColor.fromInt(0xFFE2D6CC);
const _shade = PdfColor.fromInt(0xFFFBF3EC);
const _small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
const _normal = pw.TextStyle(fontSize: 10.5);
const _bold = pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold);
const _head = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white, wordSpacing: 1.8);

/// Everything a printout needs about who, where and when.
class PrintContext {
  final Party? client;
  final Project? project;
  final Staff? engineer;
  final DateTime date;
  final String lang;
  PrintContext(this.client, this.project, this.engineer, this.date, {String? lang}) : lang = lang ?? app.printLang;

  String t(String key) => app.tIn(lang, key);
  bool get rtl => lang == 'ar';

  /// [v] in the print language's money format.
  String money(num v) => app.money(v);
}

Future<PrintContext> printContext({int? partyId, int? projectId, int? staffId, required DateTime date}) async {
  final project = await Db.project(projectId);
  final client = await Db.party(partyId ?? project?.partyId ?? -1);
  final eng = await Db.staffMember(staffId);
  return PrintContext(client, project, eng, date);
}

pw.Widget _letterhead(PrintContext c, pw.Font title) {
  final logo = logoImage();
  final store = app.storeName.isEmpty ? c.t('app') : app.storeName;
  final eng = c.engineer;
  return pw.Column(children: [
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(store, style: pw.TextStyle(font: title, fontSize: 18, color: _accent)),
          if (app.storeNameAlt.isNotEmpty) pw.Text(app.storeNameAlt, style: _bold.copyWith(color: _accent)),
          if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, style: _small),
          if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, style: _small),
          if (app.taxNumber.isNotEmpty) pw.Text('${c.t('vat_number')}: ${app.taxNumber}', style: _small),
        ]),
      ),
      if (logo != null)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12),
          child: pw.Image(logo, height: 70, width: 120, fit: pw.BoxFit.contain),
        )
      else
        pw.SizedBox(width: 20),
      pw.Expanded(
        child: eng == null
            ? pw.SizedBox()
            : pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text('${c.t('eng')} ${eng.name}', style: pw.TextStyle(font: title, fontSize: 15, color: _accent)),
                if ((eng.specialty ?? '').isNotEmpty) pw.Text(eng.specialty!, style: _bold),
                if ((eng.license ?? '').isNotEmpty) pw.Text('${c.t('license_no')}: ${eng.license}', style: _small),
              ]),
      ),
    ]),
    pw.SizedBox(height: 10),
    pw.Container(height: 2, color: _accent),
  ]);
}

pw.Widget _titleBand(String text, pw.Font title) => pw.Container(
      margin: const pw.EdgeInsets.symmetric(vertical: 10),
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(color: _shade, borderRadius: pw.BorderRadius.circular(4)),
      child: pw.Text(text, style: pw.TextStyle(font: title, fontSize: 17, color: _accent)),
    );

pw.Widget _kv(String k, String v) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
        pw.Text('$k: ', style: _small),
        pw.Flexible(child: pw.Text(v, style: _bold)),
      ]),
    );

/// The client and the project: who it is for and where.
pw.Widget _clientBox(PrintContext c, {String? number, List<(String, String)> extra = const []}) {
  final p = c.client;
  final pr = c.project;
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(4)),
    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(
        flex: 3,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (p != null) _kv(c.t('client'), p.name),
          if ((p?.contact ?? '').isNotEmpty) _kv(c.t('contact_person'), p!.contact!),
          if ((p?.vatNo ?? '').isNotEmpty) _kv(c.t('vat_number'), p!.vatNo!),
          if ((p?.phone ?? '').isNotEmpty) _kv(c.t('phone'), p!.phone!),
          if (pr != null) _kv(c.t('project'), '${pr.name} (${pr.code})'),
          if ((pr?.location ?? '').isNotEmpty) _kv(c.t('location'), pr!.location!),
        ]),
      ),
      pw.Expanded(
        flex: 2,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          if (number != null) _kv(c.t('number'), number),
          _kv(c.t('date'), app.date(c.date)),
          for (final e in extra) _kv(e.$1, e.$2),
        ]),
      ),
    ]),
  );
}

pw.Widget _signatures(PrintContext c, {String? left, String? right}) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 36),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Container(width: 180, height: 0.8, color: PdfColors.grey600),
            pw.SizedBox(height: 3),
            pw.Text(left ?? c.t('engineer_signature'), style: _small),
            if (c.engineer != null) pw.Text('${c.t('eng')} ${c.engineer!.name}', style: _bold),
          ]),
        ),
        if (right != null)
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Container(width: 180, height: 0.8, color: PdfColors.grey600),
              pw.SizedBox(height: 3),
              pw.Text(right, style: _small),
            ]),
          ),
        pw.Container(
          width: 110,
          height: 70,
          alignment: pw.Alignment.center,
          decoration:
              pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(40)),
          child: pw.Text(c.t('stamp'), style: _small),
        ),
      ]),
    );

Future<Uint8List> _page(PrintContext c, String heading, List<pw.Widget> Function(pw.Font title) body,
    {String? number, List<(String, String)> extra = const [], pw.Widget? signatures}) async {
  final font = await cairoFont();
  final title = await _titleFont(c.lang);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: heading);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 28),
    textDirection: c.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    header: (ctx) => ctx.pageNumber == 1
        ? pw.SizedBox()
        : pw.Text('${c.project?.name ?? c.client?.name ?? ''}  •  $heading', style: _small),
    footer: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line, width: 0.5))),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(app.receiptFooter, style: _small)),
        pw.Text(c.t('page'), style: _small),
        pw.SizedBox(width: 4),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: _small, textDirection: pw.TextDirection.ltr),
      ]),
    ),
    build: (_) => [
      _letterhead(c, title),
      _titleBand(heading, title),
      _clientBox(c, number: number, extra: extra),
      pw.SizedBox(height: 12),
      ...body(title),
      signatures ?? _signatures(c),
    ],
  ));
  return doc.save();
}

pw.Widget _section(String label, String? text) => (text ?? '').trim().isEmpty
    ? pw.SizedBox()
    : pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 10),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(label, style: _bold.copyWith(color: _accent)),
          pw.SizedBox(height: 2),
          pw.Text(text!.trim(), style: _normal),
        ]),
      );

pw.Widget _cell(String text, {int flex = 2, pw.TextStyle? style, bool num = false}) => pw.Expanded(
      flex: flex,
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: pw.Text(text, style: style ?? _normal, textAlign: num ? pw.TextAlign.end : pw.TextAlign.start),
      ),
    );

pw.Widget _total(String k, String v, {bool strong = false}) => pw.Container(
      padding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: strong ? 6 : 3),
      color: strong ? _accent : null,
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(k, style: strong ? _head.copyWith(fontSize: 11) : _normal)),
        pw.Text(v, style: strong ? _head.copyWith(fontSize: 11) : _normal),
      ]),
    );

/// A quotation: the bill of quantities, totals with VAT, terms and signatures.
Future<Uint8List> quotationPdf(Quotation q) async {
  final c = await printContext(partyId: q.partyId, projectId: q.projectId, staffId: q.staffId, date: q.date);
  final sub = r2(q.subtotal);
  final dis = r2(q.discount.clamp(0, sub).toDouble());
  final (tax, total) = app.applyTax(sub - dis);
  return _page(
    c,
    c.t('quotation'),
    number: '${q.id ?? ''}',
    extra: [(c.t('valid_until'), app.date(q.validUntil))],
    signatures: _signatures(c, left: c.t('prepared_by'), right: c.t('client_acceptance')),
    (title) => [
      if ((q.title ?? '').isNotEmpty) pw.Text(q.title!, style: _bold.copyWith(fontSize: 13)),
      pw.SizedBox(height: 6),
      pw.Container(
        color: _accent,
        child: pw.Row(children: [
          _cell('#', flex: 1, style: _head),
          _cell(c.t('description'), flex: 8, style: _head),
          _cell(c.t('unit'), flex: 2, style: _head),
          _cell(c.t('qty'), flex: 2, style: _head, num: true),
          _cell(c.t('rate'), flex: 3, style: _head, num: true),
          _cell(c.t('total'), flex: 3, style: _head, num: true),
        ]),
      ),
      for (var i = 0; i < q.items.length; i++)
        pw.Container(
          decoration: pw.BoxDecoration(
            color: i.isOdd ? _shade : null,
            border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
          ),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            _cell('${i + 1}', flex: 1),
            pw.Expanded(
              flex: 8,
              child: pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(q.items[i].description, style: _bold),
                  if ((q.items[i].note ?? '').isNotEmpty) pw.Text(q.items[i].note!, style: _small),
                ]),
              ),
            ),
            _cell(q.items[i].unit ?? '', flex: 2),
            _cell(app.number(q.items[i].qty), flex: 2, num: true),
            _cell(app.money(q.items[i].rate), flex: 3, num: true),
            _cell(app.money(q.items[i].total), flex: 3, num: true),
          ]),
        ),
      pw.SizedBox(height: 12),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: _section(c.t('terms'), q.note)),
        pw.SizedBox(width: 20),
        pw.SizedBox(
          width: 230,
          child: pw.Column(children: [
            _total(c.t('subtotal'), app.money(sub)),
            if (dis > 0) _total(c.t('discount'), app.money(-dis)),
            if (tax > 0)
              _total(app.taxRate > 0 ? '${c.t('tax')} (${app.number(app.taxRate)}%)' : c.t('tax'), app.money(tax)),
            pw.SizedBox(height: 4),
            _total(c.t('total'), app.money(total), strong: true),
          ]),
        ),
      ]),
    ],
  );
}

String metricsLine(SiteReport r, String Function(String) t) {
  String n(double x) => app.number(x);
  return [
    for (final k in SiteReport.metricKeys)
      if (r.metric(k) != null) '${t('m_$k')} ${n(r.metric(k)!)}${t('mu_$k').isEmpty ? '' : ' ${t('mu_$k')}'}',
  ].join('   •   ');
}

/// A daily site report, for the client, the consultant or the company's file.
Future<Uint8List> siteReportPdf(SiteReport r, {List<Inspection> tests = const []}) async {
  final c = await printContext(projectId: r.projectId, staffId: r.staffId, date: r.date);
  return _page(
    c,
    c.t('site_report'),
    number: '${r.id ?? ''}',
    extra: [if (r.weather != null) (c.t('weather'), c.t('w_${r.weather}'))],
    signatures: _signatures(c, right: c.t('consultant_signature')),
    (title) => [
      _section(c.t('site_figures'), metricsLine(r, c.t)),
      _section(c.t('work_done'), r.workDone),
      _section(c.t('materials'), r.materials),
      _section(c.t('issues'), r.issues),
      _section(c.t('safety'), r.safety),
      _section(c.t('plan'), r.plan),
      if (tests.isNotEmpty)
        _section(
          c.t('tests_inspections'),
          tests
              .map((o) => '${o.name}${(o.location ?? '').isEmpty ? '' : ' (${o.location})'}: ${c.t('is_${o.status}')}'
                  '${(o.result ?? '').isEmpty ? '' : ' - ${o.result}'}')
              .join('\n'),
        ),
      if (r.nextVisit != null) _section(c.t('next_visit'), app.date(r.nextVisit!)),
    ],
  );
}

/// A request for material tests or inspections, one box to tick a line.
Future<Uint8List> inspectionRequestPdf(List<Inspection> items) async {
  final first = items.first;
  final c = await printContext(projectId: first.projectId, staffId: first.staffId, date: first.date);
  pw.Widget group(String kind) {
    final list = items.where((o) => o.kind == kind).toList();
    if (list.isEmpty) return pw.SizedBox();
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(c.t(kind == 'test' ? 'material_tests' : 'inspections'), style: _bold.copyWith(color: _accent, fontSize: 12)),
        pw.SizedBox(height: 4),
        for (final o in list)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: pw.Row(children: [
              pw.Container(width: 10, height: 10, decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.8))),
              pw.SizedBox(width: 8),
              pw.Expanded(
                  child: pw.Text('${o.name}${(o.location ?? '').isEmpty ? '' : '  -  ${o.location}'}', style: _normal)),
            ]),
          ),
      ]),
    );
  }

  final heading = items.every((o) => o.kind == 'inspection') ? c.t('inspection_request') : c.t('test_request');
  return _page(c, heading, (title) => [group('test'), group('inspection')]);
}

/// The result of a test or inspection, for the client or the consultant.
Future<Uint8List> inspectionResultPdf(Inspection o) async {
  final c = await printContext(projectId: o.projectId, staffId: o.staffId, date: o.resultDate ?? o.date);
  return _page(
    c,
    c.t('test_result'),
    number: '${o.id ?? ''}',
    extra: [(c.t('status'), c.t('is_${o.status}'))],
    (title) => [
      _section(c.t(o.kind == 'test' ? 'test_name' : 'inspection_name'), o.name),
      _section(c.t('location_on_site'), o.location),
      _section(c.t('result'), o.result),
    ],
  );
}

/// The project statement: contract, progress, invoices, payments and
/// retention, for the client; [withCosts] adds costs and profit for the
/// company's own file.
Future<Uint8List> projectStatementPdf(Project p, {bool withCosts = false}) async {
  final c = await printContext(partyId: p.partyId, projectId: p.id, staffId: p.managerId, date: DateTime.now());
  final m = await Db.projectMoney(p.id!);
  final sales = (await Db.projectSales(p.id!)).where((s) => !s.voided).toList().reversed.toList();
  return _page(
    c,
    c.t('project_statement'),
    extra: [
      (c.t('status'), c.t('ps_${p.status}')),
      (c.t('progress'), '${app.number(p.progress)}%'),
      if (p.start != null) (c.t('start_date'), app.date(p.start!)),
      if (p.end != null) (c.t('end_date'), app.date(p.end!)),
    ],
    signatures: _signatures(c),
    (title) => [
      pw.Container(
        color: _accent,
        child: pw.Row(children: [
          _cell(c.t('invoice'), flex: 2, style: _head),
          _cell(c.t('date'), flex: 3, style: _head),
          _cell(c.t('total'), flex: 3, style: _head, num: true),
          _cell(c.t('retention'), flex: 3, style: _head, num: true),
          _cell(c.t('paid'), flex: 3, style: _head, num: true),
          _cell(c.t('due'), flex: 3, style: _head, num: true),
        ]),
      ),
      for (var i = 0; i < sales.length; i++)
        pw.Container(
          decoration: pw.BoxDecoration(
            color: i.isOdd ? _shade : null,
            border: const pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
          ),
          child: pw.Row(children: [
            _cell('#${sales[i].id}', flex: 2),
            _cell(app.date(sales[i].date), flex: 3),
            _cell(app.money(sales[i].total), flex: 3, num: true),
            _cell(app.money(sales[i].heldRetention), flex: 3, num: true),
            _cell(app.money(sales[i].paid), flex: 3, num: true),
            _cell(app.money(sales[i].due), flex: 3, num: true),
          ]),
        ),
      pw.SizedBox(height: 14),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(children: [
            _total(c.t('contract_value'), app.money(m.contract)),
            _total(c.t('invoiced'), app.money(m.invoiced)),
            _total(c.t('to_invoice'), app.money(m.toInvoice)),
            _total(c.t('collected'), app.money(m.collected)),
            _total(c.t('retention_held'), app.money(m.retention)),
          ]),
        ),
        pw.SizedBox(width: 20),
        if (!withCosts)
          pw.Expanded(child: pw.SizedBox())
        else
        pw.Expanded(
          child: pw.Column(children: [
            _total(c.t('materials_cost'), app.money(m.materials)),
            _total(c.t('purchases'), app.money(m.purchases)),
            _total(c.t('expenses'), app.money(m.expenses)),
            if (m.labour > 0) _total(c.t('labour_cost'), app.money(m.labour)),
            _total(c.t('profit'), app.money(m.profit), strong: true),
          ]),
        ),
      ]),
      pw.SizedBox(height: 10),
      _section(c.t('scope_note'), p.note),
    ],
  );
}

/// Every paper opens in the preview first; print or share from there.
Future<void> printPdf(Uint8List bytes, String name, {String? title}) => previewPdf(bytes, name, title: title);

Future<void> sharePdf(Uint8List bytes, String name) => Printing.sharePdf(bytes: bytes, filename: '$name.pdf');
