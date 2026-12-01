import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PurchaseRequisitionPdfService {
  static String _text(Object? value) => value?.toString() ?? '';
  static String _date(Object? value) {
    final date = value is Timestamp
        ? value.toDate()
        : DateTime.tryParse(_text(value));
    return date == null
        ? ''
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  static Future<Uint8List> generate(Map<String, dynamic> request) async {
    final logo = await rootBundle.load('assets/images/baj_logo.png');
    final pdf = pw.Document();
    final product = request['requestType'] == 'Product';
    final items = (request['items'] as List? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    pw.Widget table(
      List<List<String>> rows, {
      List<String>? headers,
      Map<int, pw.TableColumnWidth>? widths,
    }) => pw.TableHelper.fromTextArray(
      headers: headers,
      headerCount: headers == null ? 0 : 1,
      data: rows,
      columnWidths: widths,
      border: pw.TableBorder.all(width: .5),
      cellPadding: const pw.EdgeInsets.all(4),
      cellStyle: const pw.TextStyle(fontSize: 9),
      headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      cellAlignment: pw.Alignment.topLeft,
    );
    String choice(String label, bool selected) =>
        '[${selected ? 'X' : ' '}] $label';
    List<String> approvalRow(String label, Object? approval) {
      final record = approval is Map ? approval : const {};
      final approved = record['status'] == 'approved';
      return [
        label,
        approved ? _text(record['title']) : '',
        approved ? _text(record['name']) : '',
        approved ? 'Approved' : '',
        approved ? _date(record['approvedAt']) : '',
      ];
    }

    pw.Widget orderHeading(double before, double after) => table(
      [
        ['PRE-PURCHASE ORDER', 'P.O. FOLLOW-UP'],
      ],
      headers: null,
      widths: {0: pw.FlexColumnWidth(before), 1: pw.FlexColumnWidth(after)},
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (_) => pw.Column(
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Image(
                  pw.MemoryImage(logo.buffer.asUint8List()),
                  width: 50,
                  height: 55,
                  fit: pw.BoxFit.contain,
                ),
                pw.SizedBox(width: 10),
                pw.Expanded(
                  child: pw.Text(
                    'BAJFREIGHT & LOGISTICS LIMITED',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue700,
                    ),
                  ),
                ),
              ],
            ),
            pw.Divider(),
            pw.Align(
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(
                'P U R C H A S E   R E Q U I S I T I O N',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blue800,
                ),
              ),
            ),
            pw.SizedBox(height: 8),
          ],
        ),
        footer: (context) => pw.Column(
          children: [
            pw.Divider(),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 7),
            ),
          ],
        ),
        build: (_) => [
          table([
            [
              'Description of Request',
              '${choice('Product', product)}    ${choice('Service', request['requestType'] == 'Service')}',
              'Purchase Request No.\n${_text(request['prNumber'])}',
            ],
            [
              'Capital Item?',
              '${choice('Yes', request['capitalItem'] == true)}    ${choice('No', request['capitalItem'] == false)}',
              '',
            ],
          ]),
          pw.SizedBox(height: 10),
          pw.Text(
            'Purpose:',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          table(
            [
              [
                choice(
                  'Required for Job',
                  request['purpose'] == 'Required for Job',
                ),
                choice(
                  'Required for Servicing',
                  request['purpose'] == 'Required for Servicing',
                ),
                choice(
                  'Other Purpose (State below)',
                  request['purpose'] == 'Other Purpose',
                ),
              ],
              [
                'File No: ${_text(request['fileNumber'])}',
                'MWR No: ${_text(request['mwrNumber'])}',
                _text(request['otherPurpose']),
              ],
            ],
            widths: {
              0: const pw.FlexColumnWidth(1),
              1: const pw.FlexColumnWidth(1),
              2: const pw.FlexColumnWidth(1.6),
            },
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            _text(request['title']),
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          table(
            [
              [
                'Requested by',
                '',
                _text(request['requestedByName']),
                '',
                _date(request['createdAt']),
              ],
              approvalRow('Approvals (Manager)', request['managerApproval']),
              approvalRow('Approvals (Director)', request['directorApproval']),
              ['Received by', '', '', '', ''],
            ],
            headers: ['', 'Title', 'Name', 'Signature', 'Date'],
            widths: {
              0: const pw.FlexColumnWidth(1.5),
              1: const pw.FlexColumnWidth(1.2),
              2: const pw.FlexColumnWidth(1.6),
              3: const pw.FlexColumnWidth(.8),
              4: const pw.FlexColumnWidth(1),
            },
          ),
          pw.SizedBox(height: 14),
          orderHeading(5.6, 2.8),
          table(
            [
              for (var i = 0; product && i < items.length; i++)
                [
                  '${i + 1}',
                  _text(items[i]['partNumber']),
                  _text(items[i]['description']),
                  _text(items[i]['quantity']),
                  _date(items[i]['requiredDate'] ?? request['requiredDate']),
                  '',
                  '',
                  '',
                ],
              for (var i = product ? items.length : 0; i < 6; i++)
                ['', '', '', '', '', '', '', ''],
            ],
            headers: [
              'Item',
              'Part Number',
              'Description',
              'Qty Req.',
              'Date Req.',
              'Date Order',
              'P.O. #',
              'Date Rec.',
            ],
            widths: {
              0: const pw.FlexColumnWidth(.5),
              1: const pw.FlexColumnWidth(1),
              2: const pw.FlexColumnWidth(2.5),
              3: const pw.FlexColumnWidth(.6),
              4: const pw.FlexColumnWidth(1),
              5: const pw.FlexColumnWidth(1),
              6: const pw.FlexColumnWidth(.8),
              7: const pw.FlexColumnWidth(1),
            },
          ),
          pw.SizedBox(height: 12),
          orderHeading(5, 3),
          table(
            [
              [
                product ? '' : _text(request['serviceDetails']),
                product ? '' : _date(request['requiredDate']),
                '',
                '',
                '',
              ],
              for (var i = 0; i < 3; i++) ['', '', '', '', ''],
            ],
            widths: {
              0: const pw.FlexColumnWidth(4),
              1: const pw.FlexColumnWidth(1),
              2: const pw.FlexColumnWidth(1),
              3: const pw.FlexColumnWidth(1),
              4: const pw.FlexColumnWidth(1),
            },
            headers: [
              'Provide details of service required',
              'Date Req.',
              'Date Order',
              'P.O. #',
              'Date Rec.',
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text('Comments:', style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 4),
          pw.Text(
            _text(request['comments']),
            style: const pw.TextStyle(fontSize: 9),
          ),
          for (var i = 0; i < 2; i++)
            pw.Container(
              height: 14,
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(width: .4, color: PdfColors.grey600),
                ),
              ),
            ),
        ],
      ),
    );
    return pdf.save();
  }
}
