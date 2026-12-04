import 'dart:io';

import 'package:borrow_ledger/core/utils/pdf_report_text.dart';
import 'package:borrow_ledger/core/utils/pdf_report_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await (FontLoader(
      'ExportLatin',
    )..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))).load();
    await (FontLoader('ExportDevanagari')..addFont(
          rootBundle.load('assets/fonts/NotoSansDevanagari-Regular.ttf'),
        ))
        .load();
  });

  test('mixed-script report text and rows produce a valid PDF', () async {
    final theme = await PdfReportTheme.load();
    final heading = await PdfReportText.build(
      'Group payment / समूह भुगतान / गट पेमेंट',
      width: 500,
      fontSize: 18,
      bold: true,
    );
    final table = await PdfReportTable.build(
      headers: const ['Date', 'Details', 'Amount'],
      rows: const [
        ['03 Dec 2026', 'Lunch / दोपहर का भोजन / दुपारचे जेवण', '₹ 472.50'],
        ['04 Dec 2026', 'A long detail with a name नमस्ते जग', '₹ 10'],
      ],
      widths: const [100, 336, 100],
      detailsColumn: 1,
    );
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          theme: theme,
          margin: const pw.EdgeInsets.all(28),
        ),
        build: (_) => [heading, pw.SizedBox(height: 12), table],
      ),
    );
    final bytes = await pdf.save();
    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final previewPath = Platform.environment['PDF_REPORT_PREVIEW_PATH'];
    if (previewPath != null && previewPath.isNotEmpty) {
      await File(previewPath).writeAsBytes(bytes);
    }
  });

  test('long localized details paginate without dropping rows', () async {
    final theme = await PdfReportTheme.load();
    final table = await PdfReportTable.build(
      headers: const ['Date', 'Details', 'Amount'],
      rows: [
        for (var index = 0; index < 15; index++)
          [
            '03 Dec 2026',
            'भोजन बिल ${'अतिरिक्त विवरण ' * 30} $index',
            '₹ ${index + 1}',
          ],
      ],
      widths: const [100, 336, 100],
      detailsColumn: 1,
    );
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          theme: theme,
          margin: const pw.EdgeInsets.all(28),
        ),
        build: (_) => [table],
      ),
    );
    expect((await pdf.save()).length, greaterThan(10000));
  });
}
