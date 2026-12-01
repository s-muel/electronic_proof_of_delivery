import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/purchase_requisition_service.dart';
import 'purchase_requisition_form.dart';
import 'purchase_requisition_preview.dart';

class PurchaseRequisitionsScreen extends StatefulWidget {
  const PurchaseRequisitionsScreen({
    super.key,
    this.managerMode = false,
    this.managementMode = false,
    this.procurementMode = false,
    this.procurementManagerMode = false,
    this.procurementManagerId,
    this.summaryOnly = false,
    this.onOpenSummary,
    this.initialStatus,
    this.procurementQueue,
    this.onOpenProcurement,
  });
  final bool managerMode;
  final bool managementMode;
  final bool procurementMode;
  final bool procurementManagerMode;
  final String? procurementManagerId;
  final bool summaryOnly;
  final ValueChanged<String>? onOpenSummary;
  final String? initialStatus;
  final List<String>? procurementQueue;
  final void Function(String, Map<String, dynamic>)? onOpenProcurement;

  @override
  State<PurchaseRequisitionsScreen> createState() =>
      _PurchaseRequisitionsScreenState();
}

class _PurchaseRequisitionsScreenState
    extends State<PurchaseRequisitionsScreen> {
  static const _blue = Color(0xFF0F5FB8);
  static const _ink = Color(0xFF172033);
  static const _requestStatuses = [
    'All Purchase Requests',
    'Drafts',
    'Pending Approvals',
    'Action Required',
    'Submitted',
    'Processing',
    'PO Ready',
  ];
  List<String> get _statuses => widget.procurementManagerMode
      ? [
          'All Purchase Requests',
          'Awaiting My Review',
          'Approved',
          'Returned for Revision',
        ]
      : widget.procurementMode
      ? [
          'Pending Approvals',
          'Received',
          'Evaluation & Selection',
          'Review & Approval',
          'Returned for Revision',
        ]
      : _requestStatuses;
  static const _statusColors = {
    'Drafts': Color(0xFF8D6E63),
    'Pending Approvals': Color(0xFFF2C230),
    'Action Required': Color(0xFFD84343),
    'Action Completed': Color(0xFF0F5FB8),
    'Submitted': Color(0xFF2E944B),
    'Approved': Color(0xFF2E944B),
    'PO Ready': Color(0xFF2E944B),
    'Received': Color(0xFF2E944B),
    'Evaluation & Selection': Color(0xFF0F5FB8),
    'Review & Approval': Color(0xFF8D6E63),
    'Returned for Revision': Color(0xFFD84343),
    'Awaiting My Review': Color(0xFFF2C230),
    'All Purchase Requests': Color(0xFF0F5FB8),
    'Processing': Color(0xFF0F5FB8),
  };
  final _search = TextEditingController();
  String? _status;
  DateTime? _month;
  bool _closed = false;
  bool _cardView = true;

  bool _isProcessing(Map<String, dynamic> data) => const {
    'Evaluation & Selection',
    'Review & Approval',
  }.contains(data['status']);

  int _countForStatus(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> records,
    String status,
  ) {
    if (status == 'All Purchase Requests') return records.length;
    if (status == 'Processing') {
      return records.where((record) => _isProcessing(record.data())).length;
    }
    return records
        .where((record) => _displayStatus(record.data()) == status)
        .length;
  }

  List<String> get _summaryStatuses => widget.procurementManagerMode
      ? [
          'All Purchase Requests',
          'Awaiting My Review',
          'Approved',
          'Returned for Revision',
        ]
      : widget.managerMode
      ? [
          'Pending Approvals',
          'Action Required',
          'Action Completed',
          widget.managementMode ? 'Approved' : 'Submitted',
        ]
      : _statuses;

  String _displayStatus(Map<String, dynamic> data) {
    if (widget.procurementManagerMode) {
      final review = (data['procurement'] as Map?)?['review'] as Map?;
      if (review?['managerId'] != widget.procurementManagerId) {
        return '${data['status']}';
      }
      return switch (review?['status']) {
        'pending' => 'Awaiting My Review',
        'approved' => 'Approved',
        'returned' => 'Returned for Revision',
        _ => 'Not Assigned',
      };
    }
    if (widget.procurementMode && data['status'] == 'Submitted') {
      return 'Received';
    }
    if (widget.procurementMode &&
        (data['procurement'] as Map?)?['review'] is Map &&
        (data['procurement']['review'] as Map)['status'] == 'returned') {
      return 'Returned for Revision';
    }
    if (widget.managementMode &&
        ((data['directorApproval'] as Map?)?['status'] == 'approved' ||
            data['status'] == 'Submitted')) {
      return 'Approved';
    }
    if (widget.managerMode &&
        data['status'] == 'Pending Approvals' &&
        data['actionRequired'] is Map &&
        (!(data['managerApproval'] is Map &&
                data['managerApproval']['status'] == 'approved') ||
            data['actionResponse'] is Map)) {
      return 'Action Completed';
    }
    return '${data['status']}';
  }

  Widget _filterOption(String label, bool selected, {Color? color}) => Row(
    children: [
      if (color != null) ...[
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: Text(
          label,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            color: selected ? _blue : _ink,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
      if (selected) ...[
        const SizedBox(width: 6),
        const Icon(Icons.check_rounded, size: 16, color: _blue),
      ],
    ],
  );

  void _openRequest(QueryDocumentSnapshot<Map<String, dynamic>> record) {
    if (widget.procurementMode &&
        widget.onOpenProcurement != null &&
        [
          'Submitted',
          'Received',
          'Evaluation & Selection',
          'Review & Approval',
          'PO Ready',
        ].contains(record.data()['status'])) {
      widget.onOpenProcurement!(record.id, record.data());
      return;
    }
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) =>
            !widget.managerMode &&
                !widget.procurementMode &&
                record.data()['status'] == 'Drafts'
            ? PurchaseRequisitionForm(id: record.id, initial: record.data())
            : PurchaseRequisitionPreview(
                id: record.id,
                initial: record.data(),
                managerReview: widget.managerMode,
                allowEditing: !widget.procurementMode,
              ),
      ),
    );
  }

  String _date(Map<String, dynamic> data) {
    final date = (data['createdAt'] as Timestamp?)?.toDate();
    return date == null
        ? '—'
        : MaterialLocalizations.of(context).formatCompactDate(date);
  }

  Widget _statusBadge(String status) {
    final color = _statusColors[status] ?? _blue;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _approvalIndicator(String label, Object? approval) {
    final approved = approval is Map && approval['status'] == 'approved';
    final color = approved ? const Color(0xFF2E944B) : const Color(0xFF64748B);
    return Tooltip(
      message: '$label ${approved ? 'approved' : 'approval pending'}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            approved ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            '$label ${approved ? 'approved' : 'pending'}',
            style: TextStyle(fontSize: 12, color: color),
          ),
        ],
      ),
    );
  }

  Widget _requestCards(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> records,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 1000
          ? 3
          : constraints.maxWidth >= 650
          ? 2
          : 1;
      final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final record in records)
            SizedBox(
              width: width,
              child: Material(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFFD6E4F5)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _openRequest(record),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 16,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${record.data()['prNumber'] ?? 'Draft'}',
                              style: const TextStyle(
                                color: _blue,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            _statusBadge(_displayStatus(record.data())),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${record.data()['title']}',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${record.data()['requestType']} · ${_date(record.data())}',
                                style: const TextStyle(
                                  color: Color(0xFF5B718C),
                                ),
                              ),
                            ),
                            const Icon(Icons.chevron_right, color: _blue),
                          ],
                        ),
                        if (widget.managerMode) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Requested by ${record.data()['requestedByName'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF5B718C),
                            ),
                          ),
                        ],
                        if (widget.managementMode)
                          Text(
                            'Approving Manager: ${record.data()['approvalManagerName'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF5B718C),
                            ),
                          ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 16,
                          runSpacing: 6,
                          children: [
                            if (!widget.managerMode)
                              _approvalIndicator(
                                'Manager',
                                record.data()['managerApproval'],
                              ),
                            _approvalIndicator(
                              'Director',
                              record.data()['directorApproval'],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _requestTable(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> records,
  ) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: constraints.maxWidth),
        child: DataTable(
          showCheckboxColumn: false,
          headingRowColor: const WidgetStatePropertyAll(Color(0xFFEAF3FF)),
          columns: [
            for (final label in [
              'PR No.',
              'Request title',
              'Type',
              'Created',
              'Status',
              '',
            ])
              DataColumn(label: Text(label)),
          ],
          rows: [
            for (final record in records)
              DataRow(
                onSelectChanged: (_) => _openRequest(record),
                cells: [
                  DataCell(Text('${record.data()['prNumber'] ?? 'Draft'}')),
                  DataCell(
                    SizedBox(
                      width: 260,
                      child: Text(
                        '${record.data()['title']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  DataCell(Text('${record.data()['requestType']}')),
                  DataCell(Text(_date(record.data()))),
                  DataCell(_statusBadge(_displayStatus(record.data()))),
                  DataCell(
                    TextButton(
                      onPressed: () => _openRequest(record),
                      child: const Text('Open'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
  late var _requests = widget.procurementMode
      ? PurchaseRequisitionService.watchProcurementRequests()
      : widget.managerMode
      ? PurchaseRequisitionService.watchApprovals(
          directorOnly: widget.managementMode,
        )
      : PurchaseRequisitionService.watchMyRequests();

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
  }

  String _loadError(Object? error) {
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' =>
          'Your account needs access to purchase requisitions. Please contact your administrator.',
        'unauthenticated' =>
          'Please sign in again to view purchase requisitions.',
        'unavailable' =>
          'Purchase requisitions are temporarily unavailable. Please try again.',
        _ =>
          'Could not load purchase requisitions (${error.code}). Please try again.',
      };
    }
    return 'Could not load purchase requisitions. Please try again.';
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _newRequest() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PurchaseRequisitionForm()),
    );
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    isDense: true,
    prefixIcon: Icon(icon, size: 18, color: _blue),
    prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFD6E4F5)),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
  );

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _requests,
        builder: (context, snapshot) => _workspace(context, snapshot),
      );

  Widget _procurementManagerSummary(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> records,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
  ) {
    final assigned = records.where((record) {
      final review = (record.data()['procurement'] as Map?)?['review'] as Map?;
      return review?['managerId'] == widget.procurementManagerId;
    }).toList();
    final awaiting = assigned.where((record) {
      final data = record.data();
      final review = (data['procurement'] as Map?)?['review'] as Map?;
      return data['status'] == 'Review & Approval' &&
          review?['status'] == 'pending';
    }).toList();
    final selectionNotice = awaiting.isEmpty
        ? Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD6E4F5)),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: _blue),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No supplier selections are awaiting your review.',
                  ),
                ),
              ],
            ),
          )
        : Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E8),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF0C64B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.rate_review_outlined,
                      color: Color(0xFF9A6900),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Supplier selections awaiting your review',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF805800),
                        ),
                      ),
                    ),
                    Text(
                      '${awaiting.length}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF805800),
                      ),
                    ),
                  ],
                ),
                for (final record in awaiting) ...[
                  const Divider(height: 20),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${record.data()['prNumber'] ?? record.id} · ${record.data()['title'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Submitted by ${((record.data()['procurement'] as Map?)?['review'] as Map?)?['submittedByName'] ?? 'Procurement Officer'}',
                    ),
                    trailing: const Icon(Icons.chevron_right, color: _blue),
                    onTap: () => widget.onOpenProcurement?.call(
                      record.id,
                      record.data(),
                    ),
                  ),
                ],
              ],
            ),
          );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Supplier Selection Approvals',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 12),
          selectionNotice,
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final status in _summaryStatuses)
                  SizedBox(
                    width: (constraints.maxWidth - 24) / 4,
                    child: Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: _statusColors[status] ?? _blue),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => widget.onOpenSummary?.call(status),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                status,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF5B718C),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                snapshot.hasData
                                    ? status == 'All Purchase Requests'
                                          ? '${records.length}'
                                          : '${assigned.where((record) => _displayStatus(record.data()) == status).length}'
                                    : '—',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: _blue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _workspace(
    BuildContext context,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
  ) {
    final records = snapshot.data?.docs ?? [];
    final visible =
        records.where((record) {
          final data = record.data();
          final review = (data['procurement'] as Map?)?['review'] as Map?;
          final assignedToProcurementManager =
              !widget.procurementManagerMode ||
              _status == 'All Purchase Requests' ||
              review?['managerId'] == widget.procurementManagerId;
          final closed = ['Closed', 'Rejected'].contains(data['status']);
          final date = (data['createdAt'] as Timestamp?)?.toDate();
          return assignedToProcurementManager &&
              (widget.procurementQueue == null ||
                  widget.procurementQueue!.contains(data['status'])) &&
              closed == _closed &&
              (_status == null ||
                  _status == 'All Purchase Requests' ||
                  (_status == 'Processing' && _isProcessing(data)) ||
                  _displayStatus(data) == _status) &&
              (_month == null ||
                  (date?.year == _month!.year &&
                      date?.month == _month!.month)) &&
              '${data['prNumber'] ?? record.id} ${data['title']}'
                  .toLowerCase()
                  .contains(_search.text.trim().toLowerCase());
        }).toList()..sort(
          (a, b) =>
              ((b.data()['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ??
                      0)
                  .compareTo(
                    (a.data()['createdAt'] as Timestamp?)
                            ?.millisecondsSinceEpoch ??
                        0,
                  ),
        );
    final now = DateTime.now();
    if (widget.summaryOnly) {
      if (widget.procurementManagerMode) {
        return _procurementManagerSummary(records, snapshot);
      }
      Widget notice(String title, bool returned) {
        final matches = records.where((record) {
          final data = record.data();
          final review = (data['procurement'] as Map?)?['review'] as Map?;
          return returned
              ? (review?['status'] == 'returned')
              : ['Submitted', 'Received'].contains(data['status']);
        }).toList();
        final color = returned ? const Color(0xFFB56A00) : _blue;
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: returned ? const Color(0xFFFFF8EA) : const Color(0xFFF0F7FF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: .25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    returned
                        ? Icons.edit_note_rounded
                        : Icons.move_to_inbox_outlined,
                    color: color,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: color,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Text(
                    '${matches.length}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
              if (matches.isEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  returned
                      ? 'No PRs returned for revision.'
                      : 'No newly received PRs.',
                  style: const TextStyle(color: Color(0xFF5B718C)),
                ),
              ],
              for (final record in matches) ...[
                const Divider(height: 24),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${record.data()['prNumber'] ?? record.id} · ${record.data()['title'] ?? ''}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: returned
                      ? Text(
                          '${((record.data()['procurement'] as Map?)?['review'] as Map?)?['message'] ?? ''}',
                          style: const TextStyle(height: 1.5),
                        )
                      : const Text('Approved and ready for procurement.'),
                  trailing: Icon(Icons.arrow_forward_rounded, color: color),
                  onTap: () =>
                      widget.onOpenProcurement?.call(record.id, record.data()),
                ),
              ],
            ],
          ),
        );
      }

      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            notice('Received PRs', false),
            notice('Returned for Revision', true),
            const Text(
              'Purchase Requisition Summary',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final status in _summaryStatuses)
                    SizedBox(
                      width: (constraints.maxWidth - 32) / 5,
                      child: Material(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: _statusColors[status] ?? _blue,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => widget.onOpenSummary?.call(status),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  status,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF5B718C),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  snapshot.hasData
                                      ? status == 'All Purchase Requests'
                                            ? '${records.length}'
                                            : status == 'Processing'
                                            ? '${_countForStatus(records, status)}'
                                            : '${records.where((r) => _displayStatus(r.data()) == status).length}'
                                      : '—',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: _blue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => widget.onOpenSummary?.call('Pending Approvals'),
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Open PR Manager'),
            ),
          ],
        ),
      );
    }
    final filtered =
        _search.text.trim().isNotEmpty || _status != null || _month != null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 650;
        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 14 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 24,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    widget.managementMode
                        ? 'Director PR Approvals'
                        : widget.procurementMode
                        ? widget.procurementManagerMode
                              ? 'Procurement Manager Approvals'
                              : 'Purchase Requisitions Management'
                        : 'Purchase Requisitions',
                    style: TextStyle(
                      fontSize: compact ? 22 : 26,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  if (!widget.managerMode && !widget.procurementMode)
                    FilledButton.icon(
                      onPressed: _newRequest,
                      style: FilledButton.styleFrom(backgroundColor: _blue),
                      icon: const Icon(Icons.add, size: 19),
                      label: const Text('New Request'),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              if (widget.procurementQueue == null)
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: compact ? 2 : _summaryStatuses.length,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent:
                      (widget.procurementMode ? 50 : 54) +
                      (MediaQuery.textScalerOf(context).scale(30) - 30).clamp(
                        0,
                        double.infinity,
                      ),
                  children: [
                    for (final status in _summaryStatuses)
                      Material(
                        color: _status == status
                            ? _statusColors[status]!.withValues(alpha: 0.08)
                            : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: _statusColors[status]!,
                            width: _status == status ? 2 : 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => setState(() {
                            _status = _status == status ? null : status;
                            _closed = false;
                          }),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: widget.procurementMode ? 7 : 12,
                              vertical: widget.procurementMode ? 3 : 4,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  status,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFF5B718C),
                                    fontSize: widget.procurementMode ? 10 : 12,
                                  ),
                                ),
                                Text(
                                  snapshot.hasData
                                      ? '${_countForStatus(records, status)}'
                                      : '—',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: _blue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 20),
              if (!widget.procurementMode)
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Active Requests')),
                    ButtonSegment(value: true, label: Text('Closed Requests')),
                  ],
                  selected: {_closed},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) => setState(() {
                    _closed = selection.single;
                    _status = null;
                  }),
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: compact
                        ? constraints.maxWidth - 28
                        : (constraints.maxWidth - 48 - 640)
                              .clamp(240, 520)
                              .toDouble(),
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: _decoration(
                        'Search PR number or description',
                        Icons.search,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: compact ? (constraints.maxWidth - 38) / 2 : 200,
                    child: DropdownButtonFormField<String>(
                      dropdownColor: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      elevation: 4,
                      menuMaxHeight: 320,
                      icon: const Icon(
                        Icons.expand_more_rounded,
                        color: _blue,
                        size: 20,
                      ),
                      key: ValueKey('$_closed-$_status'),
                      initialValue: _status,
                      isExpanded: true,
                      isDense: true,
                      decoration: _decoration('Status', Icons.filter_list),
                      items: [
                        DropdownMenuItem(
                          child: _filterOption('All statuses', _status == null),
                        ),
                        for (final status
                            in widget.managerMode
                                ? _summaryStatuses
                                : _closed
                                ? ['Closed', 'Rejected']
                                : _statuses)
                          DropdownMenuItem(
                            value: status,
                            child: _filterOption(
                              status,
                              _status == status,
                              color: _statusColors[status],
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _status = value),
                    ),
                  ),
                  SizedBox(
                    width: compact ? (constraints.maxWidth - 38) / 2 : 200,
                    child: DropdownButtonFormField<DateTime>(
                      dropdownColor: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      elevation: 4,
                      menuMaxHeight: 320,
                      icon: const Icon(
                        Icons.expand_more_rounded,
                        color: _blue,
                        size: 20,
                      ),
                      key: ValueKey(_month),
                      initialValue: _month,
                      isExpanded: true,
                      isDense: true,
                      decoration: _decoration(
                        'Month',
                        Icons.calendar_month_outlined,
                      ),
                      items: [
                        DropdownMenuItem(
                          child: _filterOption('All months', _month == null),
                        ),
                        for (var i = 0; i < 12; i++)
                          DropdownMenuItem(
                            value: DateTime(now.year, now.month - i),
                            child: _filterOption(
                              MaterialLocalizations.of(context).formatMonthYear(
                                DateTime(now.year, now.month - i),
                              ),
                              _month == DateTime(now.year, now.month - i),
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _month = value),
                    ),
                  ),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.grid_view_outlined),
                        label: compact ? null : const Text('Cards'),
                        tooltip: 'Card view',
                      ),
                      ButtonSegment(
                        value: false,
                        icon: const Icon(Icons.table_rows_outlined),
                        label: compact ? null : const Text('Table'),
                        tooltip: 'Table view',
                      ),
                    ],
                    selected: {_cardView},
                    onSelectionChanged: (selection) =>
                        setState(() => _cardView = selection.single),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (snapshot.hasError)
                Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(_loadError(snapshot.error)),
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _requests = widget.procurementMode
                              ? PurchaseRequisitionService.watchProcurementRequests()
                              : widget.managerMode
                              ? PurchaseRequisitionService.watchApprovals(
                                  directorOnly: widget.managementMode,
                                )
                              : PurchaseRequisitionService.watchMyRequests();
                        }),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else if (!snapshot.hasData)
                const Center(child: CircularProgressIndicator())
              else if (visible.isNotEmpty)
                _cardView ? _requestCards(visible) : _requestTable(visible)
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFD6E4F5)),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.request_quote_outlined,
                        size: 36,
                        color: _blue,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.procurementMode
                            ? 'No purchase requisitions in this queue'
                            : 'No purchase requests yet',
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.procurementMode
                            ? 'Requests appear here as they move through approvals and procurement.'
                            : 'Create a new request or adjust your filters.',
                        textAlign: TextAlign.center,
                      ),
                      if (filtered)
                        TextButton(
                          onPressed: () => setState(() {
                            _search.clear();
                            _status = null;
                            _month = null;
                          }),
                          child: const Text('Clear filters'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
