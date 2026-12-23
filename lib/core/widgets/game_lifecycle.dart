import 'package:flutter/material.dart';
import '../../services/ad_service.dart';
import '../../services/remote_config_service.dart';
import '../utils/dialog_helper.dart';
import 'gameplay_banner_space.dart';

/// Timers and physics need an explicit pause when the navigator is hidden.
/// Returning from maintenance leaves the player in control of Resume.
mixin GamePauseListener<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  void pauseForInterruption();

  bool get gameplayBlocked {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return RemoteConfigService.instance.state.value.blocksAccess ||
        (lifecycle != null &&
            lifecycle != AppLifecycleState.resumed &&
            !AdService.instance.isShowingFullScreenAd);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final config = RemoteConfigService.instance.state;
    config.addListener(_checkAccess);
    if (config.value.blocksAccess) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkAccess());
    }
  }

  void _checkAccess() {
    if (mounted && RemoteConfigService.instance.state.value.blocksAccess) {
      pauseForInterruption();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        !AdService.instance.isShowingFullScreenAd) {
      pauseForInterruption();
    }
  }

  @override
  void dispose() {
    RemoteConfigService.instance.state.removeListener(_checkAccess);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Keeps the board mounted while Android is inactive. Only Resume restarts play.
class GameLifecycle extends StatefulWidget {
  const GameLifecycle({
    super.key,
    required this.child,
    required this.onPause,
    required this.onResume,
    this.gameId,
    this.exitMessage,
  });
  final Widget child;
  final String? gameId;
  final String? exitMessage;
  final VoidCallback onPause, onResume;

  @override
  State<GameLifecycle> createState() => _GameLifecycleState();
}

class _GameLifecycleState extends State<GameLifecycle>
    with WidgetsBindingObserver, GamePauseListener {
  bool paused = false;
  bool confirming = false;

  @override
  void pauseForInterruption() {
    if (paused) return;
    widget.onPause();
    setState(() => paused = true);
  }

  Future<void> _exit() async {
    if (confirming) return;
    confirming = true;
    pauseForInterruption();
    final exit = await DialogHelper.showExitConfirmation(
      context,
      message: widget.exitMessage ?? 'Are you sure you want to exit? Your progress will be lost.',
    );
    if (!mounted) return;
    if (exit) Navigator.of(context).pop();
    confirming = false;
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
        if (paused)
          buildGameplayDialogBackdrop(
            dialogContext: context,
            gameId: widget.gameId,
            barrierDismissible: false,
            child: Center(
              child: FilledButton(
                onPressed: () {
                  widget.onResume();
                  setState(() => paused = false);
                },
                child: const Text('Resume'),
              ),
            ),
          ),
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
