import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'core.dart';

String _csvField(String s) => '"${s.replaceAll('"', '""')}"';

Future<void> exportRekapCsv(BuildContext context, DateTime day, Map<String, dynamic> d) async {
  final menu = (d['menu'] as List).cast<Map>();
  final cat = (d['catatan'] as List).cast<Map>();
  final b = StringBuffer('\uFEFFjenis,nama,kode,porsi,jumlah,catatan\n');
  b.writeln('ringkasan,"Total porsi",,${d['porsi']},,');
  b.writeln('ringkasan,"Jumlah pesanan",,,${d['pesanan']},');
  b.writeln('ringkasan,"Belum lunas (tidak dihitung)",,,${d['belum_lunas']},');
  for (final m in menu) {
    b.writeln('menu,${_csvField('${m['menu']}')},,${m['porsi']},,');
  }
  for (final c in cat) {
    b.writeln('catatan,,${_csvField('${c['kode']}')},,${c['jumlah']},${_csvField('${c['catatan']}')}');
  }
  final bytes = Uint8List.fromList(utf8.encode(b.toString()));
  await Share.shareXFiles(
    [XFile.fromData(bytes, name: 'rekap-${iso(day)}.csv', mimeType: 'text/csv')],
    text: 'Rekap produksi ${fmtDate(day)}',
  );
}

Future<void> exportRekapPdf(BuildContext context, DateTime day, Map<String, dynamic> d) async {
  final menu = (d['menu'] as List).cast<Map>();
  final cat = (d['catatan'] as List).cast<Map>();
  final doc = pw.Document();
  final bold = pw.Font.helveticaBold();
  final reg = pw.Font.helvetica();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    build: (_) => [
      pw.Text('SANTAP - Rekap Produksi', style: pw.TextStyle(font: bold, fontSize: 18)),
      pw.SizedBox(height: 4),
      pw.Text(fmtDate(day), style: pw.TextStyle(font: reg, fontSize: 12)),
      pw.Text('Dicetak ${DateFormat('d MMM yyyy HH:mm', 'id_ID').format(DateTime.now())}',
          style: pw.TextStyle(font: reg, fontSize: 9, color: PdfColors.grey600)),
      pw.SizedBox(height: 12),
      pw.TableHelper.fromTextArray(
        headers: ['Total porsi', 'Jumlah pesanan', 'Belum lunas (tidak dihitung)'],
        data: [['${d['porsi']}', '${d['pesanan']}', '${d['belum_lunas']}']],
        headerStyle: pw.TextStyle(font: bold, fontSize: 10),
        cellStyle: pw.TextStyle(font: reg, fontSize: 10),
        cellAlignment: pw.Alignment.centerLeft,
      ),
      pw.SizedBox(height: 16),
      pw.Text('Yang harus dimasak', style: pw.TextStyle(font: bold, fontSize: 13)),
      pw.SizedBox(height: 6),
      if (menu.isEmpty)
        pw.Text('Belum ada pesanan terkonfirmasi.', style: pw.TextStyle(font: reg, fontSize: 10))
      else
        pw.TableHelper.fromTextArray(
          headers: ['Menu', 'Porsi'],
          data: [for (final m in menu) ['${m['menu']}', '${m['porsi']}']],
          headerStyle: pw.TextStyle(font: bold, fontSize: 10),
          cellStyle: pw.TextStyle(font: reg, fontSize: 10),
          cellAlignment: pw.Alignment.centerLeft,
          columnWidths: {0: const pw.FlexColumnWidth(4), 1: const pw.FlexColumnWidth(1)},
        ),
      pw.SizedBox(height: 16),
      pw.Text('Catatan khusus', style: pw.TextStyle(font: bold, fontSize: 13)),
      pw.SizedBox(height: 6),
      if (cat.isEmpty)
        pw.Text('Tidak ada catatan.', style: pw.TextStyle(font: reg, fontSize: 10))
      else
        for (final c in cat)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.RichText(
              text: pw.TextSpan(children: [
                pw.TextSpan(
                  text: '${c['kategori'] == 'alergi' ? '[ALERGI] ' : ''}${c['catatan']} ',
                  style: pw.TextStyle(font: c['kategori'] == 'alergi' ? bold : reg, fontSize: 10,
                      color: c['kategori'] == 'alergi' ? PdfColors.red700 : PdfColors.black),
                ),
                pw.TextSpan(
                  text: '(${kategoriLabel(c['kategori'])} · ${c['kode']} · x${c['jumlah']})',
                  style: pw.TextStyle(font: reg, fontSize: 9, color: PdfColors.grey600),
                ),
              ]),
            ),
          ),
    ],
  ));
  final bytes = await doc.save();
  await Share.shareXFiles(
    [XFile.fromData(bytes, name: 'rekap-${iso(day)}.pdf', mimeType: 'application/pdf')],
    text: 'Rekap produksi ${fmtDate(day)}',
  );
}
