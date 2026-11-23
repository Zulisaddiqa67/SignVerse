import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/app_colors.dart';
import '../../models/phrase.dart';
import 'gradient_icon_badge.dart';

class PhraseCard extends StatelessWidget {
  const PhraseCard({
    super.key,
    required this.phrase,
    required this.isFavorite,
    required this.isExpanded,
    required this.onTap,
    required this.onFavoriteToggle,
    this.onSpeak,
    this.onShowAvatar,
    this.animationDelay = Duration.zero,
  });

  final Phrase phrase;
  final bool isFavorite;
  final bool isExpanded;
  final VoidCallback onTap;
  final VoidCallback onFavoriteToggle;
  final VoidCallback? onSpeak;
  final VoidCallback? onShowAvatar;
  final Duration animationDelay;

  @override
  Widget build(BuildContext context) {
    return Animate(
      delay: animationDelay,
      effects: [
        FadeEffect(duration: 380.ms, curve: Curves.easeOut),
        SlideEffect(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
          duration: 420.ms,
          curve: Curves.easeOutCubic,
        ),
      ],
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: isExpanded
                ? AppColors.primaryLavender.withValues(alpha: 0.50)
                : AppColors.cardBorder,
            width: isExpanded ? 1.8 : 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: (isExpanded ? AppColors.primaryLavender : AppColors.darkText)
                  .withValues(alpha: isExpanded ? 0.14 : 0.05),
              blurRadius: isExpanded ? 24 : 16,
              offset: Offset(0, isExpanded ? 10 : 6),
            ),
          ],
        ),
        child: Column(
          children: [
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(26),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 18,
                ),
                child: Row(
                  children: [
                    GradientIconBadge(
                      icon: phrase.icon,
                      size: 50,
                      iconSize: 24,
                      animate: isExpanded,
                      colors: const [
                        Color(0xFFC4B5FD),
                        AppColors.deepPurple,
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        phrase.title,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.darkText,
                                ),
                      ),
                    ),
                    _FavoriteButton(
                      isFavorite: isFavorite,
                      onToggle: onFavoriteToggle,
                    ),
                    AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutBack,
                      child: Icon(
                        Icons.expand_more_rounded,
                        color: isExpanded
                            ? AppColors.primaryLavender
                            : AppColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: Column(
                children: [
                  Divider(
                    height: 1,
                    color: AppColors.primaryLavender.withValues(alpha: 0.18),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final narrow = constraints.maxWidth < 340;
                        final speakBtn = _ActionButton(
                          icon: Icons.record_voice_over_rounded,
                          label: 'Speak',
                          onTap: onSpeak,
                        )
                            .animate()
                            .fadeIn(delay: 80.ms)
                            .slideX(begin: -0.05, end: 0);
                        final avatarBtn = _ActionButton(
                          icon: Icons.accessibility_new_rounded,
                          label: 'Show with Avatar',
                          onTap: onShowAvatar,
                        )
                            .animate()
                            .fadeIn(delay: 140.ms)
                            .slideX(begin: 0.05, end: 0);
                        if (narrow) {
                          return Column(
                            children: [
                              speakBtn,
                              const SizedBox(height: 10),
                              avatarBtn,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: speakBtn),
                            const SizedBox(width: 12),
                            Expanded(child: avatarBtn),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
              crossFadeState: isExpanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 280),
              sizeCurve: Curves.easeOutCubic,
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatefulWidget {
  const _FavoriteButton({required this.isFavorite, required this.onToggle});

  final bool isFavorite;
  final VoidCallback onToggle;

  @override
  State<_FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<_FavoriteButton> {
  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () {
        widget.onToggle();
        setState(() {});
      },
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, anim) =>
            ScaleTransition(scale: anim, child: child),
        child: Icon(
          widget.isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
          key: ValueKey(widget.isFavorite),
          color: widget.isFavorite
              ? AppColors.warning
              : AppColors.secondaryText,
        ),
      ),
      tooltip: widget.isFavorite ? 'Remove from favorites' : 'Add to favorites',
    );
  }
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: _hover
              ? [
                  AppColors.softPurple.withValues(alpha: 0.25),
                  AppColors.white,
                ]
              : [
                  AppColors.white,
                  AppColors.softPurple.withValues(alpha: 0.12),
                ],
        ),
        border: Border.all(
          color: AppColors.primaryLavender.withValues(alpha: 0.28),
        ),
        boxShadow: [
          BoxShadow(
            color:
                AppColors.primaryLavender.withValues(alpha: _hover ? 0.14 : 0.07),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (v) => setState(() => _hover = v),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(widget.icon, color: AppColors.deepPurple, size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    widget.label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: AppColors.deepPurple,
                          fontWeight: FontWeight.w700,
                        ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
