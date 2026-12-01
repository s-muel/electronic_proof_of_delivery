import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:printing/printing.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/app_user_model.dart';
import '../services/procurement_service.dart';
import '../services/purchase_requisition_service.dart';
import '../services/quote_document_service.dart';
import '../utils/pdf_client_compressor.dart';
import 'purchase_requisition_preview.dart';

class ProcurementWorkArea extends StatefulWidget {
  const ProcurementWorkArea({
    super.key,
    required this.id,
    required this.initial,
    required this.user,
    required this.onBack,
    this.updates,
  });
  final String id;
  final Map<String, dynamic> initial;
  final AppUserModel user;
  final VoidCallback onBack;
  final Stream<DocumentSnapshot<Map<String, dynamic>>>? updates;
  @override
  State<ProcurementWorkArea> createState() => ProcurementWorkAreaState();
}

class ProcurementWorkAreaState extends State<ProcurementWorkArea> {
  late Map<String, dynamic> _data;
  final _reason = TextEditingController();
  List<Map<String, dynamic>> _quotes = [];
  String? _selected;
  int _version = 0;
  bool _dirty = false, _busy = false, _conflict = false;
  String? _error;
  String _action = 'Add Quote';
  late final StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>
  _subscription;

  bool get _editable => [
    'Submitted',
    'Received',
    'Evaluation & Selection',
  ].contains(_data['status']);
  Map<String, dynamic> get _review => Map<String, dynamic>.from(
    (_data['procurement'] as Map?)?['review'] as Map? ?? {},
  );

  @override
  void initState() {
    super.initState();
    _data = widget.initial;
    _load();
    _subscription =
        (widget.updates ??
                FirebaseFirestore.instance
                    .collection('purchaseRequisitions')
                    .doc(widget.id)
                    .snapshots())
            .listen(
              (snapshot) {
                if (!mounted) return;
                setState(() {
                  if (!snapshot.exists) {
                    _error = 'This PR is no longer available.';
                    return;
                  }
                  _data = snapshot.data()!;
                  final version =
                      (_data['procurement'] as Map?)?['version'] ?? 0;
                  if (_dirty && version != _version) {
                    _conflict = true;
                  } else if (!_dirty) {
                    _load();
                  }
                  _error = null;
                });
              },
              onError: (_) {
                if (mounted) {
                  setState(
                    () => _error =
                        'Could not refresh this PR. Check your connection.',
                  );
                }
              },
            );
  }

  void _load() {
    final procurement = Map<String, dynamic>.from(
      _data['procurement'] as Map? ?? {},
    );
    _quotes = (procurement['quotes'] as List? ?? [])
        .map((q) => Map<String, dynamic>.from(q as Map))
        .toList();
    _selected = procurement['selectedQuoteId'] as String?;
    _reason.text = procurement['selectionReason'] as String? ?? '';
    _version = procurement['version'] as int? ?? 0;
    _dirty = false;
    _conflict = false;
    if (['Review & Approval', 'PO Ready'].contains(_data['status'])) {
      _action = 'Review & Approval';
    } else if (_review['status'] == 'returned') {
      _action = 'Evaluation & Selection';
    }
  }

  @override
  void dispose() {
    _subscription.cancel();
    _reason.dispose();
    super.dispose();
  }

  Future<bool> confirmLeave() async =>
      !_busy &&
      (!_dirty ||
          (await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Unsaved procurement changes'),
                  content: const Text('Discard the changes in this work area?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep Editing'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Discard'),
                    ),
                  ],
                ),
              ) ==
              true));

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _quote({int? index}) async {
    final originalVersion = _version;
    var quote = Map<String, dynamic>.from(
      index == null ? {'currency': 'GHS'} : _quotes[index],
    );
    quote['items'] = (quote['items'] as List? ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    if ((quote['items'] as List).isEmpty) {
      quote['items'] = [
        for (final item in _data['items'] as List? ?? const [])
          {
            'quantity': item['quantity']?.toString() ?? '',
            'partNumber': item['partNumber']?.toString() ?? '',
            'description': item['description']?.toString() ?? '',
          },
      ];
    }
    quote['id'] ??= FirebaseFirestore.instance
        .collection('purchaseRequisitions')
        .doc()
        .id;
    bool uploading = false;
    double uploadProgress = 0;
    String uploadStage = '';
    Uint8List? previewBytes;
    String? previewName;
    String? uploadError;
    final form = GlobalKey<FormState>();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => PopScope(
          canPop: !uploading,
          child: AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: const BorderSide(color: Color(0xFFD7E5F5)),
            ),
            titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            contentPadding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
            actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF4FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.request_quote_outlined, color: _blue),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        index == null
                            ? 'Add Supplier Quote'
                            : 'Edit Supplier Quote',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF19283F),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Capture supplier pricing and supporting documents.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF5B718C),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            scrollable: false,
            content: SizedBox(
              width: 900,
              height: 520,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: SizedBox(
                      height: 520,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F7FF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFD7E5F5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Requester Items · Compare',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0A467F),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Expanded(
                              child: ListView.separated(
                                itemCount: (_data['items'] as List? ?? const [])
                                    .length,
                                separatorBuilder: (_, _) =>
                                    const Divider(height: 14),
                                itemBuilder: (context, itemIndex) {
                                  final item =
                                      (_data['items'] as List)[itemIndex];
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Item ${itemIndex + 1} · Qty ${item['quantity'] ?? '—'}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Part ${item['partNumber'] ?? '—'}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF5B718C),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${item['description'] ?? ''}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 6,
                    child: SingleChildScrollView(
                      child: Form(
                        key: form,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final field in [
                              ('supplier', 'Supplier'),
                              ('amount', 'Quoted amount'),
                              ('currency', 'Currency'),
                              ('delivery', 'Delivery terms'),
                              ('notes', 'Notes'),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: TextFormField(
                                  enabled: !uploading,
                                  initialValue:
                                      quote[field.$1]?.toString() ?? '',
                                  decoration: InputDecoration(
                                    labelText: field.$2,
                                    filled: true,
                                    fillColor: const Color(0xFFF7FAFE),
                                    labelStyle: const TextStyle(
                                      color: Color(0xFF5B718C),
                                      fontSize: 13,
                                    ),
                                    prefixIcon: Icon(
                                      switch (field.$1) {
                                        'supplier' => Icons.storefront_outlined,
                                        'amount' => Icons.payments_outlined,
                                        'currency' => Icons.currency_exchange,
                                        'delivery' =>
                                          Icons.local_shipping_outlined,
                                        _ => Icons.notes_outlined,
                                      },
                                      color: _blue,
                                      size: 20,
                                    ),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 15,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFD7E5F5),
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: _blue,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                  keyboardType: field.$1 == 'amount'
                                      ? const TextInputType.numberWithOptions(
                                          decimal: true,
                                        )
                                      : TextInputType.text,
                                  maxLines: field.$1 == 'notes' ? 3 : 1,
                                  onSaved: (value) =>
                                      quote[field.$1] = field.$1 == 'amount'
                                      ? num.tryParse(value!.trim())
                                      : value!.trim(),
                                  onChanged: field.$1 == 'supplier'
                                      ? (value) => setDialogState(
                                          () =>
                                              quote['supplier'] = value.trim(),
                                        )
                                      : null,
                                  validator: (value) {
                                    if ([
                                          'supplier',
                                          'currency',
                                        ].contains(field.$1) &&
                                        (value?.trim().isEmpty ?? true)) {
                                      return 'Enter ${field.$2.toLowerCase()}';
                                    }
                                    if (field.$1 == 'amount') {
                                      final amount = num.tryParse(
                                        value?.trim() ?? '',
                                      );
                                      if (amount == null ||
                                          !amount.isFinite ||
                                          amount <= 0) {
                                        return 'Enter a positive amount';
                                      }
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Quoted Items',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF19283F),
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: uploading
                                        ? null
                                        : () => setDialogState(
                                            () => (quote['items'] as List).add({
                                              'quantity': '',
                                              'partNumber': '',
                                              'description': '',
                                            }),
                                          ),
                                    icon: const Icon(Icons.add, size: 17),
                                    label: const Text('Add Item'),
                                  ),
                                ],
                              ),
                            ),
                            for (
                              var itemIndex = 0;
                              itemIndex < (quote['items'] as List).length;
                              itemIndex++
                            )
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF7FAFE),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFD7E5F5),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          'Item ${itemIndex + 1}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF5B718C),
                                          ),
                                        ),
                                        const Spacer(),
                                        if ((quote['items'] as List).length > 1)
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            tooltip: 'Remove item',
                                            onPressed: uploading
                                                ? null
                                                : () => setDialogState(
                                                    () =>
                                                        (quote['items'] as List)
                                                            .removeAt(
                                                              itemIndex,
                                                            ),
                                                  ),
                                            icon: const Icon(
                                              Icons.close,
                                              size: 18,
                                            ),
                                          ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: 90,
                                          child: TextFormField(
                                            initialValue:
                                                quote['items'][itemIndex]['quantity']
                                                    ?.toString(),
                                            decoration: const InputDecoration(
                                              labelText: 'Qty',
                                              isDense: true,
                                            ),
                                            onSaved: (v) =>
                                                quote['items'][itemIndex]['quantity'] =
                                                    v?.trim() ?? '',
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: TextFormField(
                                            initialValue:
                                                quote['items'][itemIndex]['partNumber']
                                                    ?.toString(),
                                            decoration: const InputDecoration(
                                              labelText: 'Part number',
                                              isDense: true,
                                            ),
                                            onSaved: (v) =>
                                                quote['items'][itemIndex]['partNumber'] =
                                                    v?.trim() ?? '',
                                          ),
                                        ),
                                      ],
                                    ),
                                    TextFormField(
                                      initialValue:
                                          quote['items'][itemIndex]['description']
                                              ?.toString(),
                                      decoration: const InputDecoration(
                                        labelText: 'Description',
                                        isDense: true,
                                      ),
                                      minLines: 1,
                                      maxLines: 3,
                                      onSaved: (v) =>
                                          quote['items'][itemIndex]['description'] =
                                              v?.trim() ?? '',
                                    ),
                                  ],
                                ),
                              ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _blue,
                                minimumSize: const Size(double.infinity, 44),
                                side: const BorderSide(
                                  color: Color(0xFFD7E5F5),
                                ),
                                backgroundColor: const Color(0xFFF0F7FF),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: uploading
                                  ? null
                                  : () async {
                                      form.currentState!.save();
                                      if (quote['supplier']
                                              ?.toString()
                                              .trim()
                                              .isEmpty ??
                                          true) {
                                        setDialogState(
                                          () => uploadError =
                                              'Enter the supplier name above, then upload the quote.',
                                        );
                                        form.currentState!.validate();
                                        return;
                                      }
                                      final file = await openFile(
                                        acceptedTypeGroups: const [
                                          XTypeGroup(
                                            label: 'Quote documents',
                                            extensions: [
                                              'pdf',
                                              'png',
                                              'jpg',
                                              'jpeg',
                                            ],
                                            uniformTypeIdentifiers: [
                                              'com.adobe.pdf',
                                              'public.png',
                                              'public.jpeg',
                                            ],
                                          ),
                                        ],
                                      );
                                      if (file == null || !context.mounted) {
                                        return;
                                      }
                                      final length = await file.length();
                                      if (!context.mounted) return;
                                      if (length > 25 * 1024 * 1024) {
                                        setDialogState(
                                          () => uploadError =
                                              'Choose a document up to 25 MB. PDFs will be compressed before uploading.',
                                        );
                                        return;
                                      }
                                      setDialogState(() {
                                        uploading = true;
                                        uploadError = null;
                                        uploadProgress = .15;
                                        uploadStage = 'Reading document';
                                      });
                                      try {
                                        var bytes = await file.readAsBytes();
                                        if (context.mounted) {
                                          setDialogState(() {
                                            uploadProgress = .35;
                                            uploadStage = 'Preparing document';
                                          });
                                        }
                                        if (file.name.toLowerCase().endsWith(
                                          '.pdf',
                                        )) {
                                          try {
                                            final compressed =
                                                await compressPdfInBrowser(
                                                  bytes,
                                                  targetBytes: 3 * 1024 * 1024,
                                                );
                                            if (compressed != null &&
                                                compressed.isNotEmpty &&
                                                compressed.length <
                                                    bytes.length) {
                                              bytes = compressed;
                                            }
                                          } catch (_) {
                                            // Keep the original when browser compression is unavailable.
                                          }
                                        }
                                        if (bytes.length > 4 * 1024 * 1024) {
                                          throw StateError(
                                            'This document is still over 4 MB. Choose a smaller file or compress it before uploading.',
                                          );
                                        }
                                        if (context.mounted) {
                                          setDialogState(() {
                                            uploadProgress = .65;
                                            uploadStage =
                                                'Uploading to secure storage';
                                          });
                                        }
                                        final result =
                                            await QuoteDocumentService.request({
                                              'action': 'upload',
                                              'prId': widget.id,
                                              'quoteId': quote['id'],
                                              'supplier': quote['supplier'],
                                              'fileName': file.name,
                                              'base64': base64Encode(bytes),
                                            });
                                        if (context.mounted) {
                                          setDialogState(() {
                                            quote['document'] =
                                                result['document'];
                                            previewBytes = bytes;
                                            previewName = file.name;
                                            uploadProgress = 1;
                                            uploadStage = 'Upload complete';
                                          });
                                        }
                                      } catch (error) {
                                        if (context.mounted) {
                                          setDialogState(
                                            () => uploadError =
                                                error is StateError
                                                ? error.message.toString()
                                                : 'Could not upload the quote. Please try again.',
                                          );
                                        }
                                      } finally {
                                        if (context.mounted) {
                                          setDialogState(
                                            () => uploading = false,
                                          );
                                        }
                                      }
                                    },
                              icon: Icon(
                                uploading
                                    ? Icons.hourglass_top
                                    : Icons.upload_file_outlined,
                              ),
                              label: Text(
                                uploading
                                    ? 'Preparing & uploading…'
                                    : quote['document'] == null
                                    ? 'Upload Quote'
                                    : 'Replace Quote Document',
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (uploading || uploadProgress == 1) ...[
                              Text(
                                uploadStage,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _blue,
                                ),
                              ),
                              const SizedBox(height: 6),
                              LinearProgressIndicator(
                                value: uploadProgress,
                                color: _blue,
                                backgroundColor: Color(0xFFEAF4FF),
                              ),
                              const SizedBox(height: 8),
                            ],
                            if (!uploading && previewBytes != null)
                              TextButton.icon(
                                icon: const Icon(Icons.visibility_outlined),
                                label: const Text('View Quote'),
                                onPressed: () => _previewQuoteBytes(
                                  previewBytes!,
                                  previewName!,
                                  quote['document']['mimeType'] ==
                                      'application/pdf',
                                ),
                              ),
                            Text(
                              quote['document'] is Map
                                  ? '${quote['document']['fileName']}'
                                  : 'PDF, JPG or PNG. PDFs are compressed automatically on web. Upload limit: 4 MB after compression.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF5B718C),
                              ),
                            ),
                            if (uploadError != null)
                              Text(
                                uploadError!,
                                style: const TextStyle(
                                  color: Colors.red,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF5B718C),
                ),
                onPressed: uploading ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: uploading
                    ? null
                    : () {
                        if (form.currentState!.validate()) {
                          form.currentState!.save();
                          Navigator.pop(context, quote);
                        }
                      },
                child: const Text('Add Quote'),
              ),
            ],
          ),
        ),
      ),
    );
    if (result == null || !mounted || !_editable) return;
    if (_version != originalVersion) {
      _message('The supplier list changed. Reopen the quote before editing.');
      return;
    }
    setState(() {
      if (index == null) {
        _quotes.add(result);
      } else {
        _quotes[index] = result;
      }
      _dirty = true;
    });
    await _save(quoteAdded: true);
  }

  Future<void> _previewQuoteBytes(
    Uint8List bytes,
    String name,
    bool isPdf,
  ) => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 800,
        height: MediaQuery.sizeOf(context).height * .8,
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.description_outlined, color: _blue),
              title: Text(name),
              trailing: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: isPdf
                  ? PdfPreview(
                      // PdfPreview may transfer its buffer to a browser
                      // worker. Return a fresh buffer so later rebuilds
                      // (for example when entering fullscreen) can reuse it.
                      build: (_) async => Uint8List.fromList(bytes),
                      pdfFileName: name,
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                      canDebug: false,
                      allowPrinting: false,
                      allowSharing: false,
                      useActions: false,
                    )
                  : InteractiveViewer(
                      child: Image.memory(bytes, fit: BoxFit.contain),
                    ),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _save({bool submit = false, bool quoteAdded = false}) async {
    final expectedVersion = _version;
    String? managerId;
    if (_conflict || _busy) return;
    setState(() => _busy = true);
    try {
      if (submit) {
        if (_selected == null || _reason.text.trim().isEmpty) {
          throw StateError(
            'Choose a supplier and explain your recommendation.',
          );
        }
        final managers = await PurchaseRequisitionService.departmentManagers();
        if (!mounted) return;
        if (managers.isEmpty) {
          throw StateError(
            'No other active Procurement manager is available. Ask your administrator to assign one.',
          );
        }
        managerId = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: const BorderSide(color: Color(0xFFD7E5F5)),
            ),
            titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: Color(0xFFEAF4FF),
                  child: Icon(Icons.assignment_ind_outlined, color: _blue),
                ),
                SizedBox(height: 14),
                Text(
                  'Submit for Review',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF19283F),
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Select the Procurement Manager to review your supplier recommendation.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF5B718C)),
                ),
              ],
            ),
            children: [
              for (final manager in managers)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  child: Material(
                    color: const Color(0xFFF3F7FC),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFFD7E5F5)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: const CircleAvatar(
                        radius: 18,
                        backgroundColor: Color(0xFFE1EDFF),
                        child: Icon(
                          Icons.person_outline,
                          color: _blue,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        '${manager.data()['fullName']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: const Text(
                        'Procurement Manager',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF5B718C),
                        ),
                      ),
                      trailing: const Icon(
                        Icons.arrow_forward_rounded,
                        color: _blue,
                        size: 20,
                      ),
                      onTap: () => Navigator.pop(context, manager.id),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: Color(0xFF5B718C)),
                  ),
                ),
              ),
            ],
          ),
        );
        if (managerId == null) return;
      }
      await ProcurementService.save(
        widget.id,
        version: expectedVersion,
        quotes: _quotes,
        selectedQuoteId: _selected,
        reason: _reason.text,
        reviewManagerId: managerId,
      );
      if (!mounted) return;
      setState(() {
        _dirty = false;
        _conflict = false;
        final latestVersion =
            (_data['procurement'] as Map?)?['version'] as int? ?? 0;
        if (latestVersion >= expectedVersion + 1) {
          _load();
        } else {
          _version = expectedVersion + 1;
          _data = {
            ..._data,
            'status': submit
                ? 'Review & Approval'
                : _quotes.isEmpty
                ? 'Received'
                : 'Evaluation & Selection',
            'procurement': {
              ...Map<String, dynamic>.from(_data['procurement'] as Map? ?? {}),
              'version': _version,
              'quotes': _quotes
                  .map((quote) => Map<String, dynamic>.from(quote))
                  .toList(),
              'selectedQuoteId': _selected,
              'selectionReason': _reason.text,
            },
          };
        }
      });
      _message(
        submit
            ? 'Supplier selection sent for review.'
            : quoteAdded
            ? 'Quote added and saved.'
            : 'Procurement changes saved.',
      );
    } catch (error) {
      if (mounted) {
        _message(
          error is StateError
              ? error.message.toString()
              : 'Could not save procurement changes. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(bool approve) async {
    final expectedVersion = _version;
    String message = '';
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrollable: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0xFFD7E5F5)),
        ),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: approve
                    ? const Color(0xFFE7F6ED)
                    : const Color(0xFFFFF4DF),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                approve ? Icons.verified_outlined : Icons.edit_note_rounded,
                color: approve
                    ? const Color(0xFF218344)
                    : const Color(0xFFB56A00),
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              approve ? 'Approve Supplier Selection' : 'Return for Revision',
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: Color(0xFF19283F),
              ),
            ),
            if (!approve) ...[
              const SizedBox(height: 6),
              const Text(
                'Tell the Procurement Officer what needs to be updated.',
                style: TextStyle(fontSize: 13, color: Color(0xFF5B718C)),
              ),
            ],
          ],
        ),
        content: approve
            ? const Text(
                'This records approval of the selected supplier for purchase order preparation.',
              )
            : SizedBox(
                width: 440,
                child: Form(
                  key: form,
                  child: TextFormField(
                    minLines: 3,
                    maxLines: null,
                    decoration: InputDecoration(
                      labelText: 'Changes required',
                      alignLabelWithHint: true,
                      hintText: 'Describe the changes or clarification needed…',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF8293A8),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFD),
                      contentPadding: const EdgeInsets.all(16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFD7E5F5)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: Color(0xFFB56A00),
                          width: 1.5,
                        ),
                      ),
                    ),
                    onChanged: (value) => message = value,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter review comments'
                        : null,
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
              backgroundColor: approve
                  ? const Color(0xFF218344)
                  : const Color(0xFFB56A00),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              if (approve || form.currentState!.validate()) {
                Navigator.pop(context, true);
              }
            },
            child: Text(approve ? 'Approve Selection' : 'Return for Revision'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ProcurementService.review(
        widget.id,
        expectedVersion,
        approve: approve,
        message: message,
      );
      if (mounted) {
        _message(
          approve
              ? 'Supplier selection approved.'
              : 'Selection returned for revision.',
        );
      }
    } catch (error) {
      if (mounted) {
        _message(
          error is StateError
              ? error.message.toString()
              : 'Could not record this decision. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDocument(Map<String, dynamic> quote) async {
    if (_busy) return;
    final savedQuotes =
        (_data['procurement'] as Map?)?['quotes'] as List? ?? [];
    final savedQuote = savedQuotes
        .where((value) => value['id'] == quote['id'])
        .firstOrNull;
    if (savedQuote == null ||
        (savedQuote['document'] as Map?)?['objectKey'] !=
            (quote['document'] as Map?)?['objectKey']) {
      _message('Save Changes before opening this supplier quote document.');
      return;
    }
    setState(() => _busy = true);
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final loadingDialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.8,
                  color: _blue,
                ),
              ),
              const SizedBox(width: 18),
              const Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Opening quote',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 4),
                  Text('Loading supplier document…'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    try {
      final result = await QuoteDocumentService.request({
        'action': 'open',
        'prId': widget.id,
        'quoteId': quote['id'],
      });
      final bytes = base64Decode(result['base64'] as String);
      if (rootNavigator.mounted && rootNavigator.canPop()) {
        rootNavigator.pop();
      }
      await loadingDialog;
      if (!mounted) return;
      final fileName = result['fileName']?.toString() ?? 'supplier-quote.pdf';
      final isPdf = result['mimeType'] == 'application/pdf';
      var fullscreen = false;
      await showDialog<void>(
        context: context,
        builder: (context) {
          final screenSize = MediaQuery.sizeOf(context);
          final theme = Theme.of(context);
          final compactHeader = screenSize.width <= 760;
          return StatefulBuilder(
            builder: (context, setDialogState) => Dialog(
              insetPadding: fullscreen
                  ? EdgeInsets.zero
                  : const EdgeInsets.all(20),
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(fullscreen ? 0 : 22),
                side: fullscreen
                    ? BorderSide.none
                    : BorderSide(color: _blue.withValues(alpha: .14)),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: fullscreen ? screenSize.width : 1000,
                ),
                child: SizedBox(
                  width: fullscreen ? screenSize.width : screenSize.width * .92,
                  height: fullscreen
                      ? screenSize.height
                      : screenSize.height * .84,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(22, 12, 14, 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7FAFE),
                          border: Border(
                            bottom: BorderSide(
                              color: _blue.withValues(alpha: .12),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: _blue.withValues(alpha: .1),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: const Icon(
                                Icons.description_outlined,
                                color: _blue,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    quote['supplier']?.toString() ??
                                        'Supplier quote',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF172B45),
                                        ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    fileName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: const Color(0xFF62748A),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            if (isPdf) ...[
                              if (compactHeader)
                                IconButton.filledTonal(
                                  tooltip: 'Print or save PDF',
                                  onPressed: () async {
                                    try {
                                      await Printing.layoutPdf(
                                        name: fileName,
                                        onLayout: (_) async => bytes,
                                      );
                                    } catch (_) {
                                      if (mounted) {
                                        _message('Could not prepare the PDF.');
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.download_outlined),
                                  style: IconButton.styleFrom(
                                    foregroundColor: _blue,
                                    backgroundColor: Colors.white,
                                    side: BorderSide(
                                      color: _blue.withValues(alpha: .15),
                                    ),
                                  ),
                                )
                              else
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    try {
                                      await Printing.layoutPdf(
                                        name: fileName,
                                        onLayout: (_) async => bytes,
                                      );
                                    } catch (_) {
                                      if (mounted) {
                                        _message('Could not prepare the PDF.');
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.download_outlined),
                                  label: const Text('Download'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _blue,
                                    side: BorderSide(
                                      color: _blue.withValues(alpha: .35),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                              if (compactHeader)
                                IconButton.filledTonal(
                                  tooltip: 'Share PDF',
                                  onPressed: () async {
                                    try {
                                      await Printing.sharePdf(
                                        bytes: bytes,
                                        filename: fileName,
                                      );
                                    } catch (_) {
                                      if (mounted) {
                                        _message('Could not share the PDF.');
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.share_outlined),
                                  style: IconButton.styleFrom(
                                    foregroundColor: _blue,
                                    backgroundColor: Colors.white,
                                    side: BorderSide(
                                      color: _blue.withValues(alpha: .15),
                                    ),
                                  ),
                                )
                              else
                                FilledButton.icon(
                                  onPressed: () async {
                                    try {
                                      await Printing.sharePdf(
                                        bytes: bytes,
                                        filename: fileName,
                                      );
                                    } catch (_) {
                                      if (mounted) {
                                        _message('Could not share the PDF.');
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.share_outlined),
                                  label: const Text('Share'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _blue,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 13,
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 8),
                            ],
                            IconButton.filledTonal(
                              tooltip: fullscreen
                                  ? 'Exit fullscreen'
                                  : 'Fullscreen',
                              onPressed: () => setDialogState(
                                () => fullscreen = !fullscreen,
                              ),
                              style: IconButton.styleFrom(
                                foregroundColor: const Color(0xFF38516B),
                                backgroundColor: Colors.white,
                                side: BorderSide(
                                  color: _blue.withValues(alpha: .15),
                                ),
                              ),
                              icon: Icon(
                                fullscreen
                                    ? Icons.fullscreen_exit
                                    : Icons.fullscreen,
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton.filledTonal(
                              tooltip: 'Close preview',
                              onPressed: () => Navigator.pop(context),
                              style: IconButton.styleFrom(
                                foregroundColor: const Color(0xFF38516B),
                                backgroundColor: Colors.white,
                                side: BorderSide(
                                  color: _blue.withValues(alpha: .15),
                                ),
                              ),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          color: const Color(0xFFEDF2F8),
                          padding: EdgeInsets.all(fullscreen ? 10 : 14),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              fullscreen ? 8 : 14,
                            ),
                            child: Theme(
                              data: theme.copyWith(
                                colorScheme: theme.colorScheme.copyWith(
                                  primary: _blue,
                                ),
                              ),
                              child: isPdf
                                  ? PdfPreview(
                                      // The PDF worker can detach the buffer it
                                      // receives. Give each preview build its
                                      // own copy so fullscreen rebuilds work.
                                      build: (_) async =>
                                          Uint8List.fromList(bytes),
                                      pdfFileName: fileName,
                                      canChangeOrientation: false,
                                      canChangePageFormat: false,
                                      canDebug: false,
                                      useActions: false,
                                    )
                                  : InteractiveViewer(
                                      child: Center(
                                        child: Image.memory(
                                          bytes,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    } catch (error) {
      if (rootNavigator.mounted && rootNavigator.canPop()) {
        rootNavigator.pop();
        await loadingDialog;
      }
      if (mounted) {
        _message(
          error is StateError
              ? error.message.toString()
              : 'Could not open the quote document. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _blue = Color(0xFF0F5FB8);
  final _detailsKey = GlobalKey();
  final _quotesKey = GlobalKey();
  final _evaluationKey = GlobalKey();
  final _reviewKey = GlobalKey();

  String _date(Object? value) {
    final date = value is Timestamp
        ? value.toDate()
        : DateTime.tryParse(value?.toString() ?? '');
    return date == null
        ? '—'
        : MaterialLocalizations.of(context).formatMediumDate(date);
  }

  int get _stage {
    if (_data['status'] == 'PO Ready') return 4;
    if (_data['status'] == 'Review & Approval') return 3;
    if (_data['status'] == 'Evaluation & Selection' || _quotes.isNotEmpty) {
      return 2;
    }
    if (_selected != null && _reason.text.trim().isNotEmpty) return 2;
    return 0;
  }

  void _viewPr() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PurchaseRequisitionPreview(
        id: widget.id,
        initial: _data,
        allowEditing: false,
      ),
    ),
  );

  Future<void> _refresh() async {
    if (!await confirmLeave() || !mounted) return;
    setState(() => _busy = true);
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('purchaseRequisitions')
          .doc(widget.id)
          .get(const GetOptions(source: Source.server));
      if (mounted && snapshot.data() != null) {
        setState(() {
          _data = snapshot.data()!;
          _load();
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) _message('Could not refresh this PR. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _chip(String label, {Color color = _blue}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );

  Widget _panel(
    String title,
    List<Widget> children, {
    Key? key,
    Color color = Colors.white,
  }) => Container(
    key: key,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFD6E4F5)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: Color(0xFF172033),
          ),
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    ),
  );

  Widget _header() => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFD6E4F5)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton.filledTonal(
                  tooltip: 'Back to PR list',
                  onPressed: _busy
                      ? null
                      : () async {
                          if (await confirmLeave() && mounted) widget.onBack();
                        },
                  icon: const Icon(Icons.arrow_back),
                ),
                Text(
                  '${_data['prNumber'] ?? ''}',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                _chip('${_data['requestType'] ?? ''}'),
                _chip(
                  _data['status'] == 'Submitted'
                      ? 'Received'
                      : '${_data['status']}',
                  color: _data['status'] == 'PO Ready'
                      ? const Color(0xFF218344)
                      : _blue,
                ),
                if (_dirty)
                  _chip('Unsaved changes', color: const Color(0xFF996000)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${_data['title'] ?? ''}',
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172033),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_data['department'] ?? ''} · Raised ${_date(_data['createdAt'])} · ${_data['requestedByName'] ?? ''}',
              style: const TextStyle(fontSize: 13, color: Color(0xFF5B718C)),
            ),
          ],
        );
        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _viewPr,
              icon: const Icon(Icons.description_outlined, size: 17),
              label: const Text('View PR'),
            ),
            if (_editable)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _blue),
                onPressed: _busy ? null : () => _quote(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Quote'),
              ),
            if (_editable && _dirty)
              OutlinedButton.icon(
                onPressed: _busy || _conflict ? null : () => _save(),
                icon: const Icon(Icons.save_outlined, size: 17),
                label: Text(_busy ? 'Saving…' : 'Save Changes'),
              ),
            IconButton.filledTonal(
              onPressed: _busy ? null : _refresh,
              tooltip: 'Refresh PR',
              icon: const Icon(Icons.refresh),
            ),
          ],
        );
        return constraints.maxWidth >= 1050
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 24),
                  SizedBox(width: 340, child: actions),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, const SizedBox(height: 16), actions],
              );
      },
    ),
  );

  Widget _stages() => LayoutBuilder(
    builder: (context, constraints) {
      const labels = [
        'Received',
        'Supplier Quotes',
        'Evaluation & Selection',
        'Review & Approval',
        'PO Ready',
      ];
      final keys = [
        _detailsKey,
        _quotesKey,
        _evaluationKey,
        _reviewKey,
        _reviewKey,
      ];
      final columns = constraints.maxWidth >= 1050
          ? 5
          : constraints.maxWidth >= 650
          ? 3
          : 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < labels.length; i++)
            SizedBox(
              width: (constraints.maxWidth - (columns - 1) * 10) / columns,
              child: Material(
                color: i == _stage ? const Color(0xFFEAF3FF) : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: i <= _stage ? _blue : const Color(0xFFD6E4F5),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    setState(
                      () => _action = i <= 1
                          ? 'Add Quote'
                          : i == 2
                          ? 'Evaluation & Selection'
                          : 'Review & Approval',
                    );
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      final target = keys[i].currentContext;
                      if (target != null) {
                        Scrollable.ensureVisible(
                          target,
                          duration: const Duration(milliseconds: 250),
                        );
                      }
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '0${i + 1} / STAGE',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF5B718C),
                                ),
                              ),
                            ),
                            Icon(
                              i < _stage
                                  ? Icons.check_circle
                                  : i == _stage
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              size: 17,
                              color: i <= _stage
                                  ? _blue
                                  : const Color(0xFFB7C6D6),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          labels[i],
                          maxLines: 2,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 14),
                        LinearProgressIndicator(
                          value: i < _stage
                              ? 1
                              : i == _stage
                              ? .55
                              : 0,
                          minHeight: 4,
                          borderRadius: BorderRadius.circular(8),
                          backgroundColor: const Color(0xFFE1EAF4),
                          color: _blue,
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

  Widget _specifications() => _panel(
    'Purchase Requisition Details',
    [
      _requestedItems(),
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, constraints) {
          final manager = _data['managerApproval'] as Map? ?? {};
          final director = _data['directorApproval'] as Map? ?? {};
          final fields = <String, String>{
            'Requestor': '${_data['requestedByName'] ?? '—'}',
            'Department': '${_data['department'] ?? '—'}',
            'Request Type': '${_data['requestType'] ?? '—'}',
            'Purpose': _data['purpose'] == 'Other Purpose'
                ? '${_data['otherPurpose'] ?? ''}'
                : '${_data['purpose'] ?? '—'}',
            if (_data['purpose'] == 'Required for Job')
              'File No.': '${_data['fileNumber'] ?? '—'}',
            if (_data['purpose'] == 'Required for Servicing')
              'MWR No.': '${_data['mwrNumber'] ?? '—'}',
            'Capital Item': _data['capitalItem'] == true ? 'Yes' : 'No',
            'Date Raised': _date(_data['createdAt']),
          };
          final columns = constraints.maxWidth >= 650
              ? 3
              : constraints.maxWidth >= 360
              ? 2
              : 1;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final field in fields.entries)
                    Container(
                      width:
                          (constraints.maxWidth - (columns - 1) * 10) / columns,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F7FC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE1EAF4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            field.key,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF5B718C),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            field.value,
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, size) {
                  final approvalWidth = size.maxWidth >= 480
                      ? (size.maxWidth - 20) / 3
                      : size.maxWidth;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final approval in [
                        ('Manager Approval', manager),
                        ('Director Approval', director),
                      ])
                        Container(
                          width: approvalWidth,
                          constraints: const BoxConstraints(minHeight: 94),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F7FC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE1EAF4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                approval.$1,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF5B718C),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${approval.$2['name'] ?? '—'}\n${_date(approval.$2['approvedAt'])}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      SizedBox(
                        width: approvalWidth,
                        child: Material(
                          color: const Color(0xFFEAF3FF),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: Color(0xFFD6E4F5)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _viewPr,
                            child: const SizedBox(
                              height: 94,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.description_outlined,
                                    color: _blue,
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'View PR',
                                    style: TextStyle(
                                      color: _blue,
                                      fontWeight: FontWeight.w600,
                                    ),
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
              ),
            ],
          );
        },
      ),
    ],
    key: _detailsKey,
    color: const Color(0xFFFAFCFF),
  );

  Widget _requestedItems() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF3F7FC),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE1EAF4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _data['requestType'] == 'Service'
              ? 'Requested Service'
              : 'Requested Items',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        if (_data['requestType'] == 'Service')
          Text('${_data['serviceDetails'] ?? ''}')
        else
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: constraints.maxWidth < 580 ? 580 : constraints.maxWidth,
                child: Table(
                  columnWidths: const {
                    0: FixedColumnWidth(65),
                    1: FixedColumnWidth(110),
                    2: FlexColumnWidth(),
                    3: FixedColumnWidth(125),
                  },
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  border: const TableBorder(
                    horizontalInside: BorderSide(color: Color(0xFFDDE7F3)),
                  ),
                  children: [
                    TableRow(
                      decoration: const BoxDecoration(color: Color(0xFFEAF1FB)),
                      children: [
                        for (final title in [
                          'Quantity',
                          'Part Number',
                          'Description',
                          'Date Required',
                        ])
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF5B718C),
                              ),
                            ),
                          ),
                      ],
                    ),
                    for (final item in _data['items'] as List? ?? [])
                      TableRow(
                        children: [
                          for (final value in [
                            '${item['quantity'] ?? ''}',
                            '${item['partNumber'] ?? '—'}',
                            '${item['description'] ?? ''}',
                            _date(item['requiredDate']),
                          ])
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 12,
                              ),
                              child: Text(
                                value,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _supplierQuotes() => _panel('Supplier Quotes', [
    if (_quotes.isEmpty)
      const Text(
        'Add supplier quotes using Add Quote above.',
        style: TextStyle(color: Color(0xFF5B718C)),
      ),
    for (var i = 0; i < _quotes.length; i++)
      Card(
        elevation: 0,
        color: const Color(0xFFF3F7FC),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 4,
          ),
          title: Text(
            '${_quotes[i]['supplier']}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quoted Amount: ${_quotes[i]['currency']} ${_quotes[i]['amount']}\nDelivery Terms: ${_quotes[i]['delivery']?.toString().isNotEmpty == true ? _quotes[i]['delivery'] : '—'}\nTerms: ${_quotes[i]['notes']?.toString().isNotEmpty == true ? _quotes[i]['notes'] : '—'}',
              ),
              if (_quotes[i]['document'] is Map)
                TextButton.icon(
                  onPressed: _busy ? null : () => _openDocument(_quotes[i]),
                  icon: const Icon(Icons.attach_file, size: 16),
                  label: Text('${_quotes[i]['document']['fileName']}'),
                ),
            ],
          ),
          trailing: _editable
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit quote',
                      onPressed: _busy ? null : () => _quote(index: i),
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: _blue,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove quote',
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              final removed = _quotes.removeAt(i);
                              if (_selected == removed['id']) _selected = null;
                              _dirty = true;
                            }),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                )
              : null,
        ),
      ),
  ], key: _quotesKey);

  Widget _evaluation() => _panel('Evaluation & Selection', [
    const Text(
      'Compare amounts in the same currency alongside delivery terms.',
      style: TextStyle(fontSize: 12, color: Color(0xFF5B718C)),
    ),
    const SizedBox(height: 12),
    for (final quote in _quotes)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: _selected == quote['id']
              ? const Color(0xFFEAF3FF)
              : const Color(0xFFF8FAFC),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: _selected == quote['id'] ? _blue : const Color(0xFFE1EAF4),
            ),
          ),
          child: ListTile(
            leading: Icon(
              _selected == quote['id']
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: _blue,
            ),
            title: Text(
              '${quote['supplier']} · ${quote['currency']} ${quote['amount']}',
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${quote['delivery'] ?? ''}'),
                if (quote['document'] is Map)
                  TextButton.icon(
                    onPressed: _busy ? null : () => _openDocument(quote),
                    icon: const Icon(Icons.description_outlined, size: 16),
                    label: const Text('View Supplier Quote'),
                  ),
              ],
            ),
            onTap: _editable && !_busy
                ? () => setState(() {
                    _selected = quote['id'] as String;
                    _dirty = true;
                  })
                : null,
          ),
        ),
      ),
    const SizedBox(height: 12),
    TextField(
      controller: _reason,
      readOnly: !_editable || _busy,
      minLines: 3,
      maxLines: null,
      decoration: InputDecoration(
        labelText: 'Reason for supplier selection',
        alignLabelWithHint: true,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onChanged: (_) => setState(() => _dirty = true),
    ),
    if (_editable) ...[
      const SizedBox(height: 16),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: FilledButton.icon(
          onPressed: _busy || _conflict ? null : () => _save(submit: true),
          icon: const Icon(Icons.send_outlined, size: 17),
          label: const Text('Submit for Review'),
        ),
      ),
    ],
  ], key: _evaluationKey);

  Widget _reviewPanel() {
    final canReview =
        _data['status'] == 'Review & Approval' &&
        _review['managerId'] == widget.user.userId;
    final selected = _quotes
        .where((quote) => quote['id'] == _selected)
        .firstOrNull;
    return _panel('Review & Approval', [
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [_chip('${_review['status'] ?? 'Awaiting submission'}')],
      ),
      const SizedBox(height: 14),
      Text(
        'Recommended Supplier',
        style: const TextStyle(fontSize: 12, color: Color(0xFF5B718C)),
      ),
      const SizedBox(height: 5),
      Text(
        selected?['supplier']?.toString() ?? 'Not selected',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      if (selected != null)
        Text('${selected['currency']} ${selected['amount']}'),
      const SizedBox(height: 16),
      const Text(
        'Reason for Supplier Selection',
        style: TextStyle(fontSize: 12, color: Color(0xFF5B718C)),
      ),
      const SizedBox(height: 6),
      SelectableText(
        _reason.text.trim().isEmpty
            ? 'No reason provided.'
            : _reason.text.trim(),
        style: const TextStyle(fontSize: 14, height: 1.5),
      ),
      const Divider(height: 26),
      const Text(
        'Procurement Manager',
        style: TextStyle(fontSize: 12, color: Color(0xFF5B718C)),
      ),
      const SizedBox(height: 5),
      Text('${_review['managerName'] ?? 'Assigned on submission'}'),
      if (_review['submittedAt'] != null)
        Text(
          'Submitted ${_date(_review['submittedAt'])}',
          style: const TextStyle(fontSize: 12, color: Color(0xFF5B718C)),
        ),
      if (_review['message']?.toString().isNotEmpty == true) ...[
        const Divider(height: 26),
        const Text(
          'Review Comments',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text('${_review['message']}'),
      ],
      if (canReview) ...[
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: _busy ? null : () => _decide(false),
              child: const Text('Return for Revision'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF218344),
              ),
              onPressed: _busy ? null : () => _decide(true),
              icon: const Icon(Icons.check, size: 17),
              label: const Text('Approve Selection'),
            ),
          ],
        ),
      ],
      if (_data['status'] == 'PO Ready') ...[
        const SizedBox(height: 16),
        const Text(
          'Supplier selection approved. Purchase order generation is coming soon.',
          style: TextStyle(color: Color(0xFF218344)),
        ),
      ],
    ], key: _reviewKey);
  }

  Widget _actionArea() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_review['status'] == 'returned') ...[
        _panel('Returned for Revision', [
          Text(
            '${_review['message'] ?? ''}',
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 8),
          Text(
            '${_review['reviewedByName'] ?? _review['managerName'] ?? ''}',
            style: const TextStyle(fontSize: 12, color: Color(0xFF5B718C)),
          ),
        ], color: const Color(0xFFFFF8EA)),
        const SizedBox(height: 16),
      ],
      _panel('Action to Complete', [
        DropdownButtonFormField<String>(
          key: ValueKey(_action),
          initialValue: _action,
          isExpanded: true,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(16),
          elevation: 4,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _blue),
          style: const TextStyle(
            color: Color(0xFF19283F),
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            labelText: 'Choose action',
            filled: true,
            fillColor: const Color(0xFFF3F7FC),
            labelStyle: const TextStyle(color: Color(0xFF5B718C)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFD7E5F5)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _blue, width: 1.5),
            ),
          ),
          items:
              const ['Add Quote', 'Evaluation & Selection', 'Review & Approval']
                  .map(
                    (action) => DropdownMenuItem(
                      value: action,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEAF4FF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              switch (action) {
                                'Add Quote' => Icons.upload_file_outlined,
                                'Evaluation & Selection' =>
                                  Icons.fact_check_outlined,
                                _ => Icons.verified_outlined,
                              },
                              color: _blue,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              action,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_action == action)
                            const Icon(
                              Icons.check_circle_rounded,
                              color: _blue,
                              size: 18,
                            ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
          onChanged: _busy ? null : (value) => setState(() => _action = value!),
        ),
        if (_action == 'Add Quote' && _editable) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : () => _quote(),
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text('Add Supplier Quote'),
          ),
          const SizedBox(height: 6),
          const Text(
            'Enter a supplier name before uploading. Add each supplier quote separately.',
            style: TextStyle(fontSize: 12, color: Color(0xFF5B718C)),
          ),
        ],
      ]),
      const SizedBox(height: 16),
      switch (_action) {
        'Evaluation & Selection' => _evaluation(),
        'Review & Approval' => _reviewPanel(),
        _ => const SizedBox.shrink(),
      },
    ],
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty && !_busy,
    onPopInvokedWithResult: (didPop, result) async {
      if (!didPop && !_busy && await confirmLeave() && mounted) {
        setState(() => _dirty = false);
        widget.onBack();
      }
    },
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          if (_conflict)
            MaterialBanner(
              content: const Text(
                'This PR changed while you were editing. Reload before saving.',
              ),
              actions: [
                TextButton(
                  onPressed: () => setState(_load),
                  child: const Text('Reload'),
                ),
              ],
            ),
          const SizedBox(height: 16),
          _stages(),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final details = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _specifications(),
                  if (_quotes.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _supplierQuotes(),
                  ],
                ],
              );
              final review = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [_actionArea()],
              );
              return constraints.maxWidth >= 1000
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: details),
                        const SizedBox(width: 18),
                        Expanded(flex: 5, child: review),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [details, const SizedBox(height: 16), review],
                    );
            },
          ),
        ],
      ),
    ),
  );
}
