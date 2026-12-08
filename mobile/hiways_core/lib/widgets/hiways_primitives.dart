import 'package:flutter/material.dart';

import '../theme/hiways_theme.dart';

/// Tactile primary CTA button with 0.97 press scale, >=48dp touch target, and loading spinner.
class HiwaysPrimaryButton extends StatefulWidget {
  const HiwaysPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.backgroundColor,
    this.foregroundColor,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final bool expanded;

  @override
  State<HiwaysPrimaryButton> createState() => _HiwaysPrimaryButtonState();
}

class _HiwaysPrimaryButtonState extends State<HiwaysPrimaryButton> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next) return;
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null || widget.loading;
    final button = AnimatedScale(
      scale: _pressed && !disabled ? 0.97 : 1.0,
      duration: HiwaysMotion.effective(context, HiwaysMotion.micro),
      curve: HiwaysMotion.easeOut,
      child: GestureDetector(
        onTapDown: disabled ? null : (_) => _setPressed(true),
        onTapCancel: () => _setPressed(false),
        onTapUp: (_) => _setPressed(false),
        child: FilledButton(
          onPressed: disabled
              ? null
              : () {
                  HiwaysMotion.tapSelection();
                  widget.onPressed?.call();
                },
          style: FilledButton.styleFrom(
            backgroundColor: widget.backgroundColor ?? HiwaysColors.moss900,
            foregroundColor: widget.foregroundColor ?? HiwaysColors.white,
            minimumSize: Size(widget.expanded ? double.infinity : 48, 50),
          ),
          child: widget.loading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: HiwaysColors.white,
                  ),
                )
              : Row(
                  mainAxisSize:
                      widget.expanded ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, size: 19),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
    return button;
  }
}

/// Editorial moss-bordered card with consistent padding.
class HiwaysCard extends StatelessWidget {
  const HiwaysCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = HiwaysColors.white,
    this.borderColor = HiwaysColors.moss200,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(
              onTap: () {
                HiwaysMotion.tapSelection();
                onTap!();
              },
              child: content,
            ),
    );
  }
}

enum HiwaysBadgeTone { neutral, moss, sand, clay }

/// Compact status/advisory pill with semantic moss/sand/clay tones.
class HiwaysBadge extends StatelessWidget {
  const HiwaysBadge({
    super.key,
    required this.label,
    this.tone = HiwaysBadgeTone.moss,
    this.icon,
  });

  final String label;
  final HiwaysBadgeTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      HiwaysBadgeTone.moss => (
          HiwaysColors.moss100,
          HiwaysColors.moss900,
          HiwaysColors.moss200,
        ),
      HiwaysBadgeTone.sand => (
          HiwaysColors.sand100,
          const Color(0xFF6B5B23),
          const Color(0xFFE6D9AE),
        ),
      HiwaysBadgeTone.clay => (
          HiwaysColors.clay100,
          HiwaysColors.clay500,
          const Color(0xFFF1C9BF),
        ),
      HiwaysBadgeTone.neutral => (
          HiwaysColors.moss50,
          HiwaysColors.moss700,
          HiwaysColors.moss200,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// RepaintBoundary-isolated smooth shimmer skeleton for zero-jank loading states.
class HiwaysShimmerBox extends StatefulWidget {
  const HiwaysShimmerBox({
    super.key,
    this.height = 18,
    this.width = double.infinity,
    this.radius = 12,
  });

  final double height;
  final double width;
  final double radius;

  @override
  State<HiwaysShimmerBox> createState() => _HiwaysShimmerBoxState();
}

class _HiwaysShimmerBoxState extends State<HiwaysShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (HiwaysMotion.reduceMotion(context)) {
      return Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: HiwaysColors.moss100,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      );
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          final color = Color.lerp(
            HiwaysColors.moss100,
            HiwaysColors.moss200,
            _controller.value,
          );
          return Container(
            height: widget.height,
            width: widget.width,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(widget.radius),
            ),
          );
        },
      ),
    );
  }
}

/// Layout-matched shimmer list placeholder (zero layout shift).
class HiwaysListSkeleton extends StatelessWidget {
  const HiwaysListSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: itemCount,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, __) => const HiwaysCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                HiwaysShimmerBox(height: 16, width: 120),
                Spacer(),
                HiwaysShimmerBox(height: 22, width: 74, radius: 99),
              ],
            ),
            SizedBox(height: 12),
            HiwaysShimmerBox(height: 14, width: 220),
            SizedBox(height: 8),
            HiwaysShimmerBox(height: 14, width: 170),
          ],
        ),
      ),
    );
  }
}

/// Standardized empty state with icon, explanation, and optional CTA.
class HiwaysEmptyState extends StatelessWidget {
  const HiwaysEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 64,
              width: 64,
              decoration: BoxDecoration(
                color: HiwaysColors.moss100,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, size: 30, color: HiwaysColors.moss700),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              HiwaysPrimaryButton(
                label: actionLabel!,
                onPressed: onAction,
                expanded: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Standardized error state with human-readable message and retry button.
class HiwaysErrorState extends StatelessWidget {
  const HiwaysErrorState({
    super.key,
    required this.message,
    required this.onRetry,
    this.retryLabel = 'Retry',
  });

  final String message;
  final VoidCallback onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: HiwaysCard(
          color: HiwaysColors.clay100,
          borderColor: const Color(0xFFF1C9BF),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                color: HiwaysColors.clay500,
                size: 32,
              ),
              const SizedBox(height: 10),
              Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: HiwaysColors.moss950,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              HiwaysPrimaryButton(
                label: retryLabel,
                icon: Icons.refresh_rounded,
                onPressed: onRetry,
                expanded: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Highway offline / dead-zone banner.
class HiwaysOfflineBanner extends StatelessWidget {
  const HiwaysOfflineBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      color: HiwaysColors.sand100,
      child: Row(
        children: [
          const Icon(
            Icons.signal_cellular_connected_no_internet_0_bar_rounded,
            size: 18,
            color: Color(0xFF6B5B23),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B5B23),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// HiWayS geometric brand monogram.
class HiwaysLogoMark extends StatelessWidget {
  const HiwaysLogoMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: size,
      width: size,
      decoration: BoxDecoration(
        color: HiwaysColors.moss900,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: HiwaysColors.moss600, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        'H',
        style: TextStyle(
          color: HiwaysColors.moss50,
          fontSize: size * 0.52,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
        ),
      ),
    );
  }
}
