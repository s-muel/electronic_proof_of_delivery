import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:e_pod/models/app_user_model.dart';
import 'package:e_pod/screens/procurement_work_area.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Procurement workspace fits desktop and phone and navigates to quotes', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [1400.0, 390.0]) {
      tester.view.physicalSize = Size(width, 1000);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ProcurementWorkArea(
        key: ValueKey(width),
        id: 'pr-test',
        initial: {
          'prNumber': 'BAJ/PR/26/0001', 'title': 'Printer consumables for the Transport office',
          'status': 'Evaluation & Selection', 'requestType': 'Product', 'capitalItem': false,
          'purpose': 'Required for Job', 'fileNumber': 'TR-01', 'department': 'Transport',
          'requestedByName': 'Requesting Officer', 'createdAt': '2026-11-20',
          'managerApproval': {'name': 'Department Manager', 'approvedAt': '2026-11-20'},
          'directorApproval': {'name': 'Director', 'approvedAt': '2026-11-20'},
          'items': [{'description': 'Printer toner cartridge', 'quantity': 2, 'partNumber': 'CF217A', 'requiredDate': '2026-11-25'}],
          'procurement': {'version': 1, 'quotes': [
            {'id': 'quote-1', 'supplier': 'Office Supplies Ghana', 'currency': 'GHS', 'amount': 320, 'delivery': 'Within 2 working days', 'notes': 'Compatible with existing printer'},
          ]},
        },
        updates: const Stream<DocumentSnapshot<Map<String, dynamic>>>.empty(),
        user: const AppUserModel(userId: 'procurement-1', fullName: 'Procurement Officer', email: '', role: 'officer', department: 'Procurement', createdAt: '', updatedAt: ''),
        onBack: () {},
      ))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('BAJ/PR/26/0001'), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
      await tester.tap(find.text('Supplier Quotes').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Office Supplies Ghana'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
