import 'dart:async';

import 'package:flutter/material.dart';

import '../services/announcements_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(AnnouncementsService.instance.initialize());
  }

  @override
  Widget build(BuildContext context) {
    final service = AnnouncementsService.instance;
    return ValueListenableBuilder<AnnouncementsSnapshot>(
      valueListenable: service.state,
      builder: (context, snapshot, _) {
        final hasUnread = snapshot.unreadCount > 0;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Notifications'),
            actions: [
              TextButton(
                onPressed: hasUnread ? () => service.markAllRead() : null,
                child: Text(
                  'Mark all read',
                  style: TextStyle(
                    color: hasUnread ? Colors.white : Colors.white54,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: service.refresh,
            child: _buildBody(context, service, snapshot),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AnnouncementsService service,
    AnnouncementsSnapshot snapshot,
  ) {
    final colors = Theme.of(context).colorScheme;

    if (snapshot.loading && snapshot.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (snapshot.errorMessage != null && snapshot.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 80),
          Icon(Icons.cloud_off_rounded, size: 52, color: colors.outline),
          const SizedBox(height: 12),
          Text(
            snapshot.errorMessage!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.tonalIcon(
              onPressed: service.refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ),
        ],
      );
    }

    if (snapshot.items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 90),
          Icon(
            Icons.notifications_none_rounded,
            size: 56,
            color: colors.outline,
          ),
          const SizedBox(height: 12),
          Text(
            'No notifications yet',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'News, events, and GameNest updates will appear here.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(14),
      itemCount: snapshot.items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = snapshot.items[index];
        final isUnread = !snapshot.readIds.contains(item.id);
        return _AnnouncementCard(
          item: item,
          isUnread: isUnread,
          onTap: () {
            unawaited(service.markRead(item.id));
            if (item.route != null) {
              service.openAnnouncementRoute(context, item);
            }
          },
          onActionTap: item.route == null
              ? null
              : () {
                  unawaited(service.markRead(item.id));
                  service.openAnnouncementRoute(context, item);
                },
        );
      },
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.item,
    required this.isUnread,
    required this.onTap,
    this.onActionTap,
  });

  final AppAnnouncement item;
  final bool isUnread;
  final VoidCallback onTap;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: isUnread ? 2 : 0.5,
      color: isUnread
          ? colors.primaryContainer.withValues(alpha: 0.35)
          : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isUnread ? colors.primary.withValues(alpha: 0.45) : colors.outlineVariant,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isUnread)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, right: 8),
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      item.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: isUnread ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatTimestamp(item.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                item.body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (onActionTap != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: onActionTap,
                    child: Text(item.actionLabel ?? 'Open'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _formatTimestamp(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }
}

