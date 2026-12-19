import 'package:flutter/material.dart';

import '../app_state.dart';
import '../construction.dart';
import '../db.dart';
import '../models.dart';
import '../sound.dart';
import '../widgets.dart';
import '../zatca/service.dart';
import 'invoices.dart';
import 'clients.dart';
import 'products.dart';
import 'projects.dart';
import 'scanner.dart';
import 'staff.dart';

class CartLine {
  final Product product;
  double qty;
  double price;

  /// Who does this item (optional): their commission is counted on it.
  Staff? staff;
  CartLine(this.product, {this.qty = 1, this.staff}) : price = product.price;
  double get total => qty * price;

  SaleItem toItem() => SaleItem(
        productId: product.id,
        name: product.name,
        qty: qty,
        price: price,
        cost: product.cost,
        staffId: staff?.id,
        commissionPct: staff?.commission ?? 0,
      );
}

class Cart extends ChangeNotifier {
  final lines = <CartLine>[];
  double discountValue = 0;
  bool discountPct = false;
  double servicePct = app.servicePct;
  Party? customer;

  /// The engineer billed; given to items as they are added (for commission).
  Staff? staff;

  /// The project this invoice bills.
  Project? project;

  /// Retention the client holds back, in percent of the total.
  double retentionPct = 0;

  /// Sets the client and their usual retention.
  Future<void> setCustomer(Party? p) async {
    customer = p;
    retentionPct = p?.retention ?? 0;
    if (project != null && p != null && project!.partyId != p.id) project = null;
    notifyListeners();
  }

  /// Sets the project, and its client when none is chosen yet.
  Future<void> setProject(Project? p) async {
    project = p;
    if (p?.partyId != null && customer?.id != p!.partyId) {
      await setCustomer(await Db.party(p.partyId!));
      project = p;
    }
    notifyListeners();
  }

  /// What the client holds back of the total until handover.
  double get retention => retentionOf(total, retentionPct);

  /// What the client pays now.
  double get dueNow => r2(total - retention);

  /// Sets the staff member for every item, and for items added later.
  void setStaff(Staff? st) {
    staff = st;
    for (final l in lines) {
      l.staff = st;
    }
    notifyListeners();
  }

  /// The discount as an amount, capped by the max-discount setting.
  double get discount {
    final a = discountPct ? subtotal * discountValue / 100 : discountValue;
    return r2(a.clamp(0, subtotal * app.maxDiscountPct / 100).toDouble());
  }

  /// Service charge: a percent of the invoice after discount.
  double get service => r2((subtotal - discount).clamp(0, double.infinity) * servicePct / 100);

  void add(Product p, [double qty = 1, bool scanned = false]) {
    if (scanned) {
      Sounds.scan();
    } else {
      Sounds.add();
    }
    // Lines typed in (no product) are never merged.
    final i = p.id == null ? -1 : lines.indexWhere((l) => l.product.id == p.id && l.staff?.id == staff?.id);
    if (i >= 0) {
      lines[i].qty += qty;
    } else {
      lines.add(CartLine(p, qty: qty, staff: staff));
    }
    notifyListeners();
  }

  void setQty(CartLine l, double q) {
    if (q <= 0) {
      lines.remove(l);
    } else {
      l.qty = q;
    }
    notifyListeners();
  }

  void clear() {
    lines.clear();
    discountValue = 0;
    discountPct = false;
    servicePct = app.servicePct;
    customer = null;
    staff = null;
    project = null;
    retentionPct = 0;
    notifyListeners();
  }

  void changed() => notifyListeners();

  double get count => lines.fold(0, (a, l) => a + l.qty);
  double get subtotal => r2(lines.fold(0.0, (a, l) => a + l.total));
  (double, double) get taxTotal => app.applyTax((subtotal - discount).clamp(0, double.infinity).toDouble() + service);
  double get tax => taxTotal.$1;
  double get total => taxTotal.$2;
}

class SellScreen extends StatefulWidget {
  const SellScreen({super.key, this.customer, this.staff, this.project, this.lines = const []});

  /// Filled in when the invoice starts from a client, a project or a quotation.
  final Party? customer;
  final Staff? staff;
  final Project? project;

  /// Lines to start with: a progress payment or a quotation's items.
  final List<(Product, double)> lines;

  @override
  State<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends State<SellScreen> {
  final cart = Cart();
  final _q = TextEditingController();
  List<Product> _items = [];
  List<String> _cats = [];
  String? _cat;

  @override
  void initState() {
    super.initState();
    _start();
    _load();
  }

  Future<void> _start() async {
    final c = widget.customer;
    await cart.setCustomer(c == null || c.id == null ? null : c);
    final pr = widget.project;
    if (pr != null && pr.id != null) await cart.setProject(pr);
    final eng = widget.staff ??
        (pr?.managerId != null ? await Db.staffMember(pr!.managerId) : null) ??
        await defaultEngineer();
    cart.setStaff(eng);
    for (final (p, q) in widget.lines) {
      cart.add(p, q);
    }
  }

  /// A line typed in: a progress payment, labour or anything not in the list.
  Future<void> _addLine() async {
    final name = TextEditingController();
    final price = TextEditingController();
    final qty = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('add_line')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true, decoration: InputDecoration(labelText: tr('description'))),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: NumField(controller: qty, label: tr('qty'))),
            const SizedBox(width: 8),
            Expanded(child: NumField(controller: price, label: tr('unit_price'))),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('ok'))),
        ],
      ),
    );
    final q = parseNum(qty.text) ?? 1;
    if (ok != true || name.text.trim().isEmpty || q <= 0) return;
    cart.add(Product(name: name.text.trim(), price: parseNum(price.text) ?? 0, trackStock: false), q);
  }

  Future<void> _load() async {
    final items = await Db.products(q: _q.text.trim(), category: _cat);
    final cats = await Db.categories();
    if (mounted) {
      setState(() {
        _items = items;
        _cats = cats;
      });
    }
  }

  Future<void> _byCode(String code) async {
    final p = await Db.productByBarcode(code.trim());
    if (!mounted) return;
    if (p == null) {
      toast(context, tr('not_found'));
    } else {
      cart.add(p, 1, true);
      _q.clear();
      _load();
    }
  }

  Future<void> _scan() async {
    final code = await scanBarcode(context);
    if (code != null) _byCode(code);
  }

  Future<void> _checkout() async {
    final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckoutScreen(cart: cart)));
    if (done == true) {
      cart.clear();
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width > 800;
    final grid = Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: TextField(
          controller: _q,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: tr('search_or_scan'),
            suffixIcon: hasCameraScan
                ? IconButton(icon: const Icon(Icons.qr_code_scanner_rounded), onPressed: _scan)
                : null,
          ),
          onChanged: (_) => _load(),
          // Hardware (USB/Bluetooth) scanners type the code and press Enter.
          onSubmitted: _byCode,
        ),
      ),
      if (_cats.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            for (final c in [null, ..._cats])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(c ?? tr('all')),
                  selected: _cat == c,
                  onSelected: (_) {
                    setState(() => _cat = c);
                    _load();
                  },
                ),
              ),
          ]),
        ),
      Expanded(
        child: _items.isEmpty
            ? Center(
                child: TextButton.icon(
                  icon: const Icon(Icons.add_rounded),
                  label: Text(tr('add_product')),
                  onPressed: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductForm()));
                    _load();
                  },
                ),
              )
            : GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160, childAspectRatio: 1.05, mainAxisSpacing: 6, crossAxisSpacing: 6),
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final p = _items[i];
                  final out = p.trackStock && p.stock <= 0;
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    color: out ? cs.errorContainer : null,
                    child: InkWell(
                      onTap: () => cart.add(p),
                      onLongPress: () => _askQty(p),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(
                            child: Center(
                              child: Text(p.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          ),
                          Text(app.money(p.price),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold)),
                          if (p.trackStock)
                            Text(app.number(p.stock),
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11, color: p.isLow ? Colors.orange.shade800 : cs.outline)),
                        ]),
                      ),
                    ),
                  );
                },
              ),
      ),
    ]);

    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('sell')),
        actions: [
          IconButton(tooltip: tr('add_line'), icon: const Icon(Icons.playlist_add_rounded), onPressed: _addLine),
        ],
      ),
      body: wide
          ? Row(children: [
              Expanded(flex: 3, child: grid),
              const VerticalDivider(width: 1),
              Expanded(flex: 2, child: CartPanel(cart: cart, onCheckout: _checkout)),
            ])
          : grid,
      bottomNavigationBar: wide
          ? null
          : ListenableBuilder(
              listenable: cart,
              builder: (context, _) => SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: FilledButton(
                    onPressed: cart.lines.isEmpty ? null : _checkout,
                    style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)),
                    child: Row(children: [
                      Badge(
                        label: Text(app.number(cart.count)),
                        isLabelVisible: cart.lines.isNotEmpty,
                        child: const Icon(Icons.shopping_cart_rounded),
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: Text(tr('checkout'))),
                      Text(app.money(cart.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ),
              ),
            ),
    );
  }

  Future<void> _askQty(Product p) async {
    final c = TextEditingController(text: '1');
    final q = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.name),
        content: NumField(controller: c, label: tr('qty'), autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, parseNum(c.text)), child: Text(tr('ok'))),
        ],
      ),
    );
    if (q != null && q > 0) cart.add(p, q);
  }
}

/// The cart lines with quantity steppers; used inline on tablets and in checkout.
class CartPanel extends StatelessWidget {
  const CartPanel({super.key, required this.cart, this.onCheckout});
  final Cart cart;
  final VoidCallback? onCheckout;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        if (cart.lines.isEmpty) {
          return Center(child: Text(tr('cart_empty'), style: TextStyle(color: Theme.of(context).colorScheme.outline)));
        }
        return Column(children: [
          if (app.multiEngineer)
            ListTile(
              dense: true,
              leading: const Icon(Icons.engineering_rounded),
              title: Text(tr('engineer')),
              subtitle: Text(cart.staff?.name ?? tr('no_engineer')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final st = await pickStaff(context);
                if (st != null) cart.setStaff(st.id == null ? null : st);
              },
            ),
          Expanded(
            child: ListView.separated(
              itemCount: cart.lines.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) => _LineTile(cart: cart, line: cart.lines[i]),
            ),
          ),
          if (onCheckout != null)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: FilledButton(
                  onPressed: onCheckout,
                  style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)),
                  child: Row(children: [
                    Expanded(child: Text(tr('checkout'))),
                    Text(app.money(cart.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ]),
                ),
              ),
            ),
        ]);
      },
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({required this.cart, required this.line});
  final Cart cart;
  final CartLine line;

  Future<void> _editPrice(BuildContext context) async {
    final c = TextEditingController(text: app.number(line.price));
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(line.product.name),
        content: NumField(controller: c, label: tr('price'), autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, parseNum(c.text)), child: Text(tr('ok'))),
        ],
      ),
    );
    if (v != null && v >= 0) {
      line.price = v;
      cart.changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      title: Text(line.product.name),
      subtitle: InkWell(
        onTap: () => _editPrice(context),
        child: Text('${app.money(line.price)}  ×  ${app.number(line.qty)}  =  ${app.money(line.total)}'
            '${line.staff == null ? '' : '  ·  ${line.staff!.name}'}'),
      ),
      // Tap the item to choose who does it.
      onTap: !app.multiEngineer
          ? null
          : () async {
              final st = await pickStaff(context);
              if (st == null) return;
              line.staff = st.id == null ? null : st;
              cart.changed();
            },
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(icon: const Icon(Icons.remove_circle_outline_rounded), onPressed: () => cart.setQty(line, line.qty - 1)),
        Text(app.number(line.qty), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        IconButton(icon: const Icon(Icons.add_circle_outline_rounded), onPressed: () => cart.setQty(line, line.qty + 1)),
      ]),
    );
  }
}

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.cart});
  final Cart cart;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  Cart get cart => widget.cart;
  final _discount = TextEditingController();
  final _paid = TextEditingController();
  final _note = TextEditingController();
  final _service = TextEditingController();
  String _method = 'cash';
  bool _saving = false;
  bool _pct = false;

  void _applyDiscount() {
    final v = parseNum(_discount.text) ?? 0;
    final amount = _pct ? cart.subtotal * v / 100 : v;
    if (amount > cart.subtotal * app.maxDiscountPct / 100 + 0.004) {
      toast(context, '${tr('max_discount')}: ${app.number(app.maxDiscountPct)}%');
    }
    cart.discountValue = v;
    cart.discountPct = _pct;
    cart.changed();
  }

  @override
  void initState() {
    super.initState();
    _discount.text = numText(cart.discountValue);
    _pct = cart.discountPct;
    _service.text = numText(cart.servicePct);
  }

  late final _retention = TextEditingController(text: numText(cart.retentionPct));

  double get _paidValue =>
      _method == 'credit' ? (parseNum(_paid.text) ?? 0) : (parseNum(_paid.text) ?? cart.dueNow);

  Future<void> _pickCustomer() async {
    final p = await pickClient(context, allowNone: true);
    if (p != null) {
      await cart.setCustomer(p.id == null ? null : p);
      _retention.text = numText(cart.retentionPct);
      setState(() {});
    }
  }

  Future<void> _pickProject() async {
    final p = await pickProject(context, partyId: cart.customer?.id, allowNone: true);
    if (p == null) return;
    await cart.setProject(p.id == null ? null : p);
    _retention.text = numText(cart.retentionPct);
    setState(() {});
  }

  Future<void> _finish() async {
    if (cart.lines.isEmpty || _saving) return;
    final paid = _paidValue;
    final share = cart.dueNow;
    if (paid < share - 0.004 && cart.customer == null) {
      toast(context, tr('credit_needs_customer'));
      return;
    }
    if (!app.allowNegativeStock) {
      for (final l in cart.lines) {
        if (l.product.trackStock && l.qty > l.product.stock) {
          toast(context, '${tr('stock_short')} ${l.product.name}');
          return;
        }
      }
    }
    setState(() => _saving = true);
    final total = cart.total;
    final sale = Sale(
      date: DateTime.now(),
      partyId: cart.customer?.id,
      subtotal: cart.subtotal,
      discount: cart.discount,
      service: cart.service,
      tax: cart.tax,
      total: total,
      // Change given back is not money received.
      paid: paid > share ? share : r2(paid),
      method: _method,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      items: [for (final l in cart.lines) l.toItem()],
      staffId: cart.staff?.id,
      projectId: cart.project?.id,
      retention: cart.retention,
    );
    final id = await Db.saveSale(sale);
    // Saudi Phase 2: sign now so the receipt carries the signed QR code.
    if (app.zatcaPhase2) {
      try {
        final saved = await Db.sale(id);
        if (saved != null) await Zatca.sign(saved);
      } catch (e) {
        if (mounted) toast(context, 'ZATCA: $e');
      }
    }
    if (!mounted) return;
    final change = paid > share ? paid - share : 0.0;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => InvoiceScreen(id: id, change: change, justSold: true)),
      result: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('checkout')),
        actions: [
          IconButton(
            tooltip: tr('clear_cart'),
            icon: const Icon(Icons.remove_shopping_cart_rounded),
            onPressed: () async {
              if (await confirm(context, tr('clear_cart'))) {
                cart.clear();
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          final change = _paidValue - cart.dueNow;
          return ListView(padding: const EdgeInsets.all(12), children: [
            Card(
              child: SizedBox(height: (cart.lines.length * 64.0).clamp(64, 320).toDouble(), child: CartPanel(cart: cart)),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.business_rounded),
              title: Text(cart.customer?.name ?? tr('choose_client')),
              subtitle: cart.customer == null
                  ? null
                  : Text([
                      clientLine(cart.customer!),
                      if (cart.customer!.balance.abs() > 0.004) '${tr('balance')}: ${app.money(cart.customer!.balance)}',
                    ].join('\n')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _pickCustomer,
            ),
            ListTile(
              leading: const Icon(Icons.apartment_rounded),
              title: Text(cart.project?.name ?? tr('no_project')),
              subtitle: Text(tr('project')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _pickProject,
            ),
            if (cart.customer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: NumField(
                  controller: _retention,
                  label: '${tr('retention_pct')} (${app.money(cart.retention)})',
                  onChanged: (v) {
                    cart.retentionPct = (parseNum(v) ?? 0).clamp(0, 100).toDouble();
                    cart.changed();
                  },
                ),
              ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: NumField(
                  controller: _discount,
                  label: '${tr('discount')}${_pct ? ' %' : ''}',
                  onChanged: (_) => _applyDiscount(),
                ),
              ),
              const SizedBox(width: 8),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(app.currency)),
                  const ButtonSegment(value: true, label: Text('%')),
                ],
                selected: {_pct},
                showSelectedIcon: false,
                onSelectionChanged: (s) {
                  setState(() => _pct = s.first);
                  _applyDiscount();
                },
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 96,
                child: NumField(
                  controller: _service,
                  label: '${tr('service')} %',
                  onChanged: (v) {
                    cart.servicePct = (parseNum(v) ?? 0).clamp(0, 100).toDouble();
                    cart.changed();
                  },
                ),
              ),
            ]),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                for (final m in ['cash', 'card', 'transfer', 'credit']) ButtonSegment(value: m, label: Text(tr(m))),
              ],
              selected: {_method},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                _method = s.first;
                if (_method == 'credit') _paid.text = '';
              }),
            ),
            const SizedBox(height: 12),
            NumField(
              controller: _paid,
              label: '${tr('paid')}${_method == 'credit' ? '' : ' (${app.money(cart.dueNow)})'}',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(controller: _note, decoration: InputDecoration(labelText: tr('note'))),
            const SizedBox(height: 12),
            Card(
              color: cs.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  KV(tr('subtotal'), app.money(cart.subtotal)),
                  if (cart.discount > 0) KV(tr('discount'), '- ${app.money(cart.discount)}'),
                  if (cart.service > 0)
                    KV('${tr('service')} ${app.number(cart.servicePct)}%', app.money(cart.service)),
                  if (app.taxMode != TaxMode.none)
                    KV('${tr('tax')} ${app.number(app.taxRate)}%', app.money(cart.tax)),
                  const Divider(),
                  KV(tr('total'), app.money(cart.total), bold: true),
                  if (cart.retention > 0) ...[
                    KV('${tr('retention')} ${app.number(cart.retentionPct)}%', '- ${app.money(cart.retention)}'),
                    KV(tr('due_now'), app.money(cart.dueNow), bold: true),
                  ],
                  if (change > 0.004) KV(tr('change'), app.money(change), bold: true, color: Colors.green.shade800),
                  if (change < -0.004) KV(tr('due'), app.money(-change), bold: true, color: cs.error),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: cart.lines.isEmpty || _saving ? null : _finish,
              style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text(tr('pay'), style: const TextStyle(fontSize: 18)),
            ),
          ]);
        },
      ),
    );
  }
}
