import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_cards/core/events/event_bus.dart';
import 'package:tarot_cards/core/monetization/cast_quota.dart';
import 'package:tarot_cards/core/rating/review_prompt.dart';

class _Counter implements ReviewRequester {
  int calls = 0;

  @override
  Future<bool> request() async {
    calls++;
    return true;
  }
}

void main() {
  test('due：次數、天數、間隔都要到', () {
    expect(ReviewPrompt.due(positives: 3, usedDays: 5, daysSinceLast: null), isFalse);
    expect(ReviewPrompt.due(positives: 9, usedDays: 1, daysSinceLast: null), isFalse);
    expect(ReviewPrompt.due(positives: 4, usedDays: 2, daysSinceLast: null), isTrue);
    expect(ReviewPrompt.due(positives: 4, usedDays: 2, daysSinceLast: 119), isFalse);
    expect(ReviewPrompt.due(positives: 4, usedDays: 2, daysSinceLast: 120), isTrue);
  });

  test('首日用再多次也不請求；隔天累積夠才請求一次，之後 120 天內不再請求', () async {
    final events = EventBus();
    final req = _Counter();
    var now = DateTime(2026, 12, 1, 10);
    final p = ReviewPrompt(
      events: events,
      requester: req,
      storage: MemoryQuotaStorage(),
      clock: () => now,
      readingDelay: Duration.zero,
    );
    Future<void> emit(AppEvent e) async {
      events.emit(e);
      await Future<void>.delayed(Duration.zero);
      await p.flush();
    }

    for (var i = 0; i < 6; i++) {
      await emit(const ReadingShown(methodId: 'draw', spreadId: 'one', keyCard: 1, reversed: 0));
    }
    await emit(const FirstDraw(spreadId: 'one')); // 非正向操作不計
    expect(req.calls, 0);

    now = now.add(const Duration(days: 1));
    await emit(const JournalSaved(hasReminder: false));
    expect(req.calls, 1);

    for (var d = 0; d < 10; d++) {
      now = now.add(const Duration(days: 1));
      await emit(const ReadingShown(methodId: 'draw', spreadId: 'one', keyCard: 2, reversed: 0));
    }
    expect(req.calls, 1);

    now = now.add(const Duration(days: 120));
    for (var i = 0; i < 4; i++) {
      await emit(const BreathCompleted(cardId: 1, minutes: 3));
      now = now.add(const Duration(days: 1));
    }
    expect(req.calls, 2);
    p.dispose();
  });
}
