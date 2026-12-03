import 'package:flutter/material.dart';
import '../../core/ui.dart';

class ProgressTimeline extends StatelessWidget {
  const ProgressTimeline({
    required this.steps,
    required this.current,
    this.terminal,
    this.terminalIcon = Icons.block,
    super.key,
  });

  final List<String> steps;
  final int current;
  final String? terminal;
  final IconData terminalIcon;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        for (final (index, label) in steps.indexed)
          ListTile(
            dense: true,
            leading: Icon(
              index < current
                  ? Icons.check_circle_outline
                  : index == current && terminal == null
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: index <= current
                  ? forest
                  : Theme.of(context).disabledColor,
            ),
            title: Text(label),
            trailing: Text(
              index < current
                  ? 'Concluída'
                  : index == current && terminal == null
                  ? 'Atual'
                  : 'Pendente',
            ),
          ),
        if (terminal case final label?)
          ListTile(
            dense: true,
            leading: Icon(terminalIcon),
            textColor: terminalIcon == Icons.check_circle_outline
                ? forest
                : Theme.of(context).colorScheme.error,
            title: Text(label),
          ),
      ],
    ),
  );
}
