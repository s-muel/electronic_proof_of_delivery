import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/app_user_model.dart';
import 'firebase_auth_service.dart';

class ProcurementService {
  static const managerRoles = [
    'manager',
    'management',
    'manager_officer',
    'manager/officer',
  ];
  static final _requests = FirebaseFirestore.instance.collection(
    'purchaseRequisitions',
  );

  static Future<AppUserModel> _profile() async {
    final user = await FirebaseAuthService.getCurrentUserProfile();
    if (user == null ||
        !user.isActive ||
        user.department != 'Procurement' ||
        ![
          'officer',
          'officer in charge',
          ...managerRoles,
        ].contains(user.role)) {
      throw StateError('Sign in with an active Procurement account.');
    }
    return user;
  }

  static Future<void> save(
    String id, {
    required int version,
    required List<Map<String, dynamic>> quotes,
    required String? selectedQuoteId,
    required String reason,
    String? reviewManagerId,
  }) async {
    final user = await _profile();
    final quoteIds = quotes.map((quote) => quote['id']).toList();
    if (quoteIds.toSet().length != quotes.length ||
        quotes.any(
          (quote) =>
              quote['supplier'] is! String ||
              (quote['supplier'] as String).trim().isEmpty ||
              quote['amount'] is! num ||
              !(quote['amount'] as num).isFinite ||
              (quote['amount'] as num) <= 0 ||
              quote['currency'] is! String ||
              (quote['currency'] as String).trim().isEmpty,
        )) {
      throw StateError(
        'Each quote needs a supplier, currency and positive amount.',
      );
    }
    if (selectedQuoteId != null && !quoteIds.contains(selectedQuoteId)) {
      throw StateError('Choose one of the saved supplier quotes.');
    }
    if (reviewManagerId != null &&
        (selectedQuoteId == null || reason.trim().isEmpty)) {
      throw StateError(
        'Select a supplier and explain your recommendation before submitting.',
      );
    }
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final reference = _requests.doc(id);
      final data = (await transaction.get(reference)).data();
      final procurement = Map<String, dynamic>.from(
        data?['procurement'] as Map? ?? {},
      );
      if (data == null ||
          ![
            'Submitted',
            'Received',
            'Evaluation & Selection',
          ].contains(data['status'])) {
        throw StateError('This PR is not available for procurement editing.');
      }
      if ((procurement['version'] ?? 0) != version) {
        throw StateError(
          'Another user updated this PR. Reload the work area before saving.',
        );
      }
      Map<String, dynamic>? manager;
      if (reviewManagerId != null) {
        manager = (await transaction.get(
          FirebaseFirestore.instance.collection('users').doc(reviewManagerId),
        )).data();
        if (reviewManagerId == user.userId ||
            manager?['isActive'] != true ||
            manager?['department'] != 'Procurement' ||
            !managerRoles.contains(manager?['role'])) {
          throw StateError('Choose another active Procurement manager.');
        }
      }
      transaction.update(reference, {
        'procurement': {
          ...procurement,
          'version': version + 1,
          'quotes': quotes,
          'quoteIds': quoteIds,
          'selectedQuoteId': selectedQuoteId,
          'selectionReason': reason.trim(),
          if (reviewManagerId != null)
            'review': {
              'status': 'pending',
              'managerId': reviewManagerId,
              'managerName': manager!['fullName'],
              'submittedBy': user.userId,
              'submittedAt': FieldValue.serverTimestamp(),
            },
        },
        'status': reviewManagerId != null
            ? 'Review & Approval'
            : quotes.isEmpty
            ? 'Received'
            : 'Evaluation & Selection',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static Future<void> review(
    String id,
    int version, {
    required bool approve,
    String message = '',
  }) async {
    final user = await _profile();
    if (!managerRoles.contains(user.role)) {
      throw StateError('A Procurement manager must review the selection.');
    }
    if (!approve && message.trim().isEmpty) {
      throw StateError('Explain what needs to be revised.');
    }
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final reference = _requests.doc(id);
      final data = (await transaction.get(reference)).data();
      final procurement = Map<String, dynamic>.from(
        data?['procurement'] as Map? ?? {},
      );
      final review = Map<String, dynamic>.from(
        procurement['review'] as Map? ?? {},
      );
      if (data?['status'] != 'Review & Approval' ||
          review['managerId'] != user.userId ||
          review['status'] != 'pending' ||
          procurement['version'] != version) {
        throw StateError(
          'This supplier selection is no longer awaiting your review.',
        );
      }
      transaction.update(reference, {
        'procurement': {
          ...procurement,
          'version': version + 1,
          'review': {
            ...review,
            'status': approve ? 'approved' : 'returned',
            'message': message.trim(),
            'reviewedBy': user.userId,
            'reviewedByName': user.fullName,
            'reviewedAt': FieldValue.serverTimestamp(),
          },
        },
        'status': approve ? 'PO Ready' : 'Evaluation & Selection',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
