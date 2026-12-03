import 'package:flutter/material.dart';
import '../models/delivery.dart';

IconData transportIcon(TransportMode mode) => switch (mode) {
  TransportMode.rodoviario => Icons.local_shipping_outlined,
  TransportMode.aereo => Icons.flight,
  TransportMode.maritimo => Icons.directions_boat_outlined,
  TransportMode.ferroviario => Icons.train_outlined,
  TransportMode.pomboCorreio => Icons.flutter_dash,
};

Future<DateTime?> selectFutureDate(
  BuildContext context, {
  DateTime? initial,
}) async {
  final now = DateTime.now();
  final day = await showDatePicker(
    context: context,
    initialDate: initial != null && initial.isAfter(now) ? initial : now,
    firstDate: DateUtils.dateOnly(now),
    lastDate: DateTime(now.year + 5),
  );
  if (!context.mounted || day == null) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(
      initial ?? now.add(const Duration(hours: 1)),
    ),
  );
  return time == null
      ? null
      : DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

class TransportPicker extends StatelessWidget {
  const TransportPicker(this.value, this.onChanged, {super.key});
  final TransportMode value;
  final ValueChanged<TransportMode?>? onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<TransportMode>(
    initialValue: value,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Modalidade'),
    items: [
      for (final mode in TransportMode.values)
        DropdownMenuItem(value: mode, child: Text(mode.label)),
    ],
    onChanged: onChanged,
  );
}
