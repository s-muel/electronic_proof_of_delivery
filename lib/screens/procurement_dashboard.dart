import 'package:flutter/material.dart';
import '../models/app_user_model.dart';
import '../services/firebase_auth_service.dart';
import 'login_screen.dart';
import 'purchase_requisitions_screen.dart';
import 'procurement_work_area.dart';

class ProcurementDashboard extends StatefulWidget {
  const ProcurementDashboard({
    super.key,
    required this.user,
    required this.existingDashboard,
  });
  final AppUserModel user;
  final Widget existingDashboard;
  @override
  State<ProcurementDashboard> createState() => _ProcurementDashboardState();
}

class _ProcurementDashboardState extends State<ProcurementDashboard> {
  static const _blue = Color(0xFF0F5FB8);
  bool get _managerMode => const {
    'manager',
    'management',
    'manager_officer',
    'manager/officer',
  }.contains(widget.user.role.trim().toLowerCase());
  List<String> get _pages => ['Dashboard', 'PR Manager'];
  static const _icons = [Icons.dashboard_outlined, Icons.fact_check_outlined];
  final _scaffold = GlobalKey<ScaffoldState>();
  int _page = 0;
  String? _selectedStatus;
  final _workKey = GlobalKey<ProcurementWorkAreaState>();
  String? _workId;
  Map<String, dynamic>? _workData;

  Future<void> _select(int page) async {
    if (_workKey.currentState != null &&
        !await _workKey.currentState!.confirmLeave()) {
      return;
    }
    if (!mounted) return;
    _scaffold.currentState?.closeDrawer();
    setState(() {
      _page = page;
      _workId = null;
      _workData = null;
      if (page == 0) _selectedStatus = null;
    });
  }

  Future<void> _logout() async {
    if (_workKey.currentState != null &&
        !await _workKey.currentState!.confirmLeave()) {
      return;
    }
    await FirebaseAuthService.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Widget _sidebar() => Container(
    width: 240,
    decoration: const BoxDecoration(
      color: Color(0xFFEAF3FF),
      border: Border(right: BorderSide(color: Color(0xFFD6E4F5))),
    ),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: _blue,
                    child: Icon(
                      Icons.shopping_bag_outlined,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'BAJ ERP',
                          style: TextStyle(
                            color: Color(0xFF0A467F),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _managerMode
                              ? 'Procurement Manager Desk'
                              : 'Procurement Officer Desk',
                          style: TextStyle(
                            color: Color(0xFF5B718C),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                children: [
                  for (var index = 0; index < _pages.length; index++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        selected: _page == index,
                        selectedColor: _blue,
                        selectedTileColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: _page == index
                                ? const Color(0xFFD6E4F5)
                                : Colors.transparent,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                        leading: Icon(_icons[index], size: 21),
                        title: Text(
                          _pages[index],
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => _select(index),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Logged in as',
                    style: TextStyle(color: Color(0xFF5B718C), fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.user.fullName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      if (_workKey.currentState != null &&
                          !await _workKey.currentState!.confirmLeave()) {
                        return;
                      }
                      if (!mounted) return;
                      setState(() {
                        _workId = null;
                        _workData = null;
                      });
                      _scaffold.currentState?.closeDrawer();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => widget.existingDashboard,
                        ),
                      );
                    },
                    icon: const Icon(Icons.dashboard_outlined, size: 17),
                    label: const Text('E-POD Workspace'),
                  ),
                  TextButton.icon(
                    onPressed: _logout,
                    icon: const Icon(Icons.logout, size: 17),
                    label: const Text('Logout'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 900;
    return Scaffold(
      key: _scaffold,
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: wide
          ? null
          : AppBar(
              title: Text(_pages[_page]),
              backgroundColor: const Color(0xFFEAF3FF),
            ),
      drawer: wide ? null : Drawer(child: _sidebar()),
      body: Row(
        children: [
          if (wide) _sidebar(),
          Expanded(
            child: SafeArea(
              child: Column(
                children: [
                  if (_workId == null && _page == 0)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        wide ? 24 : 14,
                        16,
                        wide ? 24 : 14,
                        0,
                      ),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFD6E4F5)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.dashboard_outlined,
                              color: _blue,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _managerMode
                                        ? 'Procurement Manager Dashboard'
                                        : 'Procurement Officer Dashboard',
                                    style: TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF19283F),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Welcome, ${widget.user.fullName}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF5B718C),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: _workId != null
                        ? ProcurementWorkArea(
                            key: _workKey,
                            id: _workId!,
                            initial: _workData!,
                            user: widget.user,
                            onBack: () => setState(() {
                              _workId = null;
                              _workData = null;
                            }),
                          )
                        : PurchaseRequisitionsScreen(
                            key: ValueKey(_page),
                            procurementMode: true,
                            procurementManagerMode: _managerMode,
                            procurementManagerId: widget.user.userId,
                            summaryOnly: _page == 0,
                            initialStatus: _selectedStatus,
                            onOpenSummary: (status) async {
                              _selectedStatus = status;
                              await _select(1);
                            },
                            onOpenProcurement: (id, data) => setState(() {
                              _workId = id;
                              _workData = data;
                            }),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
