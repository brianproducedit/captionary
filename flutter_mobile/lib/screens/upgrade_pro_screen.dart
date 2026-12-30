import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../core/constants/app_constants.dart';
import '../providers/subscription_provider.dart';
import '../providers/url_open_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_gradients.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/ad_banner_widget.dart';
import '../widgets/app_header.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/ghost_pill_button.dart';
import '../widgets/gradient_pill_button.dart';

class UpgradeProScreen extends ConsumerStatefulWidget {
  const UpgradeProScreen({
    super.key,
    this.initialSyncCode,
    this.isPlayDistributionOverride,
  });

  final String? initialSyncCode;
  final bool? isPlayDistributionOverride;

  @override
  ConsumerState<UpgradeProScreen> createState() => _UpgradeProScreenState();
}

class _UpgradeProScreenState extends ConsumerState<UpgradeProScreen> {
  late final TextEditingController _syncCodeController;
  bool _isActivating = false;
  bool _isRestoring = false;
  bool _isRecovering = false;

  bool get _isPlayChannel =>
      widget.isPlayDistributionOverride ?? AppConstants.isPlayDistribution;

  @override
  void initState() {
    super.initState();
    _syncCodeController = TextEditingController(
      text: widget.initialSyncCode?.trim().toUpperCase() ?? '',
    );
  }

  @override
  void dispose() {
    _syncCodeController.dispose();
    super.dispose();
  }

  Future<void> _openWebCheckout(String tier, String deviceId) async {
    if (deviceId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Device ID is unavailable. Use a Recovery Key after purchase, or reinstall with the same signing key.',
          ),
        ),
      );
      return;
    }
    final uri = Uri.parse(AppConstants.upgradeWebUrl).replace(
      queryParameters: {
        'tier': tier,
        'deviceId': deviceId,
      },
    );
    debugPrint('[UpgradePro] Opening checkout: $uri');
    final opened = await ref.read(urlOpenHandlerProvider)(uri);
    debugPrint('[UpgradePro] Checkout launch result: $opened');
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open upgrade portal in browser.'),
        ),
      );
    } else if (opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Checkout opened in your browser. After paying, return here and enter the Sync Code if the app does not open automatically.',
          ),
        ),
      );
    }
  }

  Future<void> _activateSyncCode([String? overrideCode]) async {
    final code = (overrideCode ?? _syncCodeController.text).trim();
    if (code.isEmpty || _isActivating) return;

    setState(() => _isActivating = true);
    try {
      final result = await ref
          .read(subscriptionProvider.notifier)
          .activateSyncCode(code);
      if (!mounted) return;
      _syncCodeController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${result.tier.displayName} activated on this device!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isActivating = false);
    }
  }

  Future<void> _restorePurchase() async {
    if (_isRestoring) return;
    setState(() => _isRestoring = true);
    try {
      final restored = await ref
          .read(subscriptionProvider.notifier)
          .restoreFromServer();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            restored
                ? 'Active Pro entitlement restored for this device.'
                : 'No active Pro purchase found for this Device ID.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  Future<void> _showRecoveryDialog() async {
    var draft = '';
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainerLow,
        title: const Text(
          'Recover Lost Device License',
          style: TextStyle(color: AppColors.allWhite),
        ),
        content: TextFormField(
          onChanged: (value) => draft = value,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: AppColors.allWhite),
          decoration: const InputDecoration(
            hintText: 'CAP-REC-XXXX-XXXX-XXXX-XXXX',
            hintStyle: TextStyle(color: AppColors.onSurfaceVariant),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(draft),
            child: const Text(
              'Recover',
              style: TextStyle(color: AppColors.primary),
            ),
          ),
        ],
      ),
    );
    if (submitted == null || submitted.trim().isEmpty || _isRecovering) return;

    setState(() => _isRecovering = true);
    try {
      final result = await ref
          .read(subscriptionProvider.notifier)
          .recoverLicense(submitted.trim());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surfaceContainerLow,
          title: Text(
            '${result.tier.displayName} Transferred',
            style: const TextStyle(color: AppColors.allWhite),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Save your new replacement Recovery Key. The previous key is now invalid:',
                style: TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                result.newRecoveryKey,
                style: AppTypography.captionCode.copyWith(
                  color: AppColors.tertiary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: result.newRecoveryKey));
                Navigator.of(ctx).pop();
              },
              child: const Text(
                'Copy & Close',
                style: TextStyle(color: AppColors.primary),
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _isRecovering = false);
    }
  }

  Future<void> _showSyncCodeDialog() async {
    var draft = _syncCodeController.text;
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainerLow,
        title: const Text(
          'Enter Sync Code',
          style: TextStyle(color: AppColors.allWhite),
        ),
        content: TextFormField(
          initialValue: draft,
          onChanged: (value) => draft = value,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: AppColors.allWhite),
          decoration: const InputDecoration(
            hintText: 'CAP-XXXX-XXXX',
            hintStyle: TextStyle(color: AppColors.onSurfaceVariant),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(draft),
            child: const Text(
              'Activate',
              style: TextStyle(color: AppColors.primary),
            ),
          ),
        ],
      ),
    );
    if (submitted != null && submitted.trim().isNotEmpty) {
      await _activateSyncCode(submitted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = ref.watch(subscriptionProvider);

    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      appBar: const AppHeader(subtitle: 'Captionary Pro'),
      body: ListView(
        padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 64.0 + 20.0,
          bottom: AppSpacing.bottomNavClearance,
          left: 16.0,
          right: 16.0,
        ),
        children: [
          _buildHeroSpotlight(context, sub),
          const SizedBox(height: 28),

          // Tiers Header
          Text(
            'Choose Your Plan',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.allWhite,
            ),
          ),
          const SizedBox(height: 14),

          // 1. 365-Day Cloud Pro (Best Value)
          _buildPass365dCard(context, sub),
          const SizedBox(height: 16),

          // 2. 30-Day Creator Pass (Most Popular)
          _buildPass30dCard(context, sub),
          const SizedBox(height: 16),

          // 3. 24-Hour Pass (Quick Project)
          _buildPass24hCard(context, sub),
          const SizedBox(height: 16),

          // 4. Free Beta (Active Baseline)
          _buildFreeCard(context, sub),
          const SizedBox(height: 32),

          // Sync Code & Google Play Architecture Card
          _buildSyncCodeArchitectureCard(context, sub),
          const SizedBox(height: 24),

          // Restore Purchases Button
          _buildRestorePurchasesButton(context),
          const SizedBox(height: 24),

          const AdBannerWidget(),
        ],
      ),
      bottomNavigationBar: const BottomNavBar(currentIndex: 3),
    );
  }

  Widget _buildHeroSpotlight(BuildContext context, SubscriptionState sub) {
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
              padding: const EdgeInsets.symmetric(
                horizontal: 14.0,
                vertical: 6.0,
              ),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: AppColors.surfaceContainerHigh),
                boxShadow: const [AppShadows.tertiaryGlow],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: sub.isPro ? AppColors.tertiary : AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    sub.isPro ? 'CREATOR PRO ACTIVE' : 'FREE BETA TIER ACTIVE',
                    style: AppTypography.labelMd.copyWith(
                      color: AppColors.allWhite,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Supercharge Your Videos',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.allWhite,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'One-time payment. No subscriptions.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.onSurfaceVariant, height: 1.4),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPass365dCard(BuildContext context, SubscriptionState sub) {
    final isCurrent =
        (sub.tier == SubscriptionTier.pass365d ||
            sub.tier == SubscriptionTier.creatorPro) &&
        sub.isPro;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22.0),
        border: Border.all(
          color: const Color(0xFFFFD54F), // Gold accent
          width: 2.0,
        ),
        boxShadow: const [AppShadows.glowSupport],
      ),
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10.0,
                  vertical: 4.0,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFD54F), Color(0xFFFF8F00)],
                  ),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  '365 DAYS • BEST VALUE',
                  style: AppTypography.labelMd.copyWith(
                    color: Colors.black,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Text(
                '\$19.99',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFFFD54F),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '365-Day Cloud Pro',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.allWhite,
            ),
          ),
          Text(
            'Manual renewal • 10 hrs/mo Cloud AI (60 min/day burst)',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          const Divider(color: AppColors.surfaceContainerHigh),
          const SizedBox(height: 12),
          _buildCheckFeature('600 min/month Cloud AI Whisper Large v3 Turbo'),
          _buildCheckFeature(
            'Watermark-free 1080p by default; up to 4K when the source permits',
          ),
          _buildCheckFeature('Custom font imports (.ttf / .otf)'),
          _buildCheckFeature('EcoCash, InnBucks & card support'),
          const SizedBox(height: 20),
          GradientPillButton(
            label: isCurrent
                ? 'Active Plan'
                : _isPlayChannel
                ? 'Activate with Sync Code'
                : 'Unlock 365-Day Cloud Pro',
            icon: Symbols.diamond,
            onTap: isCurrent
                ? () {}
                : _isPlayChannel
                ? _showSyncCodeDialog
                : () => _openWebCheckout('pass365d', sub.deviceId),
            isFullWidth: true,
          ),
        ],
      ),
    );
  }

  Widget _buildPass30dCard(BuildContext context, SubscriptionState sub) {
    final isCurrent = sub.tier == SubscriptionTier.pass30d && sub.isPro;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(color: AppColors.tertiary, width: 1.4),
      ),
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10.0,
                  vertical: 4.0,
                ),
                decoration: BoxDecoration(
                  color: AppColors.tertiary.withAlpha(45),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  '30-DAY PASS • POPULAR',
                  style: AppTypography.labelMd.copyWith(
                    color: AppColors.tertiary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '\$3.99',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: AppColors.tertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '30-Day Creator Pass',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.allWhite,
            ),
          ),
          Text(
            '30 days • 300 min (5 hrs) Cloud AI · 45 min/day burst',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          const Divider(color: AppColors.surfaceContainerHigh),
          const SizedBox(height: 12),
          _buildCheckFeature('300 min Cloud AI Whisper Large v3 Turbo'),
          _buildCheckFeature(
            'Watermark-free 1080p by default; up to 4K when the source permits',
          ),
          _buildCheckFeature('Recovery Key for phone swaps'),
          const SizedBox(height: 20),
          GhostPillButton(
            label: isCurrent
                ? '30-Day Pass Active'
                : _isPlayChannel
                ? 'Activate 30-Day Pass'
                : 'Get 30-Day Pass',
            icon: Symbols.calendar_month,
            onTap: isCurrent
                ? () {}
                : _isPlayChannel
                ? _showSyncCodeDialog
                : () => _openWebCheckout('pass30d', sub.deviceId),
            isFullWidth: true,
          ),
        ],
      ),
    );
  }

  Widget _buildPass24hCard(BuildContext context, SubscriptionState sub) {
    final isCurrent = sub.tier == SubscriptionTier.pass24h && sub.isPro;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(color: AppColors.primary, width: 1.2),
      ),
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10.0,
                  vertical: 4.0,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer.withAlpha(60),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  '24-HOUR PASS',
                  style: AppTypography.labelMd.copyWith(
                    color: AppColors.primary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '\$0.99',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '24-Hour Pass',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.allWhite,
            ),
          ),
          Text(
            '24 hours · watermark-free 1080p by default · up to 4K if source permits',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          const Divider(color: AppColors.surfaceContainerHigh),
          const SizedBox(height: 12),
          _buildCheckFeature('No watermark for 24 hours'),
          _buildCheckFeature(
            'Watermark-free 1080p by default; up to 4K when the source permits',
          ),
          _buildCheckFeature('Mobile money activation'),
          const SizedBox(height: 20),
          GhostPillButton(
            label: isCurrent
                ? 'Pass Active'
                : _isPlayChannel
                ? 'Activate Pass with Sync Code'
                : 'Get 24-Hour Pass',
            icon: Symbols.timer,
            onTap: isCurrent
                ? () {}
                : _isPlayChannel
                ? _showSyncCodeDialog
                : () => _openWebCheckout('pass24h', sub.deviceId),
            isFullWidth: true,
          ),
        ],
      ),
    );
  }

  Widget _buildFreeCard(BuildContext context, SubscriptionState sub) {
    final isCurrent = sub.tier == SubscriptionTier.free;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(
          color: isCurrent
              ? AppColors.secondary
              : AppColors.surfaceContainerHigh,
        ),
      ),
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10.0,
                  vertical: 4.0,
                ),
                decoration: BoxDecoration(
                  color: AppColors.secondaryContainer.withAlpha(60),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  'CURRENT PLAN',
                  style: AppTypography.labelMd.copyWith(
                    color: AppColors.secondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '\$0',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Free Beta',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.allWhite,
            ),
          ),
          Text(
            'On-device captions with watermark',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          const Divider(color: AppColors.surfaceContainerHigh),
          const SizedBox(height: 12),
          _buildCheckFeature('Unlimited offline captions'),
          _buildCheckFeature('720p HD export'),
          _buildCheckFeature('Includes Captionary watermark'),
          _buildCheckFeature('99+ offline languages'),
        ],
      ),
    );
  }

  Widget _buildSyncCodeArchitectureCard(
    BuildContext context,
    SubscriptionState sub,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(20.0),
        border: Border.all(color: AppColors.surfaceContainerHigh),
      ),
      padding: const EdgeInsets.all(18.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Symbols.verified_user,
                color: AppColors.tertiary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Device ID',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.allWhite,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Used to link purchases to this device without an account.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14.0,
              vertical: 10.0,
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12.0),
              border: Border.all(color: AppColors.surfaceContainerHighest),
            ),
            child: Row(
              children: [
                const Icon(
                  Symbols.fingerprint,
                  size: 18,
                  color: AppColors.tertiary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    sub.deviceId.isNotEmpty
                        ? sub.deviceId
                        : 'Generating device id...',
                    style: AppTypography.captionCode.copyWith(
                      color: AppColors.allWhite,
                      fontSize: 11,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Symbols.content_copy, size: 16),
                  color: AppColors.tertiary,
                  onPressed: sub.deviceId.isNotEmpty
                      ? () {
                          Clipboard.setData(ClipboardData(text: sub.deviceId));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Device ID copied to clipboard'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        }
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Have a Sync Code?',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.allWhite,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _syncCodeController,
                  textCapitalization: TextCapitalization.characters,
                  style: AppTypography.captionCode.copyWith(
                    color: AppColors.allWhite,
                    fontSize: 13,
                  ),
                  decoration: InputDecoration(
                    hintText: 'CAP-XXXX-XXXX',
                    hintStyle: const TextStyle(
                      color: AppColors.onSurfaceVariant,
                    ),
                    filled: true,
                    fillColor: AppColors.surfaceContainerLow,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.surfaceContainerHighest,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: _isActivating ? null : () => _activateSyncCode(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryContainer,
                  foregroundColor: AppColors.onPrimaryContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(_isActivating ? '...' : 'Activate'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRestorePurchasesButton(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      children: [
        TextButton.icon(
          icon: const Icon(
            Symbols.restore,
            size: 16,
            color: AppColors.onSurfaceVariant,
          ),
          label: Text(
            _isRestoring ? 'Checking server...' : 'Restore Purchase',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.onSurfaceVariant,
              decoration: TextDecoration.underline,
            ),
          ),
          onPressed: _isRestoring ? null : _restorePurchase,
        ),
        TextButton.icon(
          icon: const Icon(
            Symbols.key,
            size: 16,
            color: AppColors.onSurfaceVariant,
          ),
          label: Text(
            _isRecovering ? 'Recovering...' : 'Recover Lost Device License',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.onSurfaceVariant,
              decoration: TextDecoration.underline,
            ),
          ),
          onPressed: _isRecovering ? null : _showRecoveryDialog,
        ),
      ],
    );
  }

  Widget _buildCheckFeature(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Symbols.check_circle, size: 16, color: AppColors.tertiary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.allWhite,
                fontSize: 13,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
