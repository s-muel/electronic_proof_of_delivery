import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/purchase_requisition_service.dart';
import '../services/firebase_auth_service.dart';
import '../screens/purchase_approval_inbox.dart';
import '../screens/purchase_requisition_preview.dart';

class ManagerWelcomeBanner extends StatelessWidget {
  const ManagerWelcomeBanner({
    super.key,
    required this.name,
    required this.title,
    required this.onRefresh,
    required this.onLogout,
  });
  final String name, title;
  final VoidCallback onRefresh, onLogout;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: const Color(0xFFD6E4F5)),
    ),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF3FF),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.manage_accounts_outlined,
            color: Color(0xFF0F5FB8),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF172033),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                name.trim().isEmpty ? 'Welcome' : 'Welcome, $name',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text(
                'Review purchase requests and manage departmental work.',
                style: TextStyle(color: Color(0xFF5B718C), fontSize: 13),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            IconButton.filledTonal(
              onPressed: onRefresh,
              tooltip: 'Refresh dashboard',
              icon: const Icon(Icons.refresh),
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFEAF3FF),
                foregroundColor: const Color(0xFF0F5FB8),
              ),
            ),
            IconButton.filledTonal(
              onPressed: onLogout,
              tooltip: 'Logout',
              icon: const Icon(Icons.logout),
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFEAF3FF),
                foregroundColor: const Color(0xFF0F5FB8),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class PendingPrBanner extends StatefulWidget {
  const PendingPrBanner({
    super.key,
    this.onViewAll,
    this.showApprovingManager = false,
  });
  final VoidCallback? onViewAll;
  final bool showApprovingManager;
  @override
  State<PendingPrBanner> createState() => _PendingPrBannerState();
}

class _PendingPrBannerState extends State<PendingPrBanner> {
  late var _requests = PurchaseRequisitionService.watchApprovals();
  int _index = 0;

  void _refresh() => setState(() {
    _requests = PurchaseRequisitionService.watchApprovals();
    _index = 0;
  });
  void _viewAll() {
    if (widget.onViewAll != null) {
      widget.onViewAll!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PurchaseApprovalInbox()),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _requests,
    builder: (context, snapshot) {
      final records =
          (snapshot.data?.docs ?? []).where((record) {
            final data = record.data();
            final approval = data['managerApproval'];
            final uid = FirebaseAuthService.currentFirebaseUser?.uid;
            final managerApproved =
                approval is Map && approval['status'] == 'approved';
            final director = data['directorApproval'];
            return data['status'] == 'Pending Approvals' &&
                ((data['approvalManagerId'] == uid && !managerApproved) ||
                    (data['approvalDirectorId'] == uid &&
                        managerApproved &&
                        !(director is Map &&
                            director['status'] == 'approved')));
          }).toList()..sort(
            (a, b) =>
                ((a.data()['sentForApprovalAt'] as Timestamp?)
                            ?.millisecondsSinceEpoch ??
                        0)
                    .compareTo(
                      (b.data()['sentForApprovalAt'] as Timestamp?)
                              ?.millisecondsSinceEpoch ??
                          0,
                    ),
          );
      final index = records.isEmpty ? 0 : _index.clamp(0, records.length - 1);
      final record = records.isEmpty ? null : records[index];
      final data = record?.data();
      final description = snapshot.hasError
          ? 'Could not load PR approvals. Try refreshing.'
          : !snapshot.hasData
          ? 'Loading PR approvals…'
          : record == null
          ? 'No PRs awaiting your approval.'
          : '${data?['title'] ?? ''}';
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E8),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFEAC878)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final details = Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEDC2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.request_quote_outlined,
                    color: Color(0xFFA66A00),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          Text(
                            data?['prNumber']?.toString() ?? 'PRs for Approval',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF172033),
                            ),
                          ),
                          if (records.isNotEmpty)
                            Text(
                              '${records.length} awaiting your approval',
                              style: const TextStyle(
                                color: Color(0xFF996000),
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF5B718C),
                          fontSize: 13,
                        ),
                      ),
                      if (data != null)
                        Text(
                          'Requested by ${data['requestedByName'] ?? ''}',
                          style: const TextStyle(
                            color: Color(0xFF5B718C),
                            fontSize: 12,
                          ),
                        ),
                      if (data != null && widget.showApprovingManager)
                        Text(
                          'Approving Manager: ${data['managerApproval'] is Map ? data['managerApproval']['name'] ?? data['approvalManagerName'] ?? '' : data['approvalManagerName'] ?? ''}',
                          style: const TextStyle(
                            color: Color(0xFF5B718C),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
            final actions = Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (records.length > 1)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: index > 0
                            ? () => setState(() => _index = index - 1)
                            : null,
                        tooltip: 'Previous PR',
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text('${index + 1}/${records.length}'),
                      IconButton(
                        onPressed: index < records.length - 1
                            ? () => setState(() => _index = index + 1)
                            : null,
                        tooltip: 'Next PR',
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                TextButton(onPressed: _viewAll, child: const Text('View All')),
                IconButton(
                  onPressed: _refresh,
                  tooltip: 'Refresh approvals',
                  icon: const Icon(Icons.refresh),
                ),
                if (record != null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD98A00),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PurchaseRequisitionPreview(
                          id: record.id,
                          initial: data,
                          managerReview: true,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: const Text('Review PR'),
                  ),
              ],
            );
            return constraints.maxWidth >= 950
                ? Row(
                    children: [
                      Expanded(child: details),
                      const SizedBox(width: 16),
                      actions,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      details,
                      const SizedBox(height: 10),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: actions,
                      ),
                    ],
                  );
          },
        ),
      );
    },
  );
}
