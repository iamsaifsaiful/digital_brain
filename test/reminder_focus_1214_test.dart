// Owner, 14 Dec: the app is about reminders — to-dos, money to pay and
// papers running out, in one place (রিমাইন্ডার tab, Home's আজকের
// রিমাইন্ডার), with notifications that are never dropped and buttons that
// do the job ("হয়ে গেছে", "পরিশোধ করেছি").
import 'package:digital_brain/logic/proactive.dart';
import 'package:digital_brain/logic/reminder_hub.dart';
import 'package:digital_brain/logic/parser.dart' show reminderWords;
import 'package:digital_brain/models/models.dart';
import 'package:digital_brain/models/shop_book.dart';
import 'package:digital_brain/screens/biz/biz_hisab.dart' show DealerPage;
import 'package:digital_brain/state/brain.dart' show BrainScope;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show settle, start;

void main() {
  final now = DateTime(2026, 12, 14, 8); // a Monday morning

  AppData data() => AppData(
        tasks: [Task(title: 'ব্যাংকে চেক জমা', due: DateTime(2026, 12, 14))],
        reminders: [Reminder(title: 'স্কুলের মিটিং', date: DateTime(2026, 12, 14), hour: 16, minute: 30)],
        subscriptions: [
          Subscription(name: 'বিদ্যুৎ বিল', amount: 1850, next: DateTime(2026, 12, 15)),
          Subscription(name: 'ইন্টারনেট', amount: 1200, next: DateTime(2026, 12, 10)),
          Subscription(name: 'বাড়িভাড়া', amount: 18000, next: DateTime(2027, 1, 1)),
        ],
        docs: [Doc(title: 'পাসপোর্ট', expiry: DateTime(2027, 1, 10)), Doc(title: 'ট্রেড লাইসেন্স', expiry: DateTime(2027, 3, 1))],
      );

  test('আজ, সামনে and মিস hold every kind', () {
    final hub = hubOf(data(), now);
    expect([for (final i in hub.today) i.title], containsAll(['ব্যাংকে চেক জমা', 'স্কুলের মিটিং', 'বিদ্যুৎ বিল', 'পাসপোর্ট-এর মেয়াদ']));
    expect(hub.today.firstWhere((i) => i.title == 'বিদ্যুৎ বিল').kind, HubKind.money);
    expect(hub.today.firstWhere((i) => i.title == 'বিদ্যুৎ বিল').amount, 1850);
    // Timed first, then the whole-day ones.
    expect(hub.today.first.title, 'স্কুলের মিটিং');
    expect([for (final i in hub.ahead) i.title], containsAll(['বাড়িভাড়া', 'ট্রেড লাইসেন্স-এর মেয়াদ']));
    expect([for (final i in hub.missed) i.title], ['ইন্টারনেট']);
    expect(payThisWeek(data(), now).total, 1850);
    expect([for (final x in expiringSoon(data(), now)) x.title], ['পাসপোর্ট']);
  });

  test('bills ring the day before and on the day, papers 3 months and a week ahead', () {
    final out = dueNotices(data(), now);
    final bill = [for (final n in out) if (n.reminderId == '${nudgePay}${data().subscriptions.first.id}' || n.title.contains('বিদ্যুৎ')) n];
    expect([for (final n in bill) n.at], containsAll([DateTime(2026, 12, 14, 9), DateTime(2026, 12, 15, 9)]));
    expect(bill.first.asks.single.$1, payAction);
    final paper = [for (final n in out) if (n.title.contains('পাসপোর্ট')) n.at];
    expect(paper, [DateTime(2027, 1, 3, 10)], reason: 'three months ahead is already past; a week ahead stays');
    expect(out.every((n) => n.at.isAfter(now)), isTrue);
  });

  test('a bill nudge and a paper nudge are never dropped by the daily cap', () {
    final d = AppData(
      reminders: [for (final w in ['বিদ্যুৎ বিল', 'গ্যাস বিল', 'বাসা ভাড়া']) Reminder(title: w, date: DateTime(2026, 12, 18), hour: 10)],
      docs: [Doc(title: 'পাসপোর্ট', expiry: DateTime(2027, 6, 14))],
    );
    const p = AssistantPrefs(dailyCap: 1);
    final out = assistantNotices(d, now, p);
    expect(out.where((n) => n.reminderId.startsWith(nudgeBill)).length, 3);
  });

  test('"রিমাইন্ডার দাও" is not part of the title', () {
    expect(reminderWords('রবিনের কাছে ৫ হাজার টাকার রিমাইন্ডার দাও'), 'রবিনের কাছে ৫ হাজার টাকা');
  });

  testWidgets('Home starts with আজকের রিমাইন্ডার; the tab is রিমাইন্ডার; + asks what kind', (t) async {
    final rig = await start(t);
    rig.nowAt = now;
    rig.brain.data = data();
    // A save tells the pages (setting the data alone does not).
    await rig.brain.saveTask(rig.brain.data.tasks.first);
    await settle(t);
    expect(find.text('আজকের রিমাইন্ডার'), findsOneWidget);
    expect(find.byKey(const Key('home-pay-week')), findsOneWidget);
    expect(find.byKey(const Key('hub-missed')), findsOneWidget);
    // আজকের রিমাইন্ডার comes before the money card and the tools.
    final y = t.getTopLeft(find.text('আজকের রিমাইন্ডার')).dy;
    expect(y, lessThan(t.getTopLeft(find.byKey(const Key('home-pay-week'))).dy));

    await t.tap(find.text('রিমাইন্ডার').last, warnIfMissed: false);
    await settle(t);
    expect(find.text('কাজ, টাকা, ডকুমেন্ট, ওষুধ আর অভ্যাস'), findsOneWidget);
    expect(find.text('বিদ্যুৎ বিল'), findsWidgets);
    await t.tap(find.byKey(const Key('hub-add')));
    await settle(t);
    expect(find.text('কিসের রিমাইন্ডার?'), findsOneWidget);
    expect(find.byKey(const Key('kind-bill')), findsOneWidget);
    await t.tap(find.byKey(const Key('kind-doc')));
    await settle(t);
    expect(find.text('ডকুমেন্টের মেয়াদ'), findsWidgets);
  });

  testWidgets('"হয়ে গেছে" on the notification ticks the to-do; "পরিশোধ করেছি" pays the bill', (t) async {
    final rig = await start(t);
    rig.nowAt = now;
    final r = Reminder(title: 'ব্যাংকে চেক জমা', date: DateTime(2026, 12, 14), hour: 9);
    final d = data();
    rig.brain.data = AppData(tasks: [Task(title: 'ব্যাংকে চেক জমা', due: DateTime(2026, 12, 14), reminderId: r.id)], reminders: [r], subscriptions: d.subscriptions);
    rig.notifier.doneWaiting = [r.id];
    await rig.brain.refreshNotices();
    expect(rig.brain.data.tasks.single.done, isTrue);

    final bill = rig.brain.data.subscriptions.first;
    expect(await rig.brain.payFromNotice('$nudgePay${bill.id}'), isTrue);
    expect(rig.brain.data.subscriptions.first.next, DateTime(2027, 1, 15));
    expect(rig.brain.data.cash.last.amount, 1850);
  });

  testWidgets('the widget shows to-dos with a ✓, and a ✓ there ticks the to-do', (t) async {
    final rig = await start(t);
    rig.nowAt = now;
    final task = Task(title: 'ব্যাংকে চেক জমা', due: DateTime(2026, 12, 14));
    rig.brain.data = AppData(tasks: [task]);
    final sent = <Map>[];
    var ticked = <String>[];
    const ch = MethodChannel('my_assistant/launch');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
      if (c.method == 'widget') sent.add(c.arguments as Map);
      if (c.method == 'widgetDone') {
        final out = ticked;
        ticked = [];
        return out;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, null));
    await rig.brain.refreshNotices();
    expect(sent.last['rows'], '${task.id}\u001F☐ ব্যাংকে চেক জমা');
    ticked = [task.id];
    await rig.brain.refreshNotices();
    await settle(t);
    expect(rig.brain.data.tasks.single.done, isTrue);
    expect(sent.last['rows'], '');
  });

  testWidgets('a supplier the shop owes has "কবে দেবেন? রিমাইন্ডার দিন"', (t) async {
    final rig = await start(t);
    final d = Dealer(name: 'করিম ট্রেডার্স', opening: 5000);
    rig.brain.data = AppData(shop: ShopBook(dealers: [d]));
    await t.pumpWidget(BrainScope(brain: rig.brain, child: MaterialApp(home: DealerPage(id: d.id))));
    await settle(t);
    await t.tap(find.byKey(const Key('biz-dealer-remind')));
    await settle(t);
    expect(find.text('করিম ট্রেডার্স-কে টাকা দিতে হবে · ৳৫,০০০'), findsOneWidget);
  });
}
