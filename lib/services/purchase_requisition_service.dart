import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_auth_service.dart';

class PurchaseRequisitionService {
  static Stream<QuerySnapshot<Map<String, dynamic>>>
  watchProcurementRequests() => _requests
      .where(
        'status',
        whereIn: [
          'Pending Approvals',
          'Ready to Submit',
          'Submitted',
          'Received',
          'Evaluation & Selection',
          'Review & Approval',
          'PO Ready',
        ],
      )
      .snapshots();
  static bool canEdit(Map<String, dynamic> request) {
    final approval = request['managerApproval'];
    final managerApproved = approval is Map && approval['status'] == 'approved';
    final action = request['actionRequired'];
    return request['status'] == 'Drafts' ||
        (request['status'] == 'Action Required' &&
            !(action is Map &&
                action['targetUserId'] != null &&
                action['targetUserId'] != request['requestedByUserId'])) ||
        (request['status'] == 'Pending Approvals' && !managerApproved);
  }

  static String _formatNumber(int year, int sequence) =>
      'BAJ/PR/${year.toString().substring(2)}/${sequence.toString().padLeft(4, '0')}';

  static Future<String> nextNumber() async {
    final year = DateTime.now().year;
    final counter = await FirebaseFirestore.instance
        .collection('purchaseRequisitionCounters')
        .doc('$year')
        .get(const GetOptions(source: Source.server));
    return _formatNumber(
      year,
      (counter.data()?['lastNumber'] as int? ?? 0) + 1,
    );
  }

  static final _requests = FirebaseFirestore.instance.collection(
    'purchaseRequisitions',
  );

  static Stream<QuerySnapshot<Map<String, dynamic>>> watchMyRequests() {
    final uid = FirebaseAuthService.currentFirebaseUser?.uid;
    if (uid == null) throw StateError('Sign in to view purchase requests.');
    return _requests.where('requestedByUserId', isEqualTo: uid).snapshots();
  }

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  managementUsers() async {
    final result = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'management')
        .where('isActive', isEqualTo: true)
        .get();
    return result.docs;
  }

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  departmentManagers() async {
    final profile = await FirebaseAuthService.getCurrentUserProfile();
    if (profile == null || profile.department.trim().isEmpty) {
      throw StateError(
        'Your profile needs a department before requesting approval.',
      );
    }
    final result = await FirebaseFirestore.instance
        .collection('users')
        .where('department', isEqualTo: profile.department)
        .where(
          'role',
          whereIn: [
            'manager',
            'management',
            'manager_officer',
            'manager/officer',
          ],
        )
        .get();
    return result.docs
        .where(
          (doc) =>
              doc.data()['isActive'] == true &&
              doc.id != FirebaseAuthService.currentFirebaseUser?.uid,
        )
        .toList();
  }

  static Stream<QuerySnapshot<Map<String, dynamic>>> watchApprovals({
    bool directorOnly = false,
  }) async* {
    final uid = FirebaseAuthService.currentFirebaseUser?.uid;
    if (uid == null) throw StateError('Sign in to view approvals.');
    final profile = await FirebaseAuthService.getCurrentUserProfile();
    if (profile == null ||
        (profile.department.trim().isEmpty && profile.role != 'management')) {
      throw StateError('Your profile needs a department to view PR approvals.');
    }
    if (directorOnly || profile.role == 'management') {
      yield* _requests.where('approvalDirectorId', isEqualTo: uid).snapshots();
      return;
    }
    yield* _requests
        .where('approvalManagerId', isEqualTo: uid)
        .where('department', isEqualTo: profile.department)
        .snapshots();
  }

  static Future<void> saveDraft(
    String id,
    Map<String, dynamic> details, {
    String? managerId,
  }) async {
    final profile = await FirebaseAuthService.getCurrentUserProfile();
    final uid = FirebaseAuthService.currentFirebaseUser?.uid;
    if (uid == null || profile == null || !profile.isActive) {
      throw StateError('Sign in with an active account to save a request.');
    }
    final reference = _requests.doc(id);
    final year = DateTime.now().year;
    final counterReference = FirebaseFirestore.instance
        .collection('purchaseRequisitionCounters')
        .doc('$year');
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final existing = await transaction.get(reference);
      if (existing.exists &&
          (existing.data()?['requestedByUserId'] != uid ||
              !canEdit(existing.data()!))) {
        throw StateError(
          'This request has been approved or moved forward and can no longer be edited.',
        );
      }
      final pending = existing.data()?['status'] == 'Pending Approvals';
      if (existing.data()?['status'] == 'Action Required' &&
          managerId != null &&
          managerId != existing.data()?['approvalManagerId']) {
        throw StateError(
          'Return this request to the manager who requested the action.',
        );
      }
      if (pending && managerId != null) {
        throw StateError(
          'This request is already awaiting manager approval. Reopen it to save your changes.',
        );
      }
      final needsNumber = existing.data()?['prNumber'] == null;
      Map<String, dynamic>? manager;
      if (managerId != null) {
        manager = (await transaction.get(
          FirebaseFirestore.instance.collection('users').doc(managerId),
        )).data();
        if (managerId == uid ||
            manager?['isActive'] != true ||
            manager?['department'] != profile.department ||
            ![
              'manager',
              'management',
              'manager_officer',
              'manager/officer',
            ].contains(manager?['role'])) {
          throw StateError('Choose an active manager in your department.');
        }
      }
      final numbering = <String, dynamic>{};
      if (needsNumber) {
        final counter = await transaction.get(counterReference);
        final sequence = (counter.data()?['lastNumber'] as int? ?? 0) + 1;
        numbering.addAll({
          'prNumber': _formatNumber(year, sequence),
          'prYear': year,
          'prSequence': sequence,
        });
        transaction.set(counterReference, {'lastNumber': sequence});
      }
      transaction.set(reference, {
        ...details,
        ...numbering,
        'status': pending || managerId != null
            ? 'Pending Approvals'
            : existing.data()?['status'] == 'Action Required'
            ? 'Action Required'
            : 'Drafts',
        if (managerId != null) ...{
          'approvalManagerId': managerId,
          'approvalManagerName': manager!['fullName'],
          'sentForApprovalAt': FieldValue.serverTimestamp(),
        },
        'requestedByUserId': uid,
        'requestedByName': profile.fullName,
        'department': profile.department,
        if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  static String newId() => _requests.doc().id;

  static Future<void> review(
    String id, {
    String? actionMessage,
    String? directorId,
  }) async {
    final profile = await FirebaseAuthService.getCurrentUserProfile();
    final uid = FirebaseAuthService.currentFirebaseUser?.uid;
    if (profile == null || uid == null || !profile.isActive) {
      throw StateError('Sign in with an active manager account.');
    }
    final message = actionMessage?.trim();
    if (actionMessage != null && (message!.isEmpty || message.length > 2000)) {
      throw StateError('Enter a message of up to 2000 characters.');
    }
    final reference = _requests.doc(id);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final data = (await transaction.get(reference)).data();
      final approval = data?['managerApproval'];
      if (data == null ||
          data['status'] != 'Pending Approvals' ||
          data['approvalManagerId'] != uid ||
          data['department'] != profile.department ||
          ![
            'manager',
            'management',
            'manager_officer',
            'manager/officer',
          ].contains(profile.role) ||
          (approval is Map &&
              approval['status'] == 'approved' &&
              (actionMessage != null || data['approvalDirectorId'] != null))) {
        throw StateError('This PR is no longer awaiting your approval.');
      }
      final director = data['directorApproval'];
      Map<String, dynamic>? directorProfile;
      if (message == null) {
        if (directorId == null ||
            directorId == uid ||
            directorId == data['requestedByUserId']) {
          throw StateError(
            'Choose another Management user for Director approval.',
          );
        }
        directorProfile = (await transaction.get(
          FirebaseFirestore.instance.collection('users').doc(directorId),
        )).data();
        if (directorProfile?['isActive'] != true ||
            directorProfile?['role'] != 'management') {
          throw StateError(
            'Choose an active Management user for Director approval.',
          );
        }
      }
      transaction.update(reference, {
        'updatedAt': FieldValue.serverTimestamp(),
        if (message != null) ...{
          'status': 'Action Required',
          'actionRequired': {
            'message': message,
            'byUserId': uid,
            'byName': profile.fullName,
            'targetUserId': data['requestedByUserId'],
            'createdAt': FieldValue.serverTimestamp(),
          },
        } else ...{
          'approvalDirectorId': directorId,
          'approvalDirectorName': directorProfile!['fullName'],
          if (!(approval is Map && approval['status'] == 'approved'))
            'managerApproval': {
              'status': 'approved',
              'userId': uid,
              'name': profile.fullName,
              'title': 'Departmental Manager',
              'approvedAt': FieldValue.serverTimestamp(),
            },
          'status': director is Map && director['status'] == 'approved'
              ? 'Submitted'
              : 'Pending Approvals',
        },
      });
    });
  }

  static Future<void> approveAsDirector(
    String id, {
    String? actionMessage,
  }) async {
    final profile = await FirebaseAuthService.getCurrentUserProfile();
    final uid = FirebaseAuthService.currentFirebaseUser?.uid;
    if (profile == null ||
        uid == null ||
        !profile.isActive ||
        profile.role != 'management') {
      throw StateError('Sign in with an active Management account.');
    }
    final reference = _requests.doc(id);
    final message = actionMessage?.trim();
    if (message != null && (message.isEmpty || message.length > 2000)) {
      throw StateError('Enter a message of up to 2000 characters.');
    }
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final data = (await transaction.get(reference)).data();
      final manager = data?['managerApproval'];
      final director = data?['directorApproval'];
      if (data == null ||
          data['status'] != 'Pending Approvals' ||
          data['approvalDirectorId'] != uid ||
          data['requestedByUserId'] == uid ||
          !(manager is Map && manager['status'] == 'approved') ||
          (director is Map && director['status'] == 'approved')) {
        throw StateError(
          'This PR is no longer awaiting your Director approval.',
        );
      }
      transaction.update(reference, {
        if (message != null) ...{
          'status': 'Action Required',
          'actionRequired': {
            'message': message,
            'byUserId': uid,
            'byName': profile.fullName,
            'targetUserId': data['approvalManagerId'],
            'createdAt': FieldValue.serverTimestamp(),
          },
          'actionResponse': FieldValue.delete(),
        } else ...{
          'directorApproval': {
            'status': 'approved',
            'userId': uid,
            'name': profile.fullName,
            'title': 'Director',
            'approvedAt': FieldValue.serverTimestamp(),
          },
          'status': 'Submitted',
          'submittedAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static Future<void> completeManagerAction(String id, String response) async {
    final message = response.trim();
    if (message.isEmpty || message.length > 2000) {
      throw StateError('Enter a response of up to 2000 characters.');
    }
    final profile = await FirebaseAuthService.getCurrentUserProfile();
    final uid = FirebaseAuthService.currentFirebaseUser?.uid;
    if (profile == null || uid == null || !profile.isActive) {
      throw StateError('Sign in again to respond.');
    }
    final reference = _requests.doc(id);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final data = (await transaction.get(reference)).data();
      final action = data?['actionRequired'];
      if (data == null ||
          data['status'] != 'Action Required' ||
          data['approvalManagerId'] != uid ||
          !(action is Map &&
              action['targetUserId'] == uid &&
              action['byUserId'] == data['approvalDirectorId']) ||
          data['department'] != profile.department ||
          ![
            'manager',
            'management',
            'manager_officer',
            'manager/officer',
          ].contains(profile.role)) {
        throw StateError('This action is no longer awaiting your response.');
      }
      transaction.update(reference, {
        'actionResponse': {
          'message': message,
          'byUserId': uid,
          'byName': profile.fullName,
          'createdAt': FieldValue.serverTimestamp(),
        },
        'status': 'Pending Approvals',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
