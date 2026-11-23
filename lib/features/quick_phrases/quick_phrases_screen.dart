import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../models/phrase.dart';
import '../../services/app_state.dart';
import '../../services/phrase_repository.dart';
import '../../shared/widgets/category_chip.dart';
import '../../shared/widgets/glass_icon_button.dart';
import '../../shared/widgets/page_heading.dart';
import '../../shared/widgets/phrase_card.dart';
import '../../shared/widgets/settings_widgets.dart';
import '../../shared/widgets/signverse_logo.dart';
import '../../shared/widgets/signverse_search_field.dart';

class QuickPhrasesScreen extends StatefulWidget {
  const QuickPhrasesScreen({super.key});

  @override
  State<QuickPhrasesScreen> createState() => _QuickPhrasesScreenState();
}

class _QuickPhrasesScreenState extends State<QuickPhrasesScreen> {
  final _searchController = TextEditingController();
  PhraseCategory _selectedCategory = PhraseCategory.greetings;
  String? _expandedPhraseId = 'thank_you';
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Phrase> _filteredPhrases() {
    final all = PhraseRepository.defaultPhrases;
    return all.where((p) {
      final matchesCategory = p.category == _selectedCategory;
      final matchesQuery =
          _query.isEmpty ||
          p.title.toLowerCase().contains(_query.toLowerCase());
      return matchesCategory && matchesQuery;
    }).toList();
  }

  void _showSpeakNotice(String phrase) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.info_outline, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text('TTS not connected. Would speak: "$phrase"')),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final phrases = _filteredPhrases();
    final favoriteCount = appState.favoritePhraseIds.length;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: SignVerseLogo()),
                      GlassIconButton(
                        icon: Icons.star_rounded,
                        highlight: favoriteCount > 0,
                        onPressed: () => context.push(RouteNames.savedPhrases),
                      ),
                      const SizedBox(width: 8),
                      GlassIconButton(
                        icon: Icons.add_circle_outline_rounded,
                        onPressed: () => context.push(RouteNames.customPhrases),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const PageHeading(
                    title: 'Quick Phrases',
                    subtitle: 'Pick a phrase, speak it, or show it.',
                    leadingIcon: Icons.chat_bubble_outline_rounded,
                  ),
                  const SizedBox(height: 18),
                  SignVerseSearchField(
                    controller: _searchController,
                    hint: 'Search phrases...',
                    onChanged: (value) => setState(() => _query = value.trim()),
                  ),
                  const SizedBox(height: 16),
                  _QuickStatsRow(
                    count: phrases.length,
                    favorites: favoriteCount,
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 46,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: PhraseCategory.values.asMap().entries.map((
                        entry,
                      ) {
                        final category = entry.value;
                        return CategoryChip(
                          label: category.label,
                          icon: category.icon,
                          index: entry.key,
                          selected: _selectedCategory == category,
                          onTap: () =>
                              setState(() => _selectedCategory = category),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          if (phrases.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyStateView(
                title: 'No phrases found',
                message: 'Try another category or adjust your search.',
                icon: Icons.search_off_rounded,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 120),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final phrase = phrases[index];
                  final expanded = _expandedPhraseId == phrase.id;
                  return PhraseCard(
                    phrase: phrase,
                    animationDelay: Duration(milliseconds: 60 * index),
                    isFavorite: appState.favoritePhraseIds.contains(phrase.id),
                    isExpanded: expanded,
                    onTap: () => setState(() {
                      _expandedPhraseId = expanded ? null : phrase.id;
                    }),
                    onFavoriteToggle: () => appState.toggleFavorite(phrase.id),
                    onSpeak: () => _showSpeakNotice(phrase.title),
                    onShowAvatar: () => context.push(
                      RouteNames.avatarPlayback,
                      extra: phrase.title,
                    ),
                  );
                }, childCount: phrases.length),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickStatsRow extends StatelessWidget {
  const _QuickStatsRow({required this.count, required this.favorites});

  final int count;
  final int favorites;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatPill(icon: Icons.list_alt_rounded, label: '$count phrases'),
        const SizedBox(width: 10),
        _StatPill(
          icon: Icons.star_rounded,
          label: '$favorites saved',
          accent: AppColors.warning,
        ),
      ],
    ).animate().fadeIn(delay: 160.ms).slideX(begin: 0.05, end: 0);
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.label,
    this.accent = AppColors.primaryBlue,
  });

  final IconData icon;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
