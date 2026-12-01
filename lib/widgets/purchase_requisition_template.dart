import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class PurchaseRequisitionTemplate extends StatelessWidget {
  const PurchaseRequisitionTemplate({
    super.key,
    required this.request,
    this.header,
  });
  final Map<String, dynamic> request;
  final Widget? header;

  String _text(Object? value) => value?.toString() ?? '';
  String _date(Object? value) {
    final date = value is Timestamp
        ? value.toDate()
        : DateTime.tryParse(_text(value));
    return date == null
        ? ''
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Widget _table(
    List<List<String>> rows, {
    List<String>? headers,
    Map<int, TableColumnWidth>? widths,
  }) => Table(
    border: TableBorder.all(color: Colors.black87, width: .7),
    columnWidths: widths,
    defaultVerticalAlignment: TableCellVerticalAlignment.top,
    children: [
      if (headers != null)
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFECECEC)),
          children: [for (final header in headers) _cell(header, bold: true)],
        ),
      for (final row in rows)
        TableRow(children: [for (final value in row) _cell(value)]),
    ],
  );

  Widget _cell(String text, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        height: 1.25,
        color: Colors.black,
        fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
      ),
    ),
  );

  String _choice(String label, bool checked) =>
      '[${checked ? 'X' : ' '}] $label';

  List<String> _approval(String label, Object? value) {
    final approval = value is Map ? value : const {};
    final approved = approval['status'] == 'approved';
    return [
      label,
      approved ? _text(approval['title']) : '',
      approved ? _text(approval['name']) : '',
      approved ? 'Approved' : '',
      approved ? _date(approval['approvedAt']) : '',
    ];
  }

  Widget _groupHeading(double before, double after) => _table(
    [],
    headers: ['PRE-PURCHASE ORDER', 'P.O. FOLLOW-UP'],
    widths: {0: FlexColumnWidth(before), 1: FlexColumnWidth(after)},
  );

  @override
  Widget build(BuildContext context) {
    final product = request['requestType'] == 'Product';
    final items = (request['items'] as List? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(
          760.0,
          math.min(1000.0, constraints.maxWidth - 32),
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            children: [
              ?header,
              Center(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Container(
                    width: width,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFD6E4F5)),
                      boxShadow: const [
                        BoxShadow(color: Color(0x14000000), blurRadius: 14),
                      ],
                    ),
                    child: SelectionArea(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Image.asset(
                                'assets/images/baj_logo.png',
                                width: 65,
                                height: 65,
                                fit: BoxFit.contain,
                              ),
                              const SizedBox(width: 14),
                              const Expanded(
                                child: Text(
                                  'BAJFREIGHT & LOGISTICS LIMITED',
                                  style: TextStyle(
                                    color: Color(0xFF0F5FB8),
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(color: Colors.black87),
                          const Text(
                            'P U R C H A S E   R E Q U I S I T I O N',
                            style: TextStyle(
                              color: Color(0xFF0F5FB8),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _table([
                            [
                              'Description of Request',
                              '${_choice('Product', product)}    ${_choice('Service', request['requestType'] == 'Service')}',
                              'Purchase Request No.\n${_text(request['prNumber'])}',
                            ],
                            [
                              'Capital Item?',
                              '${_choice('Yes', request['capitalItem'] == true)}    ${_choice('No', request['capitalItem'] == false)}',
                              '',
                            ],
                          ]),
                          const SizedBox(height: 14),
                          const Text(
                            'Purpose:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          _table(
                            [
                              [
                                _choice(
                                  'Required for Job',
                                  request['purpose'] == 'Required for Job',
                                ),
                                _choice(
                                  'Required for Servicing',
                                  request['purpose'] ==
                                      'Required for Servicing',
                                ),
                                _choice(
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
                              0: const FlexColumnWidth(1),
                              1: const FlexColumnWidth(1),
                              2: const FlexColumnWidth(1.6),
                            },
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _text(request['title']),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _table(
                            [
                              [
                                'Requested by',
                                '',
                                _text(request['requestedByName']),
                                '',
                                _date(request['createdAt']),
                              ],
                              _approval(
                                'Approvals (Manager)',
                                request['managerApproval'],
                              ),
                              _approval(
                                'Approvals (Director)',
                                request['directorApproval'],
                              ),
                              ['Received by', '', '', '', ''],
                            ],
                            headers: ['', 'Title', 'Name', 'Signature', 'Date'],
                            widths: {
                              0: const FlexColumnWidth(1.5),
                              1: const FlexColumnWidth(1.2),
                              2: const FlexColumnWidth(1.6),
                              3: const FlexColumnWidth(.8),
                              4: const FlexColumnWidth(1),
                            },
                          ),
                          const SizedBox(height: 16),
                          _groupHeading(5.6, 2.8),
                          _table(
                            [
                              for (var i = 0; product && i < items.length; i++)
                                [
                                  '${i + 1}',
                                  _text(items[i]['partNumber']),
                                  _text(items[i]['description']),
                                  _text(items[i]['quantity']),
                                  _date(
                                    items[i]['requiredDate'] ??
                                        request['requiredDate'],
                                  ),
                                  '',
                                  '',
                                  '',
                                ],
                              for (
                                var i = product ? items.length : 0;
                                i < 6;
                                i++
                              )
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
                              0: const FlexColumnWidth(.5),
                              1: const FlexColumnWidth(1),
                              2: const FlexColumnWidth(2.5),
                              3: const FlexColumnWidth(.6),
                              4: const FlexColumnWidth(1),
                              5: const FlexColumnWidth(1),
                              6: const FlexColumnWidth(.8),
                              7: const FlexColumnWidth(1),
                            },
                          ),
                          const SizedBox(height: 16),
                          _groupHeading(5, 3),
                          _table(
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
                            headers: [
                              'Provide details of service required',
                              'Date Req.',
                              'Date Order',
                              'P.O. #',
                              'Date Rec.',
                            ],
                            widths: {
                              0: const FlexColumnWidth(4),
                              1: const FlexColumnWidth(1),
                              2: const FlexColumnWidth(1),
                              3: const FlexColumnWidth(1),
                              4: const FlexColumnWidth(1),
                            },
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Comments:',
                            style: TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _text(request['comments']),
                            style: const TextStyle(fontSize: 12),
                          ),
                          const Divider(),
                          const Divider(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
