import 'package:flutter/material.dart';
import '../../services/ad_service.dart';
import '../utils/dialog_helper.dart';

/// Keeps the board mounted while Android is inactive. Only Resume restarts play.
class GameLifecycle extends StatefulWidget {
  const GameLifecycle({
    super.key,
    required this.child,
    required this.onPause,
    required this.onResume,
  });
  final Widget child;
  final VoidCallback onPause, onResume;

  @override
  State<GameLifecycle> createState() => _GameLifecycleState();
}

class _GameLifecycleState extends State<GameLifecycle>
    with WidgetsBindingObserver {
  bool paused = false;
  bool confirming = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        !AdService.instance.isShowingFullScreenAd) {
      _pause();
    }
  }

  void _pause() {
    if (paused) return;
    widget.onPause();
    setState(() => paused = true);
  }

  Future<void> _exit() async {
    if (confirming) return;
    confirming = true;
    _pause();
    final exit = await DialogHelper.showExitConfirmation(context);
    if (!mounted) return;
    if (exit) Navigator.of(context).pop();
    confirming = false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = Stack(
      fit: StackFit.expand,
      children: [
        TickerMode(
          enabled: !paused,
          child: ExcludeSemantics(excluding: paused, child: widget.child),
        ),
        if (paused) ...[
          const ModalBarrier(dismissible: false, color: Colors.black54),
          Center(
            child: FilledButton(
              onPressed: () {
                widget.onResume();
                setState(() => paused = false);
              },
              child: const Text('Resume'),
            ),
          ),
        ],
      ],
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: content,
    );
  }
}
