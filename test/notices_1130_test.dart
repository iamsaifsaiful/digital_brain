// Owner, 30 Nov: daily notifications annoyed some members. Only the
// member's own things, one morning "আজকের দিন" (nothing when the day is
// empty), choices asked once, quiet nights, a reason on Home to come back;
// and the admin's notifications reach everyone, open in full when tapped,
// with a link that can be tapped.
// SHOTS=1 flutter test test/notices_1130_test.dart --update-goldens
// writes test/shots/notices_1130/.
import 'dart:io';

import 'package:digital_brain/logic/keep_going.dart';
import 'package:digital_brain/logic/proactive.dart';
import 'package:digital_brain/logic/server_notices.dart';
import 'package:digital_brain/logic/weather.dart' show DayCast;
import 'package:digital_brain/models/models.dart';
import 'package:digital_brain/screens/notice_choice.dart';
import 'package:digital_brain/screens/notice_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show settle, start;
import 'ui/new_ui_shots_test.dart' as four show icons;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> _shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/notices_1130/$name.png'));
}

void main() {
  setUp(() async {
    if (shots) {
      await four.icons();
      debugDisableShadows = false;
    }
  });

  group('the admin\'s notifications', () {
    final now = DateTime(2026, 11, 30, 9); // a Monday
    const late = ServerNotice(id: 7, title: 'নতুন আপডেট এসেছে', body: 'এখনই নিন: https://play.google.com/store/apps/details?id=x', time: '23:30', link: 'https://play.google.com/store/apps/details?id=x');

    test('keep their time in the quiet hours, are not capped, have no switch', () {
      const p = AssistantPrefs(server: [late], dailyCap: 1, nudgesOn: false);
      final out = assistantNotices(AppData(), now, p).where((n) => n.reminderId == serverTag(late)).toList();
      expect(out.first.at, DateTime(2026, 11, 30, 23, 30));
      expect(out.length, 3, reason: 'one a day for three days, past the cap of 1');
    });

    test('links: given, written in the text, and the notice behind a tag', () {
      expect(ServerNotice.fromJson({'id': 1, 'title': 'x', 'link': 'javascript:alert(1)'})!.link, '');
      expect(ServerNotice.fromJson({'id': 1, 'title': 'x', 'link': 'https://getmyassistant.app/a'})!.link, 'https://getmyassistant.app/a');
      expect(linksIn('দেখুন https://getmyassistant.app/new। আর www.example.com, ধন্যবাদ'), ['https://getmyassistant.app/new', 'www.example.com']);
      expect(serverNoticeFor('nudge:srv:7', [late])?.title, 'নতুন আপডেট এসেছে');
      expect(serverNoticeFor('nudge:plan:srv7', [late])?.id, 7);
      expect(serverNoticeFor('nudge:srv:8', [late]), isNull);
    });
  });

  group('only the member\'s own things', () {
    final now = DateTime(2026, 11, 30, 6);

    test('the generic ones are off unless turned on', () {
      final b = AppData(tasks: [Task(title: 'ফ্যান ঠিক করা', list: homeFixList)]);
      // What a member who never touched the switches gets now.
      const p = AssistantPrefs(quote: false, comeback: false, jumuah: false, health: false, festival: false, plan: false, askSleep: false, askWater: false);
      final tags = assistantNotices(b, now, p).map((n) => n.reminderId).toSet();
      for (final t in [nudgeQuote, nudgeBack, nudgeJumuah, nudgeHealth, nudgeFest, nudgeNoCash]) {
        expect(tags.any((x) => x.startsWith(t)), isFalse, reason: t);
      }
      expect(tags.any((x) => x.startsWith('$nudgePlan')), isFalse);
    });

    test('the morning note: nothing on an empty day, the day with spending and weather otherwise', () {
      const p = AssistantPrefs(askSleep: false, askWater: false, quote: false);
      expect(assistantNotices(AppData(), now, p).where((n) => n.reminderId == morningTag), isEmpty);
      expect(morningBrief(AppData(), now), isNull);

      final d = AppData(
        tasks: [Task(title: 'বিদ্যুৎ বিল', due: DateTime(2026, 11, 30))],
        cash: [CashEntry(kind: CashKind.expense, amount: 540, category: 'বাজার', date: DateTime(2026, 11, 29, 18))],
      );
      final casts = [DayCast(DateTime(2026, 11, 30), 0, 17.6, 27.2, rain: 10)];
      final brief = morningBrief(d, now, casts: casts)!;
      expect(brief, contains('বিদ্যুৎ বিল'));
      expect(brief, contains('গতকাল খরচ'));
      expect(brief, contains('আবহাওয়া: ১৮°–২৭°'));
      final n = assistantNotices(d, now, AssistantPrefs(askSleep: false, askWater: false, casts: casts)).firstWhere((n) => n.reminderId == morningTag);
      expect(n.at, DateTime(2026, 11, 30, 8));
      expect(n.body, brief);

      // Only the weather: still nothing.
      expect(morningBrief(AppData(), now, casts: casts), isNull);
      // An empty day with the sleep question on: the question alone.
      final ask = assistantNotices(AppData(), now, const AssistantPrefs(askSleep: true, askWater: false)).where((n) => n.reminderId == morningTag);
      expect(ask.first.asks, isNotEmpty);
    });

    test('Home: days in a row and what the month left', () {
      final today = DateTime(2026, 11, 30, 10);
      final d = AppData(cash: [
        CashEntry(kind: CashKind.income, amount: 30000, category: 'বেতন', date: DateTime(2026, 11, 1)),
        for (var i = 0; i < 4; i++) CashEntry(kind: CashKind.expense, amount: 500, category: 'বাজার', date: DateTime(2026, 11, 26 + i)),
      ]);
      expect(keptDays(d, today), 4, reason: 'up to yesterday while today is empty');
      expect(savedThisMonth(d, today), 28000);
      expect(savedThisMonth(AppData(), today), 0);
    });
  });

  testWidgets('a tapped notice opens in full with its link; the choice is asked once', (t) async {
    final rig = await start(t);
    final brain = rig.brain;
    rig.nowAt = DateTime(2026, 11, 30, 9, 15);
    for (var i = 0; i < 5; i++) {
      await brain.saveCash(CashEntry(kind: CashKind.expense, amount: 300 + i * 50, category: 'বাজার', date: DateTime(2026, 11, 25 + i)));
    }
    await brain.saveCash(CashEntry(kind: CashKind.income, amount: 25000, category: 'বেতন', date: DateTime(2026, 11, 1)));
    brain.notifyListeners();
    await settle(t);
    expect(find.byKey(const Key('home-keep-going')), findsOneWidget);
    expect(find.textContaining('টানা ৫ দিন হিসাব রাখছেন'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('home-keep-going')));
    await settle(t);
    await _shot(t, '1-home-keep-going');

    // The choice sheet: the generic tips off, the rest as they were.
    final ctx = t.element(find.byKey(const Key('home-keep-going')));
    showNoticeChoice(ctx);
    await settle(t);
    expect(find.text('কোন নোটিফিকেশন চান?'), findsOneWidget);
    await _shot(t, '2-choice');
    await t.tap(find.descendant(of: find.byKey(const Key('choice-health')), matching: find.byType(Switch)));
    await settle(t);
    await t.tap(find.byKey(const Key('choice-save')));
    await settle(t);
    expect(brain.flag(noticeAskedKey), isTrue);
    expect(brain.flag('ask_sleep', true), isFalse);
    expect(brain.flag('n_quote', true), isFalse);

    // The admin's "নতুন আপডেট" tapped: shown in full, the link tappable.
    Navigator.of(ctx).push(MaterialPageRoute(
      builder: (_) => NoticeScreen(
        open: OpenNotice(
          at: rig.nowAt,
          title: 'নতুন আপডেট এসেছে',
          body: 'নতুন সংস্করণে সমস্যার সমাধান আর নতুন সুবিধা। বিস্তারিত: https://getmyassistant.app/update',
          link: 'https://play.google.com/store/apps/details?id=com.iamsaifsaiful.digital_brain',
        ),
      ),
    ));
    await settle(t, 20);
    expect(find.byKey(const Key('notice-box')), findsOneWidget);
    expect(find.byKey(const Key('notice-link')), findsOneWidget);
    expect(find.byKey(const Key('notice-linked')), findsOneWidget);
    await _shot(t, '3-notice-open');
    debugDisableShadows = true;
  });
}
