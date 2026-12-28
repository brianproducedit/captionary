import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme/app_colors.dart';
import '../theme/app_gradients.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../core/constants/app_constants.dart';
import '../providers/url_open_provider.dart';
import '../widgets/ad_banner_widget.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/gradient_pill_button.dart';
import '../widgets/app_header.dart';
import '../widgets/url_fallback_dialog.dart';

class DonateScreen extends ConsumerWidget {
  const DonateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      appBar: const AppHeader(
        subtitle: 'Donate to Captionary',
        showBackButton: true,
        showDonatePill: false,
      ),
      body: ListView(
        padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 64.0 + 24.0,
          bottom: AppSpacing.bottomNavClearance,
          left: 16.0,
          right: 16.0,
        ),
        children: [
          _buildHeroSpotlight(context),
          const SizedBox(height: 32),
          _buildWebContributionCard(context, ref),
          const SizedBox(height: 32),
          Text(
            'Your Impact',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          _buildDirectImpactGrid(context),
          const SizedBox(height: 16),
          const AdBannerWidget(),
        ],
      ),
      bottomNavigationBar: const BottomNavBar(currentIndex: -1),
    );
  }

  Widget _buildHeroSpotlight(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: Container(
            decoration: const BoxDecoration(
              gradient: AppGradients.ambientBackgroundGlow,
            ),
          ),
        ),
        Column(
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(shape: BoxShape.circle),
              child: ClipOval(
                child: Image.asset(
                  'assets/images/captionary_logo.png',
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Icon(
                        Symbols.closed_caption,
                        size: 48,
                        color: AppColors.onPrimary,
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Support Captionary',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Keep Captionary free, offline and open source for creators everywhere.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
          ],
        ),
      ],
    );
  }

  Widget _buildWebContributionCard(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(20.0),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24.0),
        border: Border.all(color: AppColors.surfaceContainerHigh),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surfaceContainerLow,
            AppColors.primaryContainer.withValues(alpha: 0.1),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Donate Online',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'EcoCash, Paynow, cards or crypto via our web portal.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          GradientPillButton(
            label: 'Open Web Donation Portal',
            icon: Symbols.open_in_new,
            onTap: () async {
              final url = AppConstants.donateWebUrl;
              final uri = Uri.parse(url);
              try {
                final opened = await ref.read(urlOpenHandlerProvider)(uri);
                if (!opened && context.mounted) {
                  showDialog(
                    context: context,
                    builder: (context) => UrlFallbackDialog(url: url),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  showDialog(
                    context: context,
                    builder: (context) => UrlFallbackDialog(url: url),
                  );
                }
              }
            },
            isFullWidth: true,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Symbols.lock,
                size: 14,
                color: AppColors.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '${Uri.parse(AppConstants.donateWebUrl).host}${Uri.parse(AppConstants.donateWebUrl).path} • Opens in browser',
                  style: AppTypography.captionCode.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDirectImpactGrid(BuildContext context) {
    return Column(
      children: [
        _buildImpactCard(
          context: context,
          icon: Symbols.cloud_sync,
          iconColor: AppColors.primary,
          title: 'Model Hosting',
          description:
              'Covers bandwidth for free offline language model downloads.',
        ),
        const SizedBox(height: 12),
        _buildImpactCard(
          context: context,
          icon: Symbols.tune,
          iconColor: AppColors.secondary,
          title: 'Dialect Support',
          description: 'Supports improving accuracy for African and low-resource languages.',
        ),
        const SizedBox(height: 12),
        _buildImpactCard(
          context: context,
          icon: Symbols.lock_open_right,
          iconColor: AppColors.tertiary,
          title: 'Open Source (AGPL-3.0)',
          description: 'Keeps core captioning free without subscriptions.',
        ),
      ],
    );
  }

  Widget _buildImpactCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
  }) {
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16.0),
        border: Border.all(color: AppColors.surfaceContainerHigh),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12.0),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12.0),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
