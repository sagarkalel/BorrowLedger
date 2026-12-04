import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:characters/characters.dart';
import 'package:flutter/material.dart' as material;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// The PDF package maps Devanagari code points to glyphs without Flutter's
/// script shaping. Render only those text cells with Flutter; ordinary Latin
/// text and currency amounts remain selectable PDF text.
class PdfReportText {
  static Future<pw.Widget> build(
    String value, {
    required double width,
    double fontSize = 9,
    bool bold = false,
    bool alignRight = false,
  }) async {
    final needsShaping = value.runes.any(
      (rune) => rune > 0x7f && rune != 0x20b9,
    );
    if (!needsShaping) {
      return pw.Text(
        value,
        textAlign: alignRight ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      );
    }

    final painter = material.TextPainter(
      text: material.TextSpan(
        text: value,
        style: material.TextStyle(
          fontFamily: 'ExportLatin',
          fontFamilyFallback: const ['ExportDevanagari'],
          fontSize: fontSize,
          fontWeight: bold
              ? material.FontWeight.w700
              : material.FontWeight.w400,
          color: material.Colors.black,
          height: 1.25,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      textAlign: alignRight
          ? material.TextAlign.right
          : material.TextAlign.left,
    )..layout(maxWidth: width);
    const scale = 3.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(scale);
    painter.paint(canvas, ui.Offset.zero);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      math.max(1, (width * scale).ceil()),
      math.max(1, (painter.height * scale).ceil()),
    );
    picture.dispose();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Could not render report text.');
      return pw.Image(
        pw.MemoryImage(data.buffer.asUint8List()),
        width: width,
        height: painter.height,
        fit: pw.BoxFit.fill,
      );
    } finally {
      image.dispose();
      painter.dispose();
    }
  }
}

class PdfReportTable {
  static Future<pw.Widget> build({
    required List<String> headers,
    required List<List<String>> rows,
    required List<double> widths,
    required int detailsColumn,
    double headerFontSize = 9.5,
    double cellFontSize = 9,
    bool boldCells = false,
  }) async {
    assert(headers.length == widths.length);
    final allRows = <pw.TableRow>[];

    Future<pw.TableRow> makeRow(
      List<String> values, {
      required bool header,
      required bool alternate,
    }) async {
      final children = <pw.Widget>[];
      for (var i = 0; i < values.length; i++) {
        children.add(
          pw.Container(
            padding: const pw.EdgeInsets.all(4),
            child: await PdfReportText.build(
              values[i],
              width: widths[i] - 8,
              fontSize: header ? headerFontSize : cellFontSize,
              bold: header || boldCells,
              alignRight: i == values.length - 1,
            ),
          ),
        );
      }
      return pw.TableRow(
        repeat: header,
        decoration: pw.BoxDecoration(
          color: header
              ? PdfColors.grey200
              : alternate
              ? PdfColors.grey100
              : PdfColors.white,
        ),
        children: children,
      );
    }

    allRows.add(await makeRow(headers, header: true, alternate: false));
    var rowNumber = 0;
    for (final source in rows) {
      final chunks = _detailChunks(source[detailsColumn]);
      for (var index = 0; index < chunks.length; index++) {
        final values = List<String>.from(source);
        values[detailsColumn] = chunks[index];
        if (index > 0) {
          for (var column = 0; column < values.length; column++) {
            if (column != detailsColumn) values[column] = '';
          }
        }
        allRows.add(
          await makeRow(values, header: false, alternate: rowNumber.isOdd),
        );
      }
      rowNumber++;
    }
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      columnWidths: {
        for (var i = 0; i < widths.length; i++)
          i: pw.FixedColumnWidth(widths[i]),
      },
      children: allRows,
    );
  }

  static List<String> _detailChunks(String value) {
    final clusters = value.characters.toList();
    if (clusters.length <= 200) return [value];
    return [
      for (var start = 0; start < clusters.length; start += 200)
        clusters.sublist(start, math.min(start + 200, clusters.length)).join(),
    ];
  }
}
