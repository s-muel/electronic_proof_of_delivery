import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/purchase_requisition_service.dart';

class PurchaseRequisitionForm extends StatefulWidget {
  const PurchaseRequisitionForm({
    super.key,
    this.id,
    this.initial,
    this.readOnly = false,
  });
  final bool readOnly;
  final String? id;
  final Map<String, dynamic>? initial;

  @override
  State<PurchaseRequisitionForm> createState() =>
      _PurchaseRequisitionFormState();
}

class _RequestItem {
  _RequestItem(Map<String, dynamic> data)
    : part = TextEditingController(text: data['partNumber']?.toString() ?? ''),
      description = TextEditingController(
        text: data['description']?.toString() ?? '',
      ),
      quantity = TextEditingController(
        text: data['quantity']?.toString() ?? '1',
      ),
      requiredDate = DateTime.tryParse(data['requiredDate']?.toString() ?? '');
  final TextEditingController part, description, quantity;
  DateTime? requiredDate;
  void dispose() {
    part.dispose();
    description.dispose();
    quantity.dispose();
  }
}

class _PurchaseRequisitionFormState extends State<PurchaseRequisitionForm> {
  final _form = GlobalKey<FormState>();
  late final String _id;
  late final TextEditingController _title,
      _file,
      _mwr,
      _otherPurpose,
      _service,
      _comments;
  final _items = <_RequestItem>[];
  String? _type;
  late String _purpose;
  bool? _capital;
  DateTime? _requiredDate;
  bool _saving = false;
  late final Future<String> _numberPreview;
  bool _attemptedSave = false;

  @override
  void initState() {
    super.initState();
    final data = widget.initial ?? {};
    _numberPreview = data['prNumber'] is String
        ? Future.value(data['prNumber'] as String)
        : PurchaseRequisitionService.nextNumber();
    _id = widget.id ?? PurchaseRequisitionService.newId();
    _title = TextEditingController(text: data['title'] as String? ?? '');
    _file = TextEditingController(text: data['fileNumber'] as String? ?? '');
    _mwr = TextEditingController(text: data['mwrNumber'] as String? ?? '');
    _otherPurpose = TextEditingController(
      text: data['otherPurpose'] as String? ?? '',
    );
    _service = TextEditingController(
      text: data['serviceDetails'] as String? ?? '',
    );
    _comments = TextEditingController(text: data['comments'] as String? ?? '');
    _type = data['requestType'] as String?;
    _purpose = data['purpose'] as String? ?? 'Required for Job';
    _capital = data['capitalItem'] as bool?;
    _requiredDate = DateTime.tryParse(data['requiredDate'] as String? ?? '');
    for (final item in data['items'] as List? ?? []) {
      final itemData = Map<String, dynamic>.from(item as Map);
      _items.add(
        _RequestItem({
          ...itemData,
          'requiredDate': itemData['requiredDate'] ?? data['requiredDate'],
        }),
      );
    }
    if (_items.isEmpty) _items.add(_RequestItem({}));
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _file,
      _mwr,
      _otherPurpose,
      _service,
      _comments,
    ]) {
      controller.dispose();
    }
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _save({bool sendForApproval = false}) async {
    setState(() => _attemptedSave = true);
    final fieldsValid = _form.currentState!.validate();
    if (!fieldsValid || _type == null || _capital == null) return;
    setState(() => _saving = true);
    try {
      String? managerId;
      if (sendForApproval && widget.initial?['status'] == 'Action Required') {
        managerId = widget.initial?['approvalManagerId'] as String?;
        if (managerId == null || managerId.isEmpty) {
          throw StateError(
            'This request has no assigned manager. Ask your administrator to check its approval routing.',
          );
        }
      } else if (sendForApproval) {
        final managers = await PurchaseRequisitionService.departmentManagers();
        if (!mounted) return;
        if (managers.isEmpty) {
          throw StateError(
            'No active departmental manager was found. Ask your administrator to assign one.',
          );
        }
        managerId = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            titlePadding: EdgeInsets.zero,
            title: Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Color(0xFFEAF3FF),
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.forward_to_inbox_outlined,
                    color: Color(0xFF0F5FB8),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Send for Approval',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF123E6B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            content: SizedBox(
              width: 420,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .5,
                ),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    const Text(
                      'Choose a departmental manager to review this request.',
                      style: TextStyle(color: Color(0xFF5B718C), fontSize: 14),
                    ),
                    const SizedBox(height: 16),
                    for (final manager in managers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: const Color(0xFFF8FBFF),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: Color(0xFFD6E4F5)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            onTap: () => Navigator.pop(context, manager.id),
                            title: Text(
                              manager.data()['fullName']?.toString() ??
                                  manager.id,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF172033),
                              ),
                            ),
                            subtitle: Text(
                              manager.data()['department']?.toString() ?? '',
                              style: const TextStyle(
                                color: Color(0xFF5B718C),
                                fontSize: 12,
                              ),
                            ),
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFEAF3FF),
                              child: Icon(
                                Icons.person_outline,
                                color: Color(0xFF0F5FB8),
                              ),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right,
                              color: Color(0xFF0F5FB8),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
        if (managerId == null) return;
      }
      await PurchaseRequisitionService.saveDraft(_id, {
        'title': _title.text.trim(),
        'requestType': _type,
        'purpose': _purpose,
        'capitalItem': _capital,
        'otherPurpose': _purpose == 'Other Purpose'
            ? _otherPurpose.text.trim()
            : '',
        'fileNumber': _purpose == 'Required for Job' ? _file.text.trim() : '',
        'mwrNumber': _purpose == 'Required for Servicing'
            ? _mwr.text.trim()
            : '',
        'requiredDate': _requiredDate?.toIso8601String(),
        'serviceDetails': _service.text.trim(),
        'comments': _comments.text.trim(),
        'items': _type == 'Product'
            ? [
                for (final item in _items)
                  {
                    'partNumber': item.part.text.trim(),
                    'description': item.description.text.trim(),
                    'quantity': num.tryParse(item.quantity.text.trim()),
                    'requiredDate': item.requiredDate?.toIso8601String(),
                  },
              ]
            : [],
      }, managerId: managerId);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message.toString()
                  : error is FirebaseException &&
                        error.code == 'permission-denied'
                  ? 'Your account could not save this PR. Ask your administrator to check purchase request and numbering permissions.'
                  : error is FirebaseException
                  ? 'Could not save the request (${error.code}). Please try again.'
                  : 'Could not save the request. Check your connection and account access, then try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    bool required = false,
    int lines = 1,
    bool expandWithText = false,
  }) => TextFormField(
    controller: controller,
    minLines: lines,
    maxLines: expandWithText || lines > 1 ? null : 1,
    decoration: _decoration(label),
    validator: required
        ? (value) =>
              value == null || value.trim().isEmpty ? 'Enter $label' : null
        : null,
  );

  Widget _itemFields(_RequestItem item) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 760;
      final space = constraints.maxWidth - (wide ? 36 : 12);
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          SizedBox(
            width: wide ? space * .13 : space / 2,
            child: TextFormField(
              controller: item.quantity,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: _decoration('Quantity'),
              validator: (value) {
                final quantity = num.tryParse(value?.trim() ?? '');
                return quantity == null || !quantity.isFinite || quantity <= 0
                    ? 'Enter a positive quantity'
                    : null;
              },
            ),
          ),
          SizedBox(
            width: wide ? space * .22 : space / 2,
            child: _field('Part number', item.part),
          ),
          SizedBox(
            width: wide ? space * .43 : constraints.maxWidth,
            child: _field(
              'Description',
              item.description,
              expandWithText: true,
            ),
          ),
          SizedBox(
            width: wide ? space * .22 : constraints.maxWidth,
            child: TextFormField(
              key: ValueKey('${identityHashCode(item)}-${item.requiredDate}'),
              initialValue: item.requiredDate == null
                  ? ''
                  : MaterialLocalizations.of(
                      context,
                    ).formatCompactDate(item.requiredDate!),
              readOnly: true,
              decoration: _decoration('Date required').copyWith(
                prefixIcon: const Icon(
                  Icons.calendar_month_outlined,
                  size: 19,
                  color: Color(0xFF0F5FB8),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 34,
                  minHeight: 40,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 14,
                ),
              ),
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate:
                      item.requiredDate ?? _requiredDate ?? DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (date != null && mounted && _items.contains(item)) {
                  setState(() => item.requiredDate = date);
                }
              },
            ),
          ),
        ],
      );
    },
  );

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFD0D7DE)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFD0D7DE)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Colors.blue, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Colors.red),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Colors.red, width: 1.5),
    ),
    errorStyle: const TextStyle(color: Colors.red),
  );

  Widget _section(
    String title,
    IconData icon,
    List<Widget> children, {
    bool compact = false,
    String? error,
  }) => AbsorbPointer(
    absorbing: widget.readOnly,
    child: Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: EdgeInsets.all(compact ? 12 : 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: error == null ? const Color(0xFFE3E8EF) : Colors.red,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: compact ? 30 : 38,
                  height: compact ? 30 : 38,
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: Colors.blue,
                    size: compact ? 18 : 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: compact ? 15 : 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 6 : 18),
            if (compact)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 42),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              )
            else
              ...children,
            if (error != null) ...[
              const SizedBox(height: 6),
              Text(
                error,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: _saving,
          child: Form(
            key: _form,
            autovalidateMode: _attemptedSave
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFEAF3FF), Color(0xFFF8FBFF)],
                          ),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: const Color(0xFFD8E7FB)),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Back',
                              onPressed: _saving
                                  ? null
                                  : () => Navigator.of(context).maybePop(),
                              icon: const Icon(
                                Icons.arrow_back,
                                color: Color(0xFF0F5FB8),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.request_quote_outlined,
                              color: Colors.blue,
                              size: 34,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.id == null
                                        ? 'New Purchase Requisition'
                                        : 'Edit Purchase Requisition',
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Enter the request details and save your draft.',
                                    style: TextStyle(color: Colors.black54),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth >= 900
                              ? (constraints.maxWidth - 24) / 3
                              : constraints.maxWidth;
                          return Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              SizedBox(
                                width: width,
                                child: _section(
                                  'Description of Request',
                                  Icons.description_outlined,
                                  [
                                    Wrap(
                                      spacing: 8,
                                      alignment: WrapAlignment.start,
                                      children: [
                                        for (final type in [
                                          'Product',
                                          'Service',
                                        ])
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Checkbox(
                                                activeColor: const Color(
                                                  0xFF0F5FB8,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                side: const BorderSide(
                                                  color: Color(0xFF8BA8C5),
                                                  width: 1.5,
                                                ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                semanticLabel: type,
                                                value: _type == type,
                                                onChanged: (_) => setState(
                                                  () => _type = type,
                                                ),
                                              ),
                                              Text(type),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ],
                                  compact: true,
                                  error: _attemptedSave && _type == null
                                      ? 'Choose Product or Service'
                                      : null,
                                ),
                              ),
                              SizedBox(
                                width: width,
                                child: _section(
                                  'Capital Item?',
                                  Icons.inventory_2_outlined,
                                  [
                                    Wrap(
                                      spacing: 12,
                                      alignment: WrapAlignment.start,
                                      children: [
                                        for (final option in [true, false])
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Checkbox(
                                                activeColor: const Color(
                                                  0xFF0F5FB8,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                side: const BorderSide(
                                                  color: Color(0xFF8BA8C5),
                                                  width: 1.5,
                                                ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                semanticLabel: option
                                                    ? 'Capital item yes'
                                                    : 'Capital item no',
                                                value: _capital == option,
                                                onChanged: (_) => setState(
                                                  () => _capital = option,
                                                ),
                                              ),
                                              Text(option ? 'Yes' : 'No'),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ],
                                  compact: true,
                                  error: _attemptedSave && _capital == null
                                      ? 'Choose Yes or No'
                                      : null,
                                ),
                              ),
                              SizedBox(
                                width: width,
                                child: _section(
                                  'Purchase Request No.',
                                  Icons.tag,
                                  [
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minHeight: 40,
                                      ),
                                      child: Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: FutureBuilder<String>(
                                          future: _numberPreview,
                                          builder: (context, snapshot) => Text(
                                            snapshot.data ??
                                                (snapshot.hasError
                                                    ? 'Number assigned when saved'
                                                    : 'Loading next number…'),
                                            textAlign: TextAlign.start,
                                            style: const TextStyle(
                                              color: Color(0xFF0F5FB8),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  compact: true,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      _section('Request Details', Icons.assignment_outlined, [
                        _field('Request title', _title, required: true),
                        const SizedBox(height: 16),
                        const Text(
                          'Purpose',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final purpose in [
                              'Required for Job',
                              'Required for Servicing',
                              'Other Purpose',
                            ])
                              ChoiceChip(
                                label: Text(purpose),
                                selected: _purpose == purpose,
                                selectedColor: const Color(0xFF0F5FB8),
                                backgroundColor: const Color(0xFFF1F3F5),
                                checkmarkColor: Colors.white,
                                labelStyle: TextStyle(
                                  color: _purpose == purpose
                                      ? Colors.white
                                      : const Color(0xFF334155),
                                  fontWeight: _purpose == purpose
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                                side: BorderSide(
                                  color: _purpose == purpose
                                      ? const Color(0xFF0F5FB8)
                                      : const Color(0xFF94A3B8),
                                ),
                                onSelected: (_) =>
                                    setState(() => _purpose = purpose),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (_purpose == 'Required for Job')
                          _field('File No.', _file),
                        if (_purpose == 'Required for Servicing')
                          _field('MWR No.', _mwr),
                        if (_purpose == 'Other Purpose') ...[
                          _field('State Below', _otherPurpose, lines: 2),
                        ],
                        const SizedBox(height: 12),
                      ]),
                      const SizedBox(height: 16),
                      if (_type != null)
                        _section(
                          _type == 'Product'
                              ? 'Requested Items'
                              : 'Service Details',
                          Icons.inventory_2_outlined,
                          [
                            if (_type == 'Product') ...[
                              for (var i = 0; i < _items.length; i++)
                                Card(
                                  color: const Color(0xFFF8FBFF),
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: const BorderSide(
                                      color: Color(0xFFE3E8EF),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text('Item ${i + 1}'),
                                            ),
                                            if (_items.length > 1)
                                              IconButton(
                                                tooltip: 'Remove item',
                                                icon: const Icon(Icons.close),
                                                onPressed: () => setState(
                                                  () => _items
                                                      .removeAt(i)
                                                      .dispose(),
                                                ),
                                              ),
                                          ],
                                        ),
                                        _itemFields(_items[i]),
                                      ],
                                    ),
                                  ),
                                ),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () => setState(
                                    () => _items.add(_RequestItem({})),
                                  ),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add item'),
                                ),
                              ),
                            ] else
                              _field('Service details', _service, lines: 4),
                          ],
                        ),
                      const SizedBox(height: 16),
                      _section('Additional Details', Icons.article_outlined, [
                        _field('PR comments', _comments, lines: 3),
                      ]),
                      const SizedBox(height: 24),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: widget.readOnly
                            ? const SizedBox.shrink()
                            : Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _saving ? null : () => _save(),
                                    icon: const Icon(Icons.save_outlined),
                                    label: Text(
                                      [
                                            'Pending Approvals',
                                            'Action Required',
                                          ].contains(widget.initial?['status'])
                                          ? 'Save Changes'
                                          : 'Save to Draft',
                                    ),
                                  ),
                                  if (widget.initial?['status'] !=
                                      'Pending Approvals')
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFF0F5FB8,
                                        ),
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: _saving
                                          ? null
                                          : () => _save(sendForApproval: true),
                                      icon: _saving
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(Icons.send_outlined),
                                      label: Text(
                                        _saving
                                            ? 'Saving…'
                                            : widget.initial?['status'] ==
                                                  'Action Required'
                                            ? 'Send as Action Completed'
                                            : 'Send for Approval',
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
