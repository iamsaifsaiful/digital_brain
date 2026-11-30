// Owner, 30 Nov: আরও › রিসেট — pick what goes, for ব্যক্তিগত or ব্যবসায়ী মোড.
// SHOTS=1 flutter test test/ui/reset_1130_test.dart --update-goldens
import 'dart:io';

import 'package:digital_brain/logic/shop_logic.dart' show bizCash;
import 'package:digital_brain/screens/home_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show debugDisableShadows;
import 'package:flutter_test/flutter_test.dart';

import '../app_test.dart' show enterPin, settle, start;
import '../reset_1130_test.dart' show sample;
import 'new_ui_shots_test.dart' as four show icons;

final shots = Platform.environment['SHOTS'] == '1';

Future<void> _shot(WidgetTester t, String name) async {
  if (!shots) return;
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/reset_1130/$name.png'));
}

void main() {
  setUp(() async {
    if (shots) {
      await four.icons();
      debugDisableShadows = false;
    }
  });
  tearDown(() => debugDisableShadows = true);

  testWidgets('আরও › রিসেট: personal parts ticked by default, files/passwords/settings not; the business side; reset runs', (t) async {
    final rig = await start(t);
    rig.nowAt = DateTime(2026, 11, 30, 10);
    rig.brain.data = sample();
    // Shown as signed in with Drive backup on (the backup itself is tested in test/reset_1130_test.dart).
    rig.brain
      ..googleEmail = 'you@gmail.com'
      ..driveOn = true;
    await settle(t);
    goToTab(t.element(find.byType(Scaffold).first), ShellTab.more);
    await settle(t);
    final list = find.descendant(of: find.byKey(const PageStorageKey('more-list')), matching: find.byType(Scrollable)).first;
    await t.scrollUntilVisible(find.byKey(const Key('more-set-reset')), 300, scrollable: list);
    await settle(t);
    await _shot(t, '0-more-row');
    await t.tap(find.byKey(const Key('more-set-reset')));
    await settle(t, 20);
    expect(find.text('কী কী রিসেট করবেন'), findsOneWidget);
    Checkbox box(String part) => t.widget<Checkbox>(find.descendant(of: find.byKey(Key('reset-$part')), matching: find.byType(Checkbox)));
    expect(box('tasks').value, isTrue);
    expect(box('files').value, isFalse);
    expect(box('vault').value, isFalse);
    expect(box('settings').value, isFalse);
    await _shot(t, '1-personal');
    await t.scrollUntilVisible(find.byKey(const Key('reset-go')), 300, scrollable: find.byType(Scrollable).last);
    await settle(t);
    await _shot(t, '1b-personal-bottom');
    await t.tap(find.byKey(const Key('reset-go')));
    await settle(t);
    await _shot(t, '1c-personal-confirm');
    await t.tap(find.text('না'));
    await settle(t);
    await t.scrollUntilVisible(find.text('ব্যবসায়ী মোড'), -300, scrollable: find.byType(Scrollable).last);
    await settle(t);

    await t.tap(find.text('ব্যবসায়ী মোড'));
    await settle(t);
    expect(box('bizBook').onChanged, isNull, reason: 'the business book always goes');
    expect(box('bizProfile').value, isFalse);
    // Keep the product list this time.
    await t.tap(find.byKey(const Key('reset-bizProducts')));
    await settle(t);
    await _shot(t, '2-business');

    await t.tap(find.byKey(const Key('reset-go')));
    await settle(t);
    expect(find.text('ব্যবসা রিসেট করবেন?'), findsOneWidget);
    await _shot(t, '3-confirm');
    await t.tap(find.text('রিসেট করুন').last);
    await settle(t);
    // The PIN is asked before anything is removed.
    expect(find.text('রিসেট করতে যাচাই করুন'), findsOneWidget);
    expect(rig.brain.data.shop.sales, hasLength(1));
    await enterPin(t, '1234');
    await settle(t, 30);
    final d = rig.brain.data;
    expect(d.shop.sales, isEmpty);
    expect(d.shop.products.single.stock, 0);
    expect(d.shop.customers, isEmpty);
    expect(d.shop.profile.name, 'সাইফ স্টোর');
    expect(d.cash.where((e) => e.projectId == bizCash), isEmpty);
    expect(d.notes, hasLength(1), reason: 'personal mode is not touched');
    debugDisableShadows = true;
  });
}
