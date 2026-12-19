import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'clients.dart';
import 'expenses.dart';
import 'inspections.dart';
import 'invoices.dart';
import 'parties.dart';
import 'products.dart';
import 'projects.dart';
import 'purchases.dart';
import 'quotations.dart';
import 'reports.dart';
import 'sell.dart';
import 'settings.dart';
import 'site_reports.dart';
import 'staff.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  (int, int, int, double)? _today;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await Db.today();
    if (mounted) setState(() => _today = t);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    // Settings may have changed the tiles; today's figures may have changed.
    if (mounted) setState(() {});
    _load();
  }

  Future<void> _newReport() async {
    final p = await pickProject(context);
    if (p == null || p.id == null || !mounted) return;
    await _open(SiteReportScreen(project: p));
  }

  Widget _stat(IconData icon, Color color, String label, String value, Widget screen) => Expanded(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _open(screen),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Column(children: [
                Icon(icon, color: color),
                const SizedBox(height: 4),
                FittedBox(
                  child: Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
                ),
                Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Each module gets its own colour so the grid is easy to scan.
    final tiles = <(IconData, Color, String, Widget)>[
      (Icons.apartment_rounded, const Color(0xFFE65100), 'projects', const ProjectsScreen()),
      (Icons.assignment_rounded, const Color(0xFF00897B), 'site_reports', const SiteReportsScreen()),
      (Icons.event_available_rounded, const Color(0xFF7B1FA2), 'schedule', const AppointmentsScreen()),
      (Icons.groups_rounded, const Color(0xFF0288D1), 'clients', const ClientsScreen()),
      (Icons.request_quote_rounded, const Color(0xFFD81B60), 'quotations', const QuotationsScreen()),
      (Icons.receipt_long_rounded, const Color(0xFF1565C0), 'sell', const SellScreen()),
      (Icons.science_rounded, const Color(0xFF6A1B9A), 'tests_inspections', const InspectionsScreen()),
      (Icons.description_rounded, const Color(0xFF5E35B1), 'invoices', const InvoicesScreen()),
      (Icons.inventory_2_rounded, const Color(0xFF6D4C41), 'products', const ProductsScreen()),
      (Icons.engineering_rounded, const Color(0xFF455A64), 'staff', const StaffScreen()),
      (Icons.handshake_rounded, const Color(0xFF2E7D32), 'subcontractors', const PartiesScreen(kind: 'B')),
      (Icons.local_shipping_rounded, const Color(0xFF8D6E63), 'suppliers', const PartiesScreen(kind: 'S')),
      (Icons.shopping_cart_checkout_rounded, const Color(0xFFEF6C00), 'purchases', const PurchasesScreen()),
      (Icons.account_balance_wallet_rounded, const Color(0xFFC62828), 'expenses', const ExpensesScreen()),
      (Icons.insights_rounded, const Color(0xFF1B5E20), 'reports', const ReportsScreen()),
      (Icons.tune_rounded, const Color(0xFF546E7A), 'settings', const SettingsScreen()),
    ];
    final t = _today;
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newReport,
        icon: const Icon(Icons.assignment_add),
        label: Text(tr('new_site_report')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            // Gradient header with the company's name and the date.
            Container(
              decoration: const BoxDecoration(
                gradient: blueGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 16, 16, 20),
              child: Row(children: [
                const IconBadge(Icons.foundation_rounded, Color(0xFFFFB74D), size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(app.storeName.isEmpty ? tr('app') : app.storeName,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: app.lang == 'ar' ? 24 : 20,
                            fontFamily: app.lang == 'ar' ? 'Lalezar' : null,
                            fontWeight: app.lang == 'ar' ? FontWeight.normal : FontWeight.bold)),
                    Text(app.date(DateTime.now()), style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
              ]),
            ),
            if (t != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                child: Row(children: [
                  _stat(Icons.apartment_rounded, const Color(0xFFE65100), tr('open_projects'), '${t.$1}',
                      const ProjectsScreen()),
                  _stat(Icons.event_rounded, const Color(0xFF7B1FA2), tr('today_bookings'), '${t.$2}',
                      const AppointmentsScreen()),
                  _stat(Icons.assignment_rounded, const Color(0xFF00897B), tr('today_reports'), '${t.$3}',
                      const SiteReportsScreen()),
                  _stat(Icons.payments_rounded, const Color(0xFF2E7D32), tr('today_revenue'), app.money(t.$4),
                      const InvoicesScreen()),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: GridView.count(
                crossAxisCount: width > 900 ? 6 : (width > 600 ? 5 : 3),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                children: [
                  for (final t in tiles)
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _open(t.$4),
                        // The icon grows with the tile, so wide Windows screens
                        // don't show a small icon in a big empty card.
                        child: LayoutBuilder(builder: (context, c) {
                          final side = c.biggest.shortestSide;
                          final icon = (side * 0.42).clamp(52.0, 96.0);
                          final font = (side * 0.085).clamp(14.0, 18.0);
                          return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            IconBadge(t.$1, t.$2, size: icon),
                            SizedBox(height: icon * 0.16),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(tr(t.$3),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: font)),
                            ),
                          ]);
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
