import 'dart:ui';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme/app_colors.dart';
import '../providers/subscription_provider.dart';
// import '../theme/app_gradients.dart';
import 'donate_pill.dart';

class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String subtitle;
  final List<Widget>? actions;
  final bool showBackButton;
  final bool showDonatePill;

  const AppHeader({
    super.key,
    this.title = 'Captionary',
    required this.subtitle,
    this.actions,
    this.showBackButton = false,
    this.showDonatePill = true,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12.0, sigmaY: 12.0),
        child: Container(
          height: preferredSize.height,
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top,
            left: 16.0,
            right: 16.0,
          ),
          decoration: const BoxDecoration(
            color: Color(0xD9131313), // AppColors.surface at ~85% opacity
            border: Border(
              bottom: BorderSide(
                color: AppColors.surfaceContainerHigh,
                width: 1,
              ),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Back Button or Settings Avatar
              if (showBackButton)
                IconButton(
                  icon: const Icon(
                    Symbols.arrow_back_ios_new,
                    size: 20,
                    color: AppColors.allWhite,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => Navigator.of(context).maybePop(),
                )
              else
                GestureDetector(
                  onTap: () => context.push('/settings'),
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    child: const Icon(
                      Symbols.settings,
                      size: 30,
                      color: AppColors.allWhite,
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              // Title and Subtitle
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const ActivePassBadge(),
                  ],
                ),
              ),
              // Custom Actions
              if (actions != null) ...?actions,
              if (actions != null) const SizedBox(width: 12),
              // Donate Pill
              if (showDonatePill)
                DonatePill(onTap: () => context.push('/donate')),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(64.0 + 40.0); // 64 + top padding approx
}

class ActivePassBadge extends ConsumerStatefulWidget {
  const ActivePassBadge({super.key});

  @override
  ConsumerState<ActivePassBadge> createState() => _ActivePassBadgeState();
}

class _ActivePassBadgeState extends ConsumerState<ActivePassBadge> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subscription = ref.watch(subscriptionProvider);
    if (!subscription.isPro) return const SizedBox.shrink();

    final expiry = subscription.passExpiresAt;
    final remaining = expiry?.difference(_now);
    final remainingLabel = remaining == null
        ? 'Pro active'
        : remaining.inDays > 0
        ? '${remaining.inDays}d ${remaining.inHours % 24}h left'
        : remaining.inHours > 0
        ? '${remaining.inHours}h ${remaining.inMinutes % 60}m left'
        : '${remaining.inMinutes.clamp(1, 59)}m left';

    return Container(
      margin: const EdgeInsets.only(top: 3),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.tertiary.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'PRO ACTIVE · $remainingLabel',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AppColors.tertiary,
          fontWeight: FontWeight.w700,
          fontSize: 9,
        ),
      ),
    );
  }
}
