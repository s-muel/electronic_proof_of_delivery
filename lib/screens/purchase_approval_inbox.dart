import 'package:flutter/material.dart';
import 'purchase_requisitions_screen.dart';

class PurchaseApprovalInbox extends StatelessWidget {
  const PurchaseApprovalInbox({
    super.key,
    this.embedded = false,
    this.managementMode = false,
  });
  final bool embedded;
  final bool managementMode;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: embedded ? null : AppBar(title: const Text('PR Manager')),
    body: PurchaseRequisitionsScreen(
      managerMode: true,
      managementMode: managementMode,
    ),
  );
}
