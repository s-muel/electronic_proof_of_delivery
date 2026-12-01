import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:printing/printing.dart';
import '../services/purchase_requisition_pdf_service.dart';
import '../services/purchase_requisition_service.dart';
import '../services/firebase_auth_service.dart';
import 'purchase_requisition_form.dart';
import '../widgets/purchase_requisition_template.dart';

class PurchaseRequisitionPreview extends StatefulWidget {
  const PurchaseRequisitionPreview({
    super.key,
    required this.id,
    this.initial,
    this.managerReview = false,
    this.allowEditing = true,
  });
  final bool managerReview;
  final bool allowEditing;
  final String id;
  final Map<String, dynamic>? initial;

  @override
  State<PurchaseRequisitionPreview> createState() =>
      _PurchaseRequisitionPreviewState();
}

class _PurchaseRequisitionPreviewState
    extends State<PurchaseRequisitionPreview> {
  late final _request = FirebaseFirestore.instance
      .collection('purchaseRequisitions')
      .doc(widget.id)
      .snapshots();
  bool _busy = false;

  Future<void> _review(
    Map<String, dynamic> request, {
    bool requestAction = false,
    bool asDirector = false,
    bool responding = false,
  }) async {
    if (_busy) return;
    String message = '';
    String? directorId;
    List<QueryDocumentSnapshot<Map<String, dynamic>>> directors = [];
    if (!requestAction && !asDirector) {
      setState(() => _busy = true);
      try {
        directors = (await PurchaseRequisitionService.managementUsers())
            .where(
              (user) =>
                  user.id != FirebaseAuthService.currentFirebaseUser?.uid &&
                  user.id != request['requestedByUserId'],
            )
            .toList();
        if (directors.isEmpty) {
          throw StateError(
            'No eligible active Management users were found for Director approval.',
          );
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                error is StateError
                    ? error.message.toString()
                    : 'Could not load Management users. Please try again.',
              ),
            ),
          );
        }
        return;
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      if (!mounted) return;
    }
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: requestAction
                ? const Color(0xFFFFF7E6)
                : const Color(0xFFEDF8F0),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Row(
            children: [
              Icon(
                requestAction
                    ? Icons.chat_bubble_outline_rounded
                    : Icons.check_circle_outline,
                color: requestAction
                    ? const Color(0xFF9A5B00)
                    : const Color(0xFF218344),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  responding
                      ? 'Respond to Management'
                      : requestAction
                      ? 'Request Action'
                      : 'Approve Purchase Requisition',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF172033),
                  ),
                ),
              ),
            ],
          ),
        ),
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        actionsPadding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        scrollable: true,
        content: requestAction
            ? SizedBox(
                width: 460,
                child: Form(
                  key: form,
                  child: TextFormField(
                    onChanged: (value) => message = value,
                    autofocus: true,
                    minLines: 4,
                    maxLines: 6,
                    maxLength: 2000,
                    decoration: InputDecoration(
                      labelText: responding
                          ? 'Response to Management'
                          : asDirector
                          ? 'Message to approving manager'
                          : 'Message to requesting officer',
                      hintText: responding
                          ? 'Explain how you have addressed the action request…'
                          : 'Explain the clarification or correction needed…',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFD6E4F5)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: Color(0xFFB77910),
                          width: 1.5,
                        ),
                      ),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Explain what action is needed'
                        : null,
                  ),
                ),
              )
            : asDirector
            ? const Text(
                'Approve and submit this purchase requisition to Procurement?',
              )
            : SizedBox(
                width: 460,
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Select a Management user for Director approval after your approval is recorded.',
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        dropdownColor: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        decoration: InputDecoration(
                          labelText: 'Director approver',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        items: [
                          for (final user in directors)
                            DropdownMenuItem(
                              value: user.id,
                              child: Text(
                                user.data()['fullName']?.toString() ?? user.id,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) => directorId = value,
                        validator: (value) =>
                            value == null ? 'Select a Director approver' : null,
                      ),
                    ],
                  ),
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: requestAction
                  ? const Color(0xFF9A5B00)
                  : const Color(0xFF218344),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              if ((!requestAction && asDirector) ||
                  form.currentState!.validate()) {
                Navigator.pop(context, true);
              }
            },
            child: Text(
              responding
                  ? 'Send Response'
                  : requestAction
                  ? 'Request Action'
                  : 'Approve',
            ),
          ),
        ],
      ),
    );
    message = message.trim();
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      if (responding) {
        await PurchaseRequisitionService.completeManagerAction(
          widget.id,
          message,
        );
      } else if (asDirector) {
        await PurchaseRequisitionService.approveAsDirector(
          widget.id,
          actionMessage: requestAction ? message : null,
        );
      } else {
        await PurchaseRequisitionService.review(
          widget.id,
          actionMessage: requestAction ? message : null,
          directorId: directorId,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              responding
                  ? 'Response sent for Director review.'
                  : requestAction
                  ? asDirector
                        ? 'Action requested from the approving manager.'
                        : 'Action requested from the officer.'
                  : asDirector
                  ? 'Director approval recorded. PR submitted to Procurement.'
                  : 'Manager approval recorded and sent for Director approval.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message.toString()
                  : 'Could not save your decision. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, dynamic>? _pdfData;
  Future<Uint8List>? _pdfBytes;

  Future<Uint8List> _pdf(Map<String, dynamic> request) {
    if (_pdfBytes == null || !mapEquals(_pdfData, request)) {
      _pdfData = Map<String, dynamic>.from(request);
      _pdfBytes = PurchaseRequisitionPdfService.generate(request);
    }
    return _pdfBytes!;
  }

  Future<void> _export(
    Map<String, dynamic> request, {
    bool share = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _pdf(request);
      final filename =
          '${(request['prNumber'] ?? 'Purchase-Requisition').toString().replaceAll('/', '-')}.pdf';
      if (share) {
        await Printing.sharePdf(bytes: bytes, filename: filename);
      } else {
        await Printing.layoutPdf(name: filename, onLayout: (_) async => bytes);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not prepare the PR PDF. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _request,
    builder: (context, snapshot) {
      final request = snapshot.hasData ? snapshot.data?.data() : widget.initial;
      final createdAt = request?['createdAt'];
      final raisedDate = createdAt is Timestamp
          ? createdAt.toDate()
          : DateTime.tryParse(createdAt?.toString() ?? '');
      final approval = request?['managerApproval'];
      final canReview =
          widget.managerReview &&
          request?['status'] == 'Pending Approvals' &&
          request?['approvalManagerId'] ==
              FirebaseAuthService.currentFirebaseUser?.uid &&
          (!(approval is Map && approval['status'] == 'approved') ||
              request?['approvalDirectorId'] == null);
      final action = request?['actionRequired'];
      final response = request?['actionResponse'];
      final canRespond =
          widget.managerReview &&
          request?['status'] == 'Action Required' &&
          action is Map &&
          action['targetUserId'] ==
              FirebaseAuthService.currentFirebaseUser?.uid &&
          request?['approvalManagerId'] ==
              FirebaseAuthService.currentFirebaseUser?.uid;
      final directorApproval = request?['directorApproval'];
      final canApproveAsDirector =
          widget.managerReview &&
          request?['status'] == 'Pending Approvals' &&
          request?['approvalDirectorId'] ==
              FirebaseAuthService.currentFirebaseUser?.uid &&
          approval is Map &&
          approval['status'] == 'approved' &&
          !(directorApproval is Map &&
              directorApproval['status'] == 'approved');
      return Scaffold(
        backgroundColor: const Color(0xFFF4F7FB),
        appBar: AppBar(
          title: Text(
            request?['prNumber']?.toString() ?? 'Purchase Requisition',
          ),
          actions: [
            if (request != null) ...[
              IconButton(
                tooltip: 'Share PDF',
                onPressed: _busy ? null : () => _export(request, share: true),
                icon: const Icon(Icons.share_outlined),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                  ),
                  onPressed: _busy ? null : () => _export(request),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: Text(_busy ? 'Preparing…' : 'Download PDF'),
                ),
              ),
            ],
            if (widget.allowEditing &&
                request != null &&
                request['requestedByUserId'] ==
                    FirebaseAuthService.currentFirebaseUser?.uid &&
                PurchaseRequisitionService.canEdit(request))
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0F5FB8),
                  side: const BorderSide(color: Color(0xFF0F5FB8)),
                ),
                icon: const Icon(Icons.edit_outlined),
                label: Text(
                  request['status'] == 'Drafts' ? 'Edit Draft' : 'Edit PR',
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PurchaseRequisitionForm(
                      id: widget.id,
                      initial: request,
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: snapshot.hasError
            ? const Center(
                child: Text(
                  'Could not load this purchase requisition. Please try again.',
                ),
              )
            : !snapshot.hasData && request == null
            ? const Center(child: CircularProgressIndicator())
            : request == null
            ? const Center(child: Text('Purchase requisition not found.'))
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Align(
                      alignment: Alignment.center,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 640),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFEAF3FF), Colors.white],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFD6E4F5)),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 18,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Icon(
                              Icons.request_quote_outlined,
                              color: Color(0xFF0F5FB8),
                            ),
                            Text(
                              '${request['prNumber'] ?? 'Purchase Requisition'}',
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text('${request['requestedByName'] ?? ''}'),
                            if (raisedDate != null)
                              Text(
                                'Raised: ${MaterialLocalizations.of(context).formatMediumDate(raisedDate)}',
                                style: const TextStyle(
                                  color: Color(0xFF5B718C),
                                  fontSize: 13,
                                ),
                              ),
                            if (widget.managerReview &&
                                request['approvalDirectorId'] ==
                                    FirebaseAuthService
                                        .currentFirebaseUser
                                        ?.uid)
                              Text(
                                'Approving Manager: ${approval is Map ? approval['name'] ?? request['approvalManagerName'] ?? '' : request['approvalManagerName'] ?? ''}',
                                style: const TextStyle(
                                  color: Color(0xFF5B718C),
                                  fontSize: 13,
                                ),
                              ),
                            Text(
                              '${request['status'] ?? ''}',
                              style: const TextStyle(
                                color: Color(0xFF0F5FB8),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: PurchaseRequisitionTemplate(
                      request: request,
                      header: Column(
                        children: [
                          if (action is Map)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 640,
                                  ),
                                  child: Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  request['status'] ==
                                                          'Action Required'
                                                      ? 'Action Required'
                                                      : 'Previous action request',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.red,
                                                  ),
                                                ),
                                                Text(
                                                  '${action['message'] ?? ''}',
                                                ),
                                                Text(
                                                  '${action['byName'] ?? ''}',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: Colors.grey,
                                                  ),
                                                ),
                                                if (response is Map) ...[
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    'Response from ${response['byName'] ?? ''}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  Text(
                                                    '${response['message'] ?? ''}',
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (widget.allowEditing && request['status'] ==
                                                  'Action Required' &&
                                              PurchaseRequisitionService.canEdit(
                                                request,
                                              ) &&
                                              request['requestedByUserId'] ==
                                                  FirebaseAuthService
                                                      .currentFirebaseUser
                                                      ?.uid) ...[
                                            const SizedBox(width: 12),
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: const Color(
                                                  0xFFB42318,
                                                ),
                                                backgroundColor: const Color(
                                                  0xFFFFF1F0,
                                                ),
                                                side: const BorderSide(
                                                  color: Color(0xFFF3B4AE),
                                                ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 8,
                                                    ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                              ),
                                              onPressed: _busy
                                                  ? null
                                                  : () => Navigator.of(context)
                                                        .push(
                                                          MaterialPageRoute<
                                                            void
                                                          >(
                                                            builder: (_) =>
                                                                PurchaseRequisitionForm(
                                                                  id: widget.id,
                                                                  initial:
                                                                      request,
                                                                ),
                                                          ),
                                                        ),
                                              icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 18,
                                              ),
                                              label: const Text('Edit'),
                                            ),
                                          ],
                                          if (canRespond) ...[
                                            const SizedBox(width: 12),
                                            OutlinedButton.icon(
                                              onPressed: _busy
                                                  ? null
                                                  : () => _review(
                                                      request,
                                                      requestAction: true,
                                                      responding: true,
                                                    ),
                                              icon: const Icon(
                                                Icons.reply,
                                                size: 18,
                                              ),
                                              label: const Text('Respond'),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (canReview || canApproveAsDirector)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                children: [
                                  if (canApproveAsDirector ||
                                      (canReview &&
                                          !(approval is Map &&
                                              approval['status'] ==
                                                  'approved')))
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(
                                          0xFF9A5B00,
                                        ),
                                        backgroundColor: const Color(
                                          0xFFFFF7E6,
                                        ),
                                        side: const BorderSide(
                                          color: Color(0xFFD9A54B),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 14,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => _review(
                                              request,
                                              requestAction: true,
                                              asDirector: canApproveAsDirector,
                                            ),
                                      icon: const Icon(
                                        Icons.chat_bubble_outline,
                                      ),
                                      label: const Text('Request Action'),
                                    ),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF218344),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 24,
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: _busy
                                        ? null
                                        : () => _review(
                                            request,
                                            asDirector: canApproveAsDirector,
                                          ),
                                    icon: const Icon(Icons.check),
                                    label: Text(
                                      _busy
                                          ? 'Saving…'
                                          : canReview &&
                                                approval is Map &&
                                                approval['status'] == 'approved'
                                          ? 'Send for Director Approval'
                                          : 'Approve',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      );
    },
  );
}
