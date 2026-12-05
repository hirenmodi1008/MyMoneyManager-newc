import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Builds portable report files from the exact rows already used by CSV export.
///
/// The XLSX writer emits a minimal Office Open XML workbook using inline strings
/// and numeric cells. User-controlled text is never written as a formula.
class ReportExportService {
  static Future<Uint8List> buildPdf({
    required String title,
    required String subtitle,
    required List<String> headers,
    required List<List<String>> rows,
  }) async {
    final latin = pw.Font.helvetica();
    final latinBold = pw.Font.helveticaBold();
    final gujarati = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansGujarati-Regular.ttf'),
    );
    final gujaratiBold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansGujarati-Bold.ttf'),
    );
    final devanagari = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSerifDevanagari-Regular.ttf'),
    );
    final devanagariBold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSerifDevanagari-Bold.ttf'),
    );

    final document = pw.Document();
    final dataRows = rows.length > 1 ? rows.skip(1).toList() : <List<String>>[];
    final displayRows = dataRows.map((row) {
      String value(int index) => index < row.length ? row[index] : '';
      return <String>[
        value(0),
        value(1),
        value(2),
        value(3),
        value(4),
        value(6),
      ];
    }).toList();

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(
          base: latin,
          bold: latinBold,
          fontFallback: [gujarati, gujaratiBold, devanagari, devanagariBold],
        ),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title,
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                )),
            pw.SizedBox(height: 4),
            pw.Text(subtitle, style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 12),
          ],
        ),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            '${context.pageNumber} / ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8),
          ),
        ),
        build: (context) => [
          if (displayRows.isEmpty)
            pw.Text('No report records for the selected period.')
          else
            pw.TableHelper.fromTextArray(
              headers: headers,
              data: displayRows,
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8,
              ),
              cellStyle: const pw.TextStyle(fontSize: 7),
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColors.grey300),
              cellAlignment: pw.Alignment.centerLeft,
              columnWidths: {
                0: const pw.FlexColumnWidth(1.1),
                1: const pw.FlexColumnWidth(0.9),
                2: const pw.FlexColumnWidth(0.7),
                3: const pw.FlexColumnWidth(1.2),
                4: const pw.FlexColumnWidth(2.0),
                5: const pw.FlexColumnWidth(1.0),
              },
            ),
        ],
      ),
    );
    return Uint8List.fromList(await document.save());
  }

  static Uint8List buildXlsx({required List<List<String>> rows}) {
    final archive = Archive();
    final sheetRows = <String>[];
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      final cells = <String>[];
      final row = rows[rowIndex];
      for (var columnIndex = 0; columnIndex < row.length; columnIndex++) {
        final reference = '${_columnName(columnIndex + 1)}${rowIndex + 1}';
        final value = row[columnIndex];
        final numericColumn = rowIndex > 0 &&
            (columnIndex == 5 || columnIndex == 6 || columnIndex == 7);
        final number = numericColumn ? num.tryParse(value) : null;
        if (number != null && number.isFinite) {
          cells.add('<c r="$reference"><v>$number</v></c>');
        } else {
          cells.add(
            '<c r="$reference" t="inlineStr"><is><t xml:space="preserve">'
            '${_xmlEscape(value)}</t></is></c>',
          );
        }
      }
      sheetRows.add('<row r="${rowIndex + 1}">${cells.join()}</row>');
    }

    final worksheet = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>${sheetRows.join()}</sheetData>
</worksheet>''';
    const workbook = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
 xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
 <sheets><sheet name="Financial Report" sheetId="1" r:id="rId1"/></sheets>
</workbook>''';
    const contentTypes =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
 <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
 <Default Extension="xml" ContentType="application/xml"/>
 <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
 <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
</Types>''';
    const packageRels =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
 <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';
    const workbookRels =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
 <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
</Relationships>''';

    _addArchiveFile(archive, '[Content_Types].xml', contentTypes);
    _addArchiveFile(archive, '_rels/.rels', packageRels);
    _addArchiveFile(archive, 'xl/workbook.xml', workbook);
    _addArchiveFile(archive, 'xl/_rels/workbook.xml.rels', workbookRels);
    _addArchiveFile(archive, 'xl/worksheets/sheet1.xml', worksheet);

    final encoded = ZipEncoder().encode(archive);
    if (encoded == null)
      throw StateError('Could not encode the Excel workbook.');
    return Uint8List.fromList(encoded);
  }

  static void _addArchiveFile(Archive archive, String name, String value) {
    final bytes = Uint8List.fromList(utf8.encode(value));
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  static String _xmlEscape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _columnName(int column) {
    var value = column;
    var result = '';
    while (value > 0) {
      final remainder = (value - 1) % 26;
      result = String.fromCharCode(65 + remainder) + result;
      value = (value - 1) ~/ 26;
    }
    return result;
  }
}
