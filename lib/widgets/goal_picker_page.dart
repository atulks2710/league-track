
import 'package:flutter/material.dart';
import '../widgets/goal_picker_dialog.dart';

/// Push this page and it will automatically open the dialog and forward the result.
/// Returned type is Map<String, dynamic>? (nullable).
class GoalPickerPage extends StatefulWidget {
  final String tournId;
  final String teamId;

  const GoalPickerPage({
    Key? key,
    required this.tournId,
    required this.teamId,
  }) : super(key: key);

  @override
  _GoalPickerPageState createState() => _GoalPickerPageState();
}

class _GoalPickerPageState extends State<GoalPickerPage> {
  bool _dialogShown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_dialogShown) {
      _dialogShown = true;
      Future.microtask(() async {
        final Map<String, dynamic>? result = await showDialog<Map<String, dynamic>?>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => GoalPickerDialog(tournId: widget.tournId, teamId: widget.teamId),
        );
        if (!mounted) return;
        Navigator.of(context).pop(result); // forward the dialog result once
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Select scorer and assist')),
      body: const Center(child: SizedBox.shrink()),
    );
  }
}