import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../app/theme.dart';
import '../../core/content/card_content.dart';
import '../../core/numerology/birth_card.dart';
import '../../l10n/l10n.dart';
import '../../reading/card_detail_page.dart';
import '../../shared/widgets/adaptive_layout.dart';
import '../../shared/widgets/card_face.dart';
import '../share/share.dart';
import 'numerology_widgets.dart';

/// 生日牌與今年的年度牌（0.9.0，免費）。文字在 birthcard.json；牌名、肯定語沿用各牌內容。
/// 生日只在本機計算。
class BirthCardPage extends StatefulWidget {
  const BirthCardPage({super.key, this.now});

  /// 測試用：固定今天。
  final DateTime? now;

  @override
  State<BirthCardPage> createState() => _BirthCardPageState();
}

class _BirthCardPageState extends State<BirthCardPage> {
  late final Services _s = AppServices.of(context);
  BirthCardTexts? _texts;
  final Map<int, CardContent?> _cards = {};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    await _s.birthdays.load();
    final texts = await _s.content.birthCards();
    for (var id = 0; id <= 21; id++) {
      _cards[id] = await _s.content.card(id);
    }
    if (!mounted) return;
    setState(() {
      _texts = texts;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.birthCardTitle)),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ValueListenableBuilder<DateTime?>(
              valueListenable: _s.birthdays.birthday,
              builder: (context, birth, _) {
                final now = widget.now ?? DateTime.now();
                return ListView(
                  padding: readablePadding(context, top: 8, bottom: 40),
                  children: birth == null
                      ? [BirthdayPrompt(message: l.birthCardNoBirthday, onSaved: () => setState(() {}))]
                      : [
                          _Section(
                            title: l.birthCardSectionBirth,
                            intro: _texts?.intro ?? '',
                            cards: BirthCards.birth(birth),
                            text: (id) => _texts?.cards[id]?.birth ?? '',
                            content: _cards,
                          ),
                          const SizedBox(height: 24),
                          _Section(
                            title: l.birthCardSectionYear(now.year),
                            intro: _texts?.yearIntro ?? '',
                            cards: BirthCards.year(birth, now.year),
                            text: (id) => _texts?.cards[id]?.year ?? '',
                            content: _cards,
                          ),
                          const SizedBox(height: 20),
                          Text(l.birthCardMethod,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: TarotColors.textSub)),
                        ],
                );
              },
            ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.intro, required this.cards, required this.text, required this.content});

  final String title, intro;
  final List<int> cards;
  final String Function(int id) text;
  final Map<int, CardContent?> content;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final main = cards.first;
    final affirmation = content[main]?.affirmation ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(title, style: t.titleMedium)),
            Builder(
              builder: (context) => IconButton(
                tooltip: l.shareImage,
                icon: const Icon(Icons.ios_share),
                onPressed: () => showShareCard(context, cardId: main, title: title, text: affirmation),
              ),
            ),
          ]),
          if (intro.isNotEmpty) Text(intro, style: t.bodySmall?.copyWith(color: TarotColors.textSub)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final c in cards)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: SizedBox(
                  width: cards.length > 2 ? 84 : 104,
                  child: InkWell(
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => CardDetailPage(cardId: c))),
                    child: Column(children: [
                      AspectRatio(aspectRatio: kCardAspect, child: CardFace(cardId: c)),
                      const SizedBox(height: 4),
                      Text(l.cardName(c), textAlign: TextAlign.center, style: t.bodySmall, maxLines: 2),
                    ]),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          for (final c in cards)
            if (text(c).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${l.cardName(c)}　', style: t.titleSmall),
                  TextSpan(text: text(c), style: t.bodyMedium),
                ])),
              ),
          if (affirmation.isNotEmpty)
            Text(affirmation, textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(fontStyle: FontStyle.italic)),
        ]),
      ),
    );
  }
}
