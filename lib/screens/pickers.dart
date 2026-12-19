import 'package:flutter/material.dart';

import '../app_state.dart';
import '../construction.dart';
import '../db.dart';
import '../models.dart';

/// A dropdown to choose the engineer; shown only when the company has several.
class EngineerField extends StatefulWidget {
  const EngineerField({super.key, required this.value, required this.onChanged, this.allowNone = false});
  final int? value;
  final ValueChanged<Staff?> onChanged;
  final bool allowNone;

  @override
  State<EngineerField> createState() => _EngineerFieldState();
}

class _EngineerFieldState extends State<EngineerField> {
  List<Staff> _docs = [];

  @override
  void initState() {
    super.initState();
    Db.engineers().then((d) {
      if (!mounted) return;
      setState(() => _docs = d);
      // A new record gets an engineer straight away.
      if (widget.value == null && !widget.allowNone && d.isNotEmpty) {
        widget.onChanged(d.where((x) => x.id == app.engineerId).firstOrNull ?? d.first);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!app.multiEngineer) return const SizedBox.shrink();
    final known = _docs.any((d) => d.id == widget.value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<int?>(
        key: ValueKey('${_docs.length}-${widget.value}'),
        isExpanded: true,
        initialValue: known ? widget.value : null,
        decoration: InputDecoration(labelText: tr('engineer'), prefixIcon: const Icon(Icons.engineering_rounded)),
        items: [
          if (widget.allowNone || !known) DropdownMenuItem<int?>(value: null, child: Text(tr('no_engineer'))),
          for (final d in _docs)
            DropdownMenuItem<int?>(
                value: d.id, child: Text('${d.name}${(d.specialty ?? '').isEmpty ? '' : '  ·  ${d.specialty}'}')),
        ],
        onChanged: (v) => widget.onChanged(_docs.where((d) => d.id == v).firstOrNull),
      ),
    );
  }
}

/// The engineer for a new record when no one chooses: the company's engineer.
Future<Staff?> initialEngineer() => defaultEngineer();

/// A date field that opens a date picker; [onChanged] gets null when cleared.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
    this.icon = Icons.event_rounded,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? first, last;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final now = DateTime.now();
        final d = await showDatePicker(
          context: context,
          initialDate: value ?? now,
          firstDate: first ?? DateTime(1900),
          lastDate: last ?? DateTime(now.year + 5),
        );
        if (d != null) onChanged(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: value == null
              ? null
              : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => onChanged(null)),
        ),
        child: Text(value == null ? '' : app.date(value!)),
      ),
    );
  }
}
