import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';

import '../models/material_item.dart';
import '../models/product.dart';
import '../models/production_record.dart';
import '../utils.dart';

enum ReportPeriod { today, week, month, all }

extension ReportPeriodX on ReportPeriod {
  String get label => switch (this) {
    ReportPeriod.today => 'Сегодня',
    ReportPeriod.week => 'Неделя',
    ReportPeriod.month => 'Месяц',
    ReportPeriod.all => 'Весь период',
  };

  DateTime? get start {
    final now = DateTime.now();
    return switch (this) {
      ReportPeriod.today => DateTime(now.year, now.month, now.day),
      ReportPeriod.week => now.subtract(const Duration(days: 7)),
      ReportPeriod.month => DateTime(now.year, now.month, 1),
      ReportPeriod.all => null,
    };
  }
}

/// Генерация выписок XLSX (через пакет excel) и DOCX (валидный OOXML).
abstract final class ReportService {
  static List<ProductionRecord> filterRecords(
    List<ProductionRecord> records,
    ReportPeriod period,
  ) {
    final start = period.start;
    if (start == null) return records;
    return records.where((r) => !r.createdAt.isBefore(start)).toList();
  }

  // ------------------------------------------------------------------ XLSX
  static Uint8List buildXlsx({
    required List<MaterialItem> materials,
    required List<Product> products,
    required List<ProductionRecord> records,
  }) {
    final book = Excel.createExcel();
    book.rename('Sheet1', 'Остатки склада');

    final stock = book['Остатки склада'];
    _setWidths(stock, [28, 8, 12, 14, 20, 14, 14]);
    _row(stock, 0, [
      'Наименование',
      'Ед.',
      'Остаток',
      'Цена, ₽',
      'Стоимость остатка, ₽',
      'Мин. порог',
      'Статус',
    ], header: true);
    var stockTotal = 0.0;
    for (var i = 0; i < materials.length; i++) {
      final m = materials[i];
      stockTotal += m.stockValue;
      _row(stock, i + 1, [
        m.name,
        m.unit,
        m.stock,
        m.price,
        m.stockValue,
        m.minThreshold,
        m.isLow ? 'КРИТИЧЕСКИЙ' : 'В норме',
      ]);
    }
    _row(stock, materials.length + 1, [
      'ИТОГО',
      '',
      '',
      '',
      stockTotal,
      '',
      '',
    ], bold: true);

    final catalog = book['Каталог и себестоимость'];
    _setWidths(catalog, [30, 36, 14, 18, 18, 16]);
    _row(catalog, 0, [
      'Изделие',
      'Описание',
      'Компонентов',
      'Себестоимость, ₽',
      'Цена продажи, ₽',
      'Прибыль, ₽',
    ], header: true);
    var costTotal = 0.0;
    var saleTotal = 0.0;
    for (var i = 0; i < products.length; i++) {
      final p = products[i];
      costTotal += p.cost;
      saleTotal += p.salePrice;
      _row(catalog, i + 1, [
        p.name,
        p.description,
        p.components.length,
        p.cost,
        p.salePrice,
        p.profit,
      ]);
    }
    _row(catalog, products.length + 1, [
      'ИТОГО',
      '',
      '',
      costTotal,
      saleTotal,
      saleTotal - costTotal,
    ], bold: true);

    final history = book['История производства и списаний'];
    _setWidths(history, [18, 26, 10, 24, 8, 12, 14, 16, 20, 16]);
    _row(history, 0, [
      'Дата',
      'Изделие',
      'Кол-во',
      'Материал',
      'Ед.',
      'Расход',
      'Цена, ₽',
      'Сумма, ₽',
      'Себестоимость партии, ₽',
      'Прибыль партии, ₽',
    ], header: true);
    var rowIndex = 1;
    var spentTotal = 0.0;
    var recordCostTotal = 0.0;
    var recordProfitTotal = 0.0;
    for (final record in records) {
      recordCostTotal += record.cost;
      recordProfitTotal += record.profit;
      if (record.items.isEmpty) {
        _row(history, rowIndex++, [
          dateTimeStr(record.createdAt),
          record.productName,
          record.quantity,
          '—',
          '',
          0,
          0,
          0,
          record.cost,
          record.profit,
        ]);
        continue;
      }
      for (final item in record.items) {
        spentTotal += item.amount;
        _row(history, rowIndex++, [
          dateTimeStr(record.createdAt),
          record.productName,
          record.quantity,
          item.materialName,
          item.unit,
          item.quantity,
          item.price,
          item.amount,
          record.cost,
          record.profit,
        ]);
      }
    }
    _row(history, rowIndex, [
      'ИТОГО',
      '',
      '',
      '',
      '',
      '',
      '',
      spentTotal,
      recordCostTotal,
      recordProfitTotal,
    ], bold: true);

    final bytes = book.save();
    if (bytes == null)
      throw const FormatException('Не удалось сформировать XLSX');
    return Uint8List.fromList(bytes);
  }

  static void _setWidths(Sheet sheet, List<double> widths) {
    for (var i = 0; i < widths.length; i++) {
      sheet.setColumnWidth(i, widths[i]);
    }
  }

  static void _row(
    Sheet sheet,
    int row,
    List<Object> values, {
    bool header = false,
    bool bold = false,
  }) {
    for (var col = 0; col < values.length; col++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
      );
      final value = values[col];
      if (value is int) {
        cell.value = IntCellValue(value);
      } else if (value is num) {
        cell.value = DoubleCellValue(value.toDouble());
      } else {
        cell.value = TextCellValue(value.toString());
      }
      if (header) {
        cell.cellStyle = CellStyle(
          bold: true,
          backgroundColorHex: ExcelColor.fromHexString('FF263238'),
          fontColorHex: ExcelColor.white,
        );
      } else if (bold) {
        cell.cellStyle = CellStyle(bold: true);
      }
    }
  }

  // ------------------------------------------------------------------ DOCX
  static Uint8List buildDocx({
    required List<MaterialItem> materials,
    required List<Product> products,
    required List<ProductionRecord> records,
    required ReportPeriod period,
  }) {
    final now = DateTime.now();
    final body = StringBuffer();

    body.write(_paragraph('Выписка «Мой склад»', style: 'Title'));
    body.write(_paragraph('Дата выписки: ${dateTimeStr(now)}'));
    body.write(_paragraph('Период: ${period.label}'));
    body.write(_paragraph(''));

    body.write(_paragraph('1. Остатки склада', style: 'Heading1'));
    final stockRows = <List<String>>[
      ['Наименование', 'Ед.', 'Остаток', 'Цена, ₽', 'Сумма, ₽', 'Порог'],
      for (final m in materials)
        [
          m.name,
          m.unit,
          fmt(m.stock),
          fmt(m.price),
          fmt(m.stockValue),
          fmt(m.minThreshold),
        ],
    ];
    body.write(_table(stockRows));
    body.write(
      _paragraph(
        'Итого стоимость остатков: ${money(materials.fold(0.0, (s, m) => s + m.stockValue))}',
        bold: true,
      ),
    );
    body.write(_paragraph(''));

    body.write(_paragraph('2. Каталог и себестоимость', style: 'Heading1'));
    final catalogRows = <List<String>>[
      ['Изделие', 'Себестоимость, ₽', 'Цена продажи, ₽', 'Прибыль, ₽'],
      for (final p in products)
        [p.name, fmt(p.cost), fmt(p.salePrice), fmt(p.profit)],
    ];
    body.write(_table(catalogRows));
    body.write(_paragraph(''));

    body.write(_paragraph('3. Произведено за период', style: 'Heading1'));
    final producedRows = <List<String>>[
      ['Дата', 'Изделие', 'Кол-во', 'Себестоимость, ₽', 'Прибыль, ₽'],
      for (final r in records)
        [
          dateTimeStr(r.createdAt),
          r.productName,
          '${r.quantity}',
          fmt(r.cost),
          fmt(r.profit),
        ],
    ];
    body.write(_table(producedRows));
    body.write(
      _paragraph(
        'Итого себестоимость партий: ${money(records.fold(0.0, (s, r) => s + r.cost))}',
        bold: true,
      ),
    );
    body.write(
      _paragraph(
        'Итого прибыль: ${money(records.fold(0.0, (s, r) => s + r.profit))}',
        bold: true,
      ),
    );
    body.write(_paragraph(''));

    body.write(
      _paragraph('4. Потраченные материалы за период', style: 'Heading1'),
    );
    final aggregated = <String, Map<String, dynamic>>{};
    for (final record in records) {
      for (final item in record.items) {
        final entry = aggregated.putIfAbsent(
          item.materialName,
          () => {'unit': item.unit, 'qty': 0.0, 'amount': 0.0},
        );
        entry['qty'] = (entry['qty'] as double) + item.quantity;
        entry['amount'] = (entry['amount'] as double) + item.amount;
      }
    }
    final spentRows = <List<String>>[
      ['Материал', 'Ед.', 'Расход', 'Сумма, ₽'],
      for (final entry in aggregated.entries)
        [
          entry.key,
          entry.value['unit'] as String,
          fmt(entry.value['qty'] as double),
          fmt(entry.value['amount'] as double),
        ],
    ];
    body.write(_table(spentRows));
    body.write(
      _paragraph(
        'Итого потрачено материалов: ${money(aggregated.values.fold(0.0, (s, v) => s + (v['amount'] as double)))}',
        bold: true,
      ),
    );
    body.write(_paragraph(''));

    final document =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    ${body.toString()}
    <w:sectPr>
      <w:pgSz w:w="11906" w:h="16838"/>
      <w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="709" w:footer="709" w:gutter="0"/>
    </w:sectPr>
  </w:body>
</w:document>''';

    final styles = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:docDefaults><w:rPrDefault><w:rPr>
    <w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Arial"/><w:sz w:val="22"/>
  </w:rPr></w:rPrDefault></w:docDefaults>
  <w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>
  <w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/>
    <w:rPr><w:b/><w:sz w:val="40"/><w:color w:val="1F6F63"/></w:rPr></w:style>
  <w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/>
    <w:rPr><w:b/><w:sz w:val="28"/><w:color w:val="263238"/></w:rPr></w:style>
</w:styles>''';

    final contentTypes =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
  <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>''';

    final rootRels = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
</Relationships>''';

    final docRels = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''';

    final core =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
  xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/"
  xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <dc:title>Выписка Мой склад</dc:title>
  <dc:creator>Мой склад</dc:creator>
  <dcterms:created xsi:type="dcterms:W3CDTF">${now.toUtc().toIso8601String()}</dcterms:created>
</cp:coreProperties>''';

    final app = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">
  <Application>Мой склад</Application>
</Properties>''';

    final archive = Archive();
    void add(String name, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add('[Content_Types].xml', contentTypes);
    add('_rels/.rels', rootRels);
    add('word/document.xml', document);
    add('word/_rels/document.xml.rels', docRels);
    add('word/styles.xml', styles);
    add('docProps/core.xml', core);
    add('docProps/app.xml', app);

    final zipped = ZipEncoder().encode(archive);
    if (zipped == null)
      throw const FormatException('Не удалось сформировать DOCX');
    return Uint8List.fromList(zipped);
  }

  static String _paragraph(
    String text, {
    String style = 'Normal',
    bool bold = false,
  }) {
    final runProps = bold ? '<w:rPr><w:b/></w:rPr>' : '';
    return '<w:p><w:pPr><w:pStyle w:val="$style"/></w:pPr>'
        '<w:r>$runProps<w:t xml:space="preserve">${_esc(text)}</w:t></w:r></w:p>';
  }

  static String _table(List<List<String>> rows) {
    if (rows.isEmpty) return '';
    final cols = rows.first.length;
    final grid = List.filled(cols, '<w:gridCol w:w="3000"/>').join();
    final borders = <String>['top', 'left', 'bottom', 'right', 'insideH', 'insideV']
        .map(
          (side) =>
              '<w:$side w:val="single" w:sz="4" w:space="0" w:color="B0BEC5"/>',
        )
        .join();
    final buffer = StringBuffer(
      '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/>'
      '<w:tblBorders>$borders</w:tblBorders></w:tblPr>'
      '<w:tblGrid>$grid</w:tblGrid>',
    );
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      buffer.write('<w:tr>');
      for (final cell in rows[rowIndex]) {
        buffer.write(
          '<w:tc><w:tcPr><w:tcW w:w="3000" w:type="dxa"/></w:tcPr>'
          '${_paragraph(cell, bold: rowIndex == 0)}</w:tc>',
        );
      }
      buffer.write('</w:tr>');
    }
    buffer.write('</w:tbl>');
    return buffer.toString();
  }

  static String _esc(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
