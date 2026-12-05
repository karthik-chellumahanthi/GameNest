import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Reusable game card widget for the home screen
/// Displays game icon, title, and description
class GameCard extends StatelessWidget {
  final String title;
  final String description;
  final String emoji;
  final String? iconAsset;
  final VoidCallback onTap;

  const GameCard({
    super.key,
    required this.title,
    required this.description,
    required this.emoji,
    this.iconAsset,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.primaryColor.withValues(alpha: 0.1),
                AppTheme.accentColor.withValues(alpha: 0.1),
              ],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Game emoji/icon
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: iconAsset == null
                      ? Text(emoji, style: const TextStyle(fontSize: 48))
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            iconAsset!,
                            width: 64,
                            height: 64,
                            excludeFromSemantics: true,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              // Game title
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              // Game description
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Text(
                  description,
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
