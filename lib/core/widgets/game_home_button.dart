import 'package:flutter/material.dart';

import 'gameplay_banner_space.dart';

/// Close the result first. Only Home also closes the gameplay route, leaving
/// the original setup screen and its selected options on the navigator.
Future<bool> showGameResultDialog({
  required BuildContext context,
  required Widget Function(BuildContext, Widget homeButton) builder,
}) async {
  final gameRoute = ModalRoute.of(context);
  final home = await showGameplayDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => builder(
      dialog,
      GameHomeButton(onPressed: () => Navigator.of(dialog).pop(true)),
    ),
  );
  if (home != true) return false;
  if (context.mounted && gameRoute?.isCurrent == true) {
    Navigator.of(context).pop();
  }
  return true;
}

/// Result action for games that either pop back to setup or show it in place.
class GameHomeButton extends StatelessWidget {
  const GameHomeButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () {
        if (ModalRoute.of(context)?.isCurrent != true) return;
        final action = onPressed;
        if (action != null) {
          action();
        } else {
          Navigator.of(context).pop();
        }
      },
      icon: const Icon(Icons.home_outlined),
      label: const Text('Home'),
    );
  }
}
