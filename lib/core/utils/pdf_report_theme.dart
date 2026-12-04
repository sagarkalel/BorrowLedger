import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfReportTheme {
  static pw.ThemeData? _theme;

  static Future<pw.ThemeData> load() async {
    final cachedTheme = _theme;
    if (cachedTheme != null) return cachedTheme;

    final fontData = await rootBundle.load(
      'assets/fonts/NotoSansDevanagari-Regular.ttf',
    );
    final latinRegularData = await rootBundle.load(
      'assets/fonts/Roboto-Regular.ttf',
    );
    final latinMediumData = await rootBundle.load(
      'assets/fonts/Roboto-Medium.ttf',
    );
    final devanagari = pw.Font.ttf(fontData);
    return _theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(latinRegularData),
      bold: pw.Font.ttf(latinMediumData),
      fontFallback: [devanagari],
    );
  }
}
