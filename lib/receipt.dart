import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'app_state.dart';
import 'db.dart';
import 'models.dart';
import 'screens/pdf_preview.dart';
import 'zatca.dart';

pw.Font? _font;

Future<pw.Font> cairoFont() async => _font ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo.ttf'));

pw.Font? _titleFont;

/// Lalezar for Arabic headings, Cairo otherwise.
Future<pw.Font> _title() async => app.lang == 'ar'
    ? _titleFont ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Lalezar-Regular.ttf'))
    : cairoFont();

PdfPageFormat _format() {
  switch (app.paperSize) {
    case '58':
      return PdfPageFormat.roll57;
    case 'a4':
      return PdfPageFormat.a4;
    default:
      return PdfPageFormat.roll80;
  }
}

pw.MemoryImage? logoImage() {
  if (app.logo.isEmpty) return null;
  try {
    return pw.MemoryImage(base64.decode(app.logo));
  } catch (_) {
    return null;
  }
}

/// A deduction: "- $ 1.00" left to right; "-1.00 ر.س" in Arabic, where a
/// separate minus sign ends up on the wrong side of the amount.
String _minus(double v) => app.rtl ? app.money(-v) : '- ${app.money(v)}';

/// Builds the sale receipt as a PDF sized for the chosen paper.
Future<Uint8List> receiptPdf(Sale s) async {
  if (app.paperSize == 'a4') return invoiceA4Pdf(s);
  final font = await cairoFont();
  final title = await _title();
  final fmt = _format();
  final roll = app.paperSize != 'a4';
  final dir = app.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  final small = pw.TextStyle(fontSize: roll ? 8 : 10);
  final bold = pw.TextStyle(fontSize: roll ? 9 : 11, fontWeight: pw.FontWeight.bold);
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
  final logo = logoImage();
  // Phase 2: the QR signed when the sale was saved; otherwise Phase 1.
  final signed = s.id == null || !app.zatcaEnabled ? null : await Db.zatcaDoc(s.id!, '388');
  final qr = signed?['qr'] as String? ??
      (app.zatcaEnabled ? zatcaQr(seller: app.storeName, vatNumber: app.taxNumber, sale: s) : null);

  pw.Widget row(String k, String v, {pw.TextStyle? st}) => pw.Row(children: [
        pw.Expanded(child: pw.Text(k, style: st ?? small)),
        pw.Text(v, style: st ?? small),
      ]);

  doc.addPage(pw.Page(
    pageFormat: roll ? fmt.copyWith(marginLeft: 6, marginRight: 6, marginTop: 8, marginBottom: 8) : fmt,
    textDirection: dir,
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      if (logo != null)
        pw.Center(
          child: pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Image(logo, height: roll ? 48 : 72, fit: pw.BoxFit.contain),
          ),
        ),
      pw.Text(app.storeName.isEmpty ? tr('app') : app.storeName,
          textAlign: pw.TextAlign.center, style: pw.TextStyle(font: title, fontSize: roll ? 14 : 20)),
      if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, textAlign: pw.TextAlign.center, style: small),
      if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, textAlign: pw.TextAlign.center, style: small),
      if (app.taxNumber.isNotEmpty)
        pw.Text('${tr('tax_number')}: ${app.taxNumber}', textAlign: pw.TextAlign.center, style: small),
      if (app.zatcaEnabled)
        pw.Text(tr('simplified_tax_invoice'), textAlign: pw.TextAlign.center, style: bold),
      pw.SizedBox(height: 6),
      row('${tr('invoice')} #${s.id}', app.dateTime(s.date)),
      if (s.partyName != null) row(tr('customer'), s.partyName!),
      if (s.projectName != null) row(tr('project'), s.projectName!),
      if (s.voided) pw.Text(tr('voided'), textAlign: pw.TextAlign.center, style: bold),
      pw.Divider(thickness: 0.5),
      for (final it in s.items) ...[
        pw.Text(it.name, style: bold),
        row('${app.number(it.qty)} × ${app.money(it.price)}', app.money(it.total)),
      ],
      pw.Divider(thickness: 0.5),
      row(tr('subtotal'), app.money(s.subtotal)),
      if (s.discount > 0) row(tr('discount'), _minus(s.discount)),
      if (s.service > 0) row(tr('service'), app.money(s.service)),
      if (s.tax > 0) row(tr('tax'), app.money(s.tax)),
      row(tr('total'), app.money(s.total), st: pw.TextStyle(fontSize: roll ? 11 : 14, fontWeight: pw.FontWeight.bold)),
      if (s.retention > 0) ...[
        row(tr(s.retentionReleased ? 'retention_released' : 'retention_held'), app.money(s.retention)),
        if (!s.retentionReleased) row(tr('due_now'), app.money(s.billed), st: bold),
      ],
      row('${tr('paid')} (${tr(s.method)})', app.money(s.paid)),
      if (s.due > 0.004) row(tr('due'), app.money(s.due), st: bold),
      if (app.receiptFooter.isNotEmpty) ...[
        pw.SizedBox(height: 8),
        pw.Text(app.receiptFooter, textAlign: pw.TextAlign.center, style: small),
      ],
      pw.SizedBox(height: 6),
      if (qr != null)
        pw.Center(
          child: pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: qr,
            // The signed Phase 2 code holds much more data: print it larger.
            width: signed != null ? (roll ? 130 : 160) : (roll ? 90 : 120),
            height: signed != null ? (roll ? 130 : 160) : (roll ? 90 : 120),
          ),
        )
      else
        pw.BarcodeWidget(
          barcode: pw.Barcode.code128(),
          data: 'INV${s.id}',
          height: 28,
          drawText: false,
        ),
    ]),
  ));
  return doc.save();
}

/// The full invoice on an A4 page, whatever the receipt paper: store and
/// customer details, an items table, totals and the ZATCA QR code.
Future<Uint8List> invoiceA4Pdf(Sale s) async {
  final font = await cairoFont();
  final title = await _title();
  final logo = logoImage();
  final customer = s.partyId == null ? null : await Db.party(s.partyId!);
  final signed = s.id == null || !app.zatcaEnabled ? null : await Db.zatcaDoc(s.id!, '388');
  final qr = signed?['qr'] as String? ??
      (app.zatcaEnabled ? zatcaQr(seller: app.storeName, vatNumber: app.taxNumber, sale: s) : null);
  final heading = app.zatcaEnabled
      ? tr('simplified_tax_invoice')
      : (s.tax > 0 ? tr('tax_invoice') : tr('invoice'));

  const accent = PdfColor.fromInt(0xFF1E3A5F);
  const line = PdfColor.fromInt(0xFFD5DCE4);
  const shade = PdfColor.fromInt(0xFFF3F6F9);
  const small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
  const normal = pw.TextStyle(fontSize: 10);
  const bold = pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold);
  // Wider word gaps: Arabic words such as "سعر الوحدة" otherwise run together.
  const head = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white, wordSpacing: 1.8);

  pw.Widget cell(String text, {int flex = 2, pw.TextStyle? style, bool num = false}) => pw.Expanded(
        flex: flex,
        child: pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: pw.Text(text, style: style ?? normal, textAlign: num ? pw.TextAlign.end : pw.TextAlign.start),
        ),
      );

  pw.Widget itemRow(List<String> c, {pw.TextStyle? style, PdfColor? color}) => pw.Container(
        decoration: pw.BoxDecoration(
          color: color,
          border: const pw.Border(bottom: pw.BorderSide(color: line, width: 0.5)),
        ),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          cell(c[0], flex: 1, style: style),
          cell(c[1], flex: 8, style: style),
          cell(c[2], flex: 2, style: style, num: true),
          cell(c[3], flex: 3, style: style, num: true),
          cell(c[4], flex: 3, style: style, num: true),
        ]),
      );

  pw.Widget total(String k, String v, {bool strong = false}) => pw.Container(
        padding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: strong ? 6 : 3),
        color: strong ? accent : null,
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(k, style: strong ? head.copyWith(fontSize: 11, wordSpacing: 1) : normal)),
          pw.Text(v, style: strong ? head.copyWith(fontSize: 11, wordSpacing: 1) : normal),
        ]),
      );

  pw.Widget info(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 2),
        child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
          pw.Text('$k: ', style: small),
          pw.Text(v, style: bold),
        ]),
      );

  final store = app.storeName.isEmpty ? tr('app') : app.storeName;
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font), title: '$heading ${s.id}');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 30),
    textDirection: app.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    footer: (ctx) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: line, width: 0.5))),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text(app.receiptFooter, style: small)),
        // Word and numbers apart: mixed in one Arabic text, the spaces collapse.
        pw.Text(tr('page'), style: small),
        pw.SizedBox(width: 4),
        pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: small, textDirection: pw.TextDirection.ltr),
      ]),
    ),
    build: (_) => [
      // Store on one side, the invoice title and number on the other, and
      // the logo centred between them.
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(store, style: pw.TextStyle(font: title, fontSize: 20, color: accent)),
            if (app.storeNameAlt.isNotEmpty) pw.Text(app.storeNameAlt, style: bold.copyWith(color: accent)),
            if (app.storeAddress.isNotEmpty) pw.Text(app.storeAddress, style: small),
            if (app.storePhone.isNotEmpty) pw.Text(app.storePhone, style: small),
            if (app.taxNumber.isNotEmpty) pw.Text('${tr('tax_number')}: ${app.taxNumber}', style: small),
          ]),
        ),
        if (logo != null)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12),
            child: pw.Image(logo, height: 80, width: 140, fit: pw.BoxFit.contain),
          )
        else
          pw.SizedBox(width: 20),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text(heading, style: pw.TextStyle(font: title, fontSize: 22, color: accent)),
            pw.SizedBox(height: 6),
            info(tr('invoice'), '#${s.id}'),
            info(tr('date'), app.dateTime(s.date)),
            info(tr('method'), tr(s.method)),
            if (s.projectName != null) info(tr('project'), s.projectName!),
            if (s.staffName != null) info(tr('engineer'), s.staffName!),
            if (s.voided)
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 6),
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.red, width: 1.5)),
                child: pw.Text(tr('voided'), style: pw.TextStyle(fontSize: 14, color: PdfColors.red)),
              ),
          ]),
        ),
      ]),
      pw.SizedBox(height: 14),
      pw.Container(height: 2, color: accent),
      pw.SizedBox(height: 12),
      // Bill to.
      pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(color: shade, borderRadius: pw.BorderRadius.circular(4)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(tr('bill_to'), style: small),
          pw.Text(customer?.name ?? s.partyName ?? tr('walk_in'), style: bold.copyWith(fontSize: 12)),
          if ((customer?.vatNo ?? '').isNotEmpty) pw.Text('${tr('vat_number')}: ${customer!.vatNo}', style: normal),
          if ((customer?.crNo ?? '').isNotEmpty) pw.Text('${tr('cr_no')}: ${customer!.crNo}', style: normal),
          if ((customer?.nationalId ?? '').isNotEmpty)
            pw.Text('${tr('national_id')}: ${customer!.nationalId}', style: normal),
          if ((customer?.contact ?? '').isNotEmpty)
            pw.Text('${tr('contact_person')}: ${customer!.contact}', style: normal),
          if ((customer?.phone ?? '').isNotEmpty) pw.Text('${tr('phone')}: ${customer!.phone}', style: normal),
          if ((customer?.email ?? '').isNotEmpty) pw.Text('${tr('email')}: ${customer!.email}', style: normal),
          if ((customer?.address ?? '').isNotEmpty) pw.Text('${tr('address')}: ${customer!.address}', style: normal),
        ]),
      ),
      pw.SizedBox(height: 14),
      // Items: rows of a Row, since pw.Table does not follow right-to-left.
      itemRow(['#', tr('description'), tr('qty'), tr('unit_price'), tr('total')], style: head, color: accent),
      for (var i = 0; i < s.items.length; i++)
        itemRow([
          '${i + 1}',
          s.items[i].name,
          app.number(s.items[i].qty),
          app.money(s.items[i].price),
          app.money(s.items[i].total),
        ], color: i.isOdd ? shade : null),
      pw.SizedBox(height: 14),
      // Note and QR on one side, totals on the other.
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if ((s.note ?? '').isNotEmpty) ...[
              pw.Text(tr('note'), style: small),
              pw.Text(s.note!, style: normal),
              pw.SizedBox(height: 10),
            ],
            if (qr != null)
              pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qr, width: 120, height: 120)
            else
              pw.BarcodeWidget(
                  barcode: pw.Barcode.code128(), data: 'INV${s.id}', width: 140, height: 32, drawText: false),
          ]),
        ),
        pw.SizedBox(width: 20),
        pw.SizedBox(
          width: 230,
          child: pw.Column(children: [
            total(tr('subtotal'), app.money(s.subtotal)),
            if (s.discount > 0) total(tr('discount'), _minus(s.discount)),
            if (s.service > 0) total(tr('service'), app.money(s.service)),
            if (s.tax > 0)
              total(app.taxRate > 0 ? '${tr('tax')} (${app.number(app.taxRate)}%)' : tr('tax'), app.money(s.tax)),
            pw.SizedBox(height: 4),
            total(tr('total'), app.money(s.total), strong: true),
            pw.SizedBox(height: 4),
            if (s.retention > 0) ...[
              total(tr(s.retentionReleased ? 'retention_released' : 'retention_held'), _minus(s.retention)),
              if (!s.retentionReleased) total(tr('due_now'), app.money(s.billed)),
            ],
            total('${tr('paid')} (${tr(s.method)})', app.money(s.paid)),
            if (s.due > 0.004) total(tr('due'), app.money(s.due)),
          ]),
        ),
      ]),
    ],
  ));
  return doc.save();
}

Future<void> printInvoiceA4(Sale s) async {
  await previewPdf(await invoiceA4Pdf(s), 'invoice-${s.id}', title: '${tr('invoice')} #${s.id}');
}

/// Shares a generic A4 report.
/// Opens a generic A4 report in the preview, to print or share.
Future<void> sharePdfReport(String title, List<(String, List<(String, String)>)> sections) async {
  await previewPdf(await reportPdf(title, sections), 'report', title: title);
}

/// A generic A4 report: a title and sections of (label, value) rows.
Future<Uint8List> reportPdf(String title, List<(String, List<(String, String)>)> sections) async {
  final font = await cairoFont();
  final titleFont = await _title();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    textDirection: app.rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    header: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(app.storeName.isEmpty ? tr('app') : app.storeName,
          style: pw.TextStyle(font: titleFont, fontSize: 18)),
      pw.Text(title, style: const pw.TextStyle(fontSize: 12)),
      pw.SizedBox(height: 8),
    ]),
    build: (_) => [
      for (final s in sections) ...[
        pw.Container(
          color: PdfColors.blue50,
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(s.$1, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ),
        for (final r in s.$2)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 4),
            child: pw.Row(children: [pw.Expanded(child: pw.Text(r.$1)), pw.Text(r.$2)]),
          ),
        pw.SizedBox(height: 10),
      ],
    ],
  ));
  return doc.save();
}

/// Opens the receipt in the preview; [direct] sends it straight to the
/// printer (auto print after a sale).
Future<void> printReceipt(Sale s, {bool direct = false}) async {
  final bytes = await receiptPdf(s);
  if (direct) {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'invoice-${s.id}', format: _format());
    return;
  }
  await previewPdf(bytes, 'invoice-${s.id}', title: '${tr('invoice')} #${s.id}', format: _format());
}

Future<void> shareReceipt(Sale s) async {
  await Printing.sharePdf(bytes: await receiptPdf(s), filename: 'invoice-${s.id}.pdf');
}
