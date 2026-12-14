import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/bn.dart';
import '../logic/calendar_bd.dart';
import '../logic/world_calendars.dart';
import '../logic/countries.dart';
import '../logic/holiday_mix.dart';
import '../logic/cash.dart';
import '../logic/lang.dart';
import '../logic/ledger.dart' show totals;
import '../logic/add_nudges.dart';
import '../logic/money_quotes.dart';
import '../logic/keep_going.dart';
import '../logic/phrases.dart' show possessive;
import '../logic/sky_light.dart';
import '../logic/spend_health.dart';
import '../models/models.dart';
import 'new_item_screen.dart';
import '../state/brain.dart';
import '../logic/home_scene.dart';
import '../ui/scene_layers.dart';
import '../ui/drag_grid.dart';
import '../ui/kit.dart';
import '../ui/pro_gate.dart';
import '../ui/motion.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart' show showAppSheet;
import 'alarm_list_screen.dart';
import 'app_places.dart' show openPlace;
import 'calendar_screen.dart';
import 'calls_screen.dart';
import 'ibadah_screen.dart';
import 'docs_screen.dart';
import 'daily_ask_card.dart';
import 'easy_home.dart';
import 'family_screen.dart';
import 'health_hub.dart';
import 'health_screens.dart' show MedicinesScreen;
import 'home_screen.dart';
import 'reminder_parts.dart' show DueTiles;
import 'home_shell.dart';
import 'notes_screen.dart';
import 'notice_screen.dart';
import 'plan_screens.dart';
import 'pro_screen.dart';
import 'requests_screen.dart';
import 'settings_parts.dart';
import 'spend_health_screen.dart';
import 'vault_screen.dart';
import 'weather_screen.dart';
import '../logic/weather.dart' show deg, degN;
import 'zakat_screen.dart';
import '../logic/pro.dart' show medicalOff;

String helloFor(DateTime now) {
  final h = now.hour;
  if (h >= 4 && h < 11) return tr('সুপ্রভাত');
  if (h >= 11 && h < 15) return tr('শুভ দুপুর');
  if (h >= 15 && h < 18) return tr('শুভ বিকেল');
  if (h >= 18 && h < 22) return tr('শুভ সন্ধ্যা');
  return tr('শুভ রাত্রি');
}

/// হোম (the approved design of 24 Oct, docs/design/2026-10-24-home-final):
/// the greeting and today's three dates, weather and the next prayer, at
/// most one thing that needs a look, today's work, the money with a line
/// about money under it, the coming holidays, every tool, and the privacy note.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    if (brain.easyMode) return const EasyHome();
    final now = brain.services.now();
    final quote = quoteFor(now);

    // The picture runs under the phone's status bar: its icons go white there.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: C.ground,
        systemNavigationBarIconBrightness: C.dark ? Brightness.light : Brightness.dark,
      ),
      child: ColoredBox(
      color: C.ground,
      child: Stack(children: [
      ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          const HomeHero(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Owner, 14 Dec: the app is about reminders — they come first,
          // right under the picture; everything else as it was, below.
          const TodaySections(),
          const DueTiles(),
          const HomeAttention(),
          // Morning: the night's sleep; night: the day's water (owner, 22 Nov).
          const DailyAskCard(),
          // Owner, 30 Nov: a reason of the member's own to come back, in place of more notifications.
          const KeepGoingCard(),
          const _MoneyCard(),
          // আজকের অর্থ-কথা right under the money (owner, 24 Oct night).
          const SizedBox(height: 16),
          AppCard(
            key: const Key('home-quote'),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.format_quote_rounded, size: 20, color: C.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr(quote.text), style: body(13.5, height: 1.6)),
                  const SizedBox(height: 2),
                  Text(quote.source.isEmpty ? tr('আজকের অর্থ-কথা') : '${tr('আজকের অর্থ-কথা')} · ${tr(quote.source)}', style: body(11.5, color: C.muted)),
                ]),
              ),
            ]),
          ),
          const HomeHolidays(),
          const SizedBox(height: 20),
          const ToolsCard(),
          const SizedBox(height: 16),
          // Free Play app only: a quiet ad card under the quote.
          const AdSlot(padding: EdgeInsets.only(top: 12)),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.lock_outline_rounded, size: 14, color: C.muted),
              const SizedBox(width: 5),
              Flexible(child: Text(tr('আপনার তথ্য এই ফোনেই থাকে, তালাবদ্ধ'), style: body(11.5, color: C.muted))),
            ]),
          ),
            ]),
          ),
        ],
      ),
      // কিছু যুক্ত করুন: one empty menu at a time, floating over the bottom.
      const Positioned(left: 16, right: 16, bottom: 12, child: AddNudgeCard()),
      ]),
      ),
    );
  }
}

/// The floating "… যুক্ত করুন" message (owner, 25 Oct): turns between the
/// empty menus every few seconds; a tap opens that menu; ✕ hides them all
/// for a day. Menus with something in them never show.
class AddNudgeCard extends StatefulWidget {
  const AddNudgeCard({super.key});

  @override
  State<AddNudgeCard> createState() => _AddNudgeCardState();
}

class _AddNudgeCardState extends State<AddNudgeCard> {
  int _i = 0;
  Timer? _turn;

  @override
  void initState() {
    super.initState();
    _turn = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _turn?.cancel();
    super.dispose();
  }

  static IconData _icon(String id) => switch (id) {
        'tasks' => Icons.checklist_rounded,
        'reminders' => Icons.notifications_none_rounded,
        'money' => Icons.account_balance_wallet_outlined,
        'ledger' => Icons.handshake_outlined,
        'notes' => Icons.description_outlined,
        'docs' => Icons.folder_outlined,
        'vault' => Icons.lock_outline_rounded,
        'contacts' => Icons.person_outline_rounded,
        'health' => Icons.monitor_heart_outlined,
        'medicines' => Icons.medication_outlined,
        'habits' => Icons.repeat_rounded,
        'special' => Icons.cake_outlined,
        'savings' => Icons.savings_outlined,
        'backup' => Icons.cloud_upload_outlined,
        _ => Icons.alarm_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    if (!brain.loaded || brain.easyMode) return const SizedBox.shrink();
    if (!nudgesShown(brain.services.now(), DateTime.tryParse(brain.text('nudges_hidden_at')))) return const SizedBox.shrink();
    final list = addNudges(brain.data, lastBackup: DateTime.tryParse(brain.text('last_backup')), now: brain.services.now());
    if (list.isEmpty) return const SizedBox.shrink();
    final n = list[_i % list.length];
    return Material(
      key: const Key('add-nudge'),
      color: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: C.green.withValues(alpha: 0.45))),
      child: InkWell(
        key: Key('add-nudge-${n.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => openPlace(context, n.place),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
          child: Row(children: [
            IconTile(_icon(n.id), size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text(tr(n.text), key: ValueKey(n.id), maxLines: 2, overflow: TextOverflow.ellipsis, style: body(14, weight: FontWeight.w600)),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: C.muted, size: 20),
            IconButton(
              key: const Key('add-nudge-close'),
              tooltip: tr('এখন না'),
              visualDensity: VisualDensity.compact,
              onPressed: () => brain.setPref('nudges_hidden_at', brain.services.now().toIso8601String()),
              icon: Icon(Icons.close_rounded, size: 18, color: C.muted),
            ),
          ]),
        ),
      ),
    );
  }
}

/// What the right side of the info row turns between: the next prayer, then
/// sunrise and sunset; in Ramadan, iftar (Fajr to Maghrib) or the end of
/// sehri (Maghrib to Fajr) instead of the prayer. Times are worked out on
/// the phone for the district.
class SlotFact {
  const SlotFact(this.kind, this.label, this.time, {this.second = '', this.ramadanDay});

  /// 'prayer', 'iftar', 'sehri' or 'sun'.
  final String kind;
  final String label;
  final String time;

  /// The sun slide's second line ("সূর্যাস্ত ৫:২৪").
  final String second;

  /// In Ramadan: its day ("রমজান ১৪").
  final int? ramadanDay;
}

List<SlotFact> slotFacts(DateTime now, SunTimes t, HijriDate hj) {
  String at(DateTime x) => bnTime(x.hour, x.minute).replaceAll(RegExp(r'^(?:ভোর|সকাল|দুপুর|বিকেল|সন্ধ্যা|রাত)\s*'), '');
  final out = <SlotFact>[];
  if (hj.month == 9) {
    final beforeIftar = !now.isBefore(t.sehriEnd) && now.isBefore(t.maghrib);
    out.add(beforeIftar
        ? SlotFact('iftar', tr('ইফতার'), at(t.maghrib), ramadanDay: hj.day)
        : SlotFact('sehri', tr('সেহরি শেষ'), at(t.sehriEnd), ramadanDay: hj.day));
  } else {
    final prayers = [(tr('ফজর'), t.fajr), (now.weekday == DateTime.friday ? tr('জুমা') : tr('জোহর'), t.dhuhr), (tr('আসর'), t.asr), (tr('মাগরিব'), t.maghrib), (tr('এশা'), t.isha)];
    // The next one; after Isha, still Isha until midnight, then tomorrow's Fajr.
    final next = prayers.where((p) => p.$2.isAfter(now)).firstOrNull ?? (now.hour >= 12 ? prayers.last : prayers.first);
    out.add(SlotFact('prayer', next.$1, at(next.$2)));
  }
  out.add(SlotFact('sun', tr('সূর্যোদয়'), at(t.sunrise), second: '${tr('সূর্যাস্ত')} ${at(t.sunset)}'));
  return out;
}

/// The top of the home (owner, 24 Oct night): the owner's painting of a
/// river bank, lit by the time of day ([skyLight]: dawn, morning, noon,
/// afternoon, evening, night), with the greeting and today's three dates,
/// the bell and the photo, the temperature with the sky and the district,
/// the next prayer (in Ramadan iftar or the end of sehri), and sunrise and
/// sunset along the bottom. It fades into the page below.
class HomeHero extends StatefulWidget {
  const HomeHero({super.key});

  @override
  State<HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends State<HomeHero> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final brain = BrainScope.read(context);
      brain.refreshWeather();
      brain.refreshHolidaysAbroad().catchError((_) {});
    });
    // While the home is open: the light moves on with the clock, the place
    // follows the phone (checked every 10 min at most) and the weather is
    // fetched again when half an hour old.
    _tick = Timer.periodic(const Duration(minutes: 2), (_) {
      if (!mounted) return;
      setState(() {});
      final brain = BrainScope.read(context);
      brain.refreshPlace();
      brain.refreshWeather();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Both pictures ready before the light needs them (no day flash at night).
    final brain = BrainScope.read(context);
    final scene = sceneFor(brain.text('home_scene'), brain.services.now());
    precacheImage(AssetImage(sceneAsset(scene, night: false)), context);
    precacheImage(AssetImage(sceneAsset(scene, night: true)), context);
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static const _white = Colors.white;
  static final _soft = Colors.white.withValues(alpha: 0.86);
  static const _shade = [Shadow(color: Color(0x59000000), blurRadius: 10)];

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final now = brain.services.now();
    final place = placeNamed(brain.district);
    final sun = sunTimes(now, place);
    final hj = hijriDate(now, adjust: brain.hijriShift);
    final light = skyLight(now, sun.sunrise, sun.sunset);
    final facts = slotFacts(now, sun, hj);
    final top = MediaQuery.of(context).padding.top;
    final height = top + 318.0;
    // In the dark look the day is a little dimmer, so it sits with the page.
    final dim = (light.dim + 0.16 * C.mix * (1 - light.night)).clamp(0.0, 0.6);

    // Owner, 4 Nov: the season's painting (or the one chosen), with the
    // real moon, the weather, small movements and the special days on it.
    final scene = sceneFor(brain.text('home_scene'), now);
    final weatherOn = brain.text('scene_weather') != 'off';
    final specialOn = brain.text('scene_special') != 'off';
    Widget picture = Stack(fit: StackFit.expand, children: [
      Image.asset(sceneAsset(scene, night: false), fit: BoxFit.cover, alignment: sceneAlign, gaplessPlayback: true, excludeFromSemantics: true),
      if (light.night > 0)
        Opacity(
          opacity: light.night.clamp(0.0, 1.0),
          child: Image.asset(sceneAsset(scene, night: true), fit: BoxFit.cover, alignment: sceneAlign, gaplessPlayback: true, excludeFromSemantics: true),
        ),
      SceneLayers(
        key: const Key('home-scene'),
        scene: scene,
        night: light.night,
        phase: light.phase,
        moon: moonOf(hj),
        weather: weatherOn ? weatherKind(brain.weatherNow?.code) : '',
        special: specialOn ? specialDayOf(now, hj) : null,
        motion: brain.text('scene_motion') != 'off',
      ),
    ]);
    if (light.tintAmount > 0.01) {
      // Clipped: a colour filter's layer has no edge of its own and would tint the whole page.
      picture = ClipRect(child: ColorFiltered(colorFilter: ColorFilter.mode(light.tint.withValues(alpha: light.tintAmount), BlendMode.softLight), child: picture));
    }

    return SizedBox(
      key: Key('home-hero-${light.phase}'),
      height: height,
      child: Stack(fit: StackFit.expand, children: [
        picture,
        if (dim > 0) ColoredBox(color: Colors.black.withValues(alpha: dim)),
        // A veil at the top for the words, and the fade into the page.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, 0.42, 0.8, 1], colors: [
              Colors.black.withValues(alpha: 0.30),
              Colors.black.withValues(alpha: 0),
              C.ground.withValues(alpha: 0),
              C.ground,
            ]),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, top + 8, 20, 40),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _greeting(context, brain, now, hj),
            const SizedBox(height: 10),
            _weather(brain, sun, now),
            // Prayer, sehri, iftar only when pinned from মুসলিম টাইম (owner, 19 Nov).
            if (pinnedTimes(brain, now, sun).isNotEmpty) ...[
              const SizedBox(height: 14),
              _pinned(context, pinnedTimes(brain, now, sun)),
            ],
            const Spacer(),
            _sunRow(facts.last),
          ]),
        ),
      ]),
    );
  }

  /// "শুভ বিকেল, সাইফুল", today in three calendars, the bell and the photo.
  Widget _greeting(BuildContext context, Brain brain, DateTime now, HijriDate hj) {
    final extra = [for (final id in brain.calendars) calDate(id, now, hijriShift: brain.hijriShift)?.text].whereType<String>().toList();
    final first = brain.userName.trim().isEmpty ? '' : brain.userName.trim().split(' ').first;
    final seen = DateTime.tryParse(brain.text('notices_seen'));
    final unread = brain.noticeHistory.any((e) => !e.at.isAfter(now) && (seen == null || e.at.isAfter(seen)));
    final premium = brain.gated && brain.pro;
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => push(const CalendarScreen()),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(first.isEmpty ? helloFor(now) : '${helloFor(now)}, $first',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: display(25, weight: 600, height: 1.3, color: _white).copyWith(shadows: _shade)),
            const SizedBox(height: 2),
            Text('${weekdayName(now)}, ${bnDigits(now.day)} ${monthName(now.month)}', style: body(13.5, color: _soft).copyWith(shadows: _shade)),
            // The calendars the user chose beside the English date (owner, 19 Nov).
            if (extra.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(extra.join('  •  '), key: const Key('home-extra-dates'), maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11.5, color: _soft).copyWith(shadows: _shade)),
            ],
          ]),
        ),
      ),
      SizedBox(
        width: 44,
        height: 44,
        child: IconButton(
          key: const Key('home-notices'),
          tooltip: tr('নোটিফিকেশন'),
          onPressed: () async {
            await brain.setPref('notices_seen', now.toIso8601String());
            push(const NoticeScreen());
          },
          icon: Stack(clipBehavior: Clip.none, children: [
            const Icon(Icons.notifications_none_rounded, size: 25, color: _white, shadows: _shade),
            if (unread)
              Positioned(
                right: 1,
                top: 1,
                child: Container(
                  key: const Key('home-unread'),
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: Color(0xFFF5B841), shape: BoxShape.circle),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(width: 4),
      Tooltip(
        message: tr('প্রোফাইল'),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => goToTab(context, ShellTab.more),
          child: SizedBox(
            width: 48,
            height: 54,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
              const Padding(padding: EdgeInsets.only(top: 2), child: UserPhoto(size: 42, onDark: true)),
              if (premium)
                Positioned(
                  bottom: 0,
                  child: Container(
                    key: const Key('home-premium-badge'),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: C.green, borderRadius: BorderRadius.circular(5), border: Border.all(color: _white, width: 1.5)),
                    child: Text(tr('প্রিমিয়াম'), style: body(8.5, weight: FontWeight.w700, color: C.onAccent, height: 1.3)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    ]);
  }

  /// "৩১°  রোদ · ঢাকা / ↑৩২° ↓২৪° · অনুভূত ৩৪°" (or the district alone before the weather comes).
  Widget _weather(Brain brain, SunTimes sun, DateTime now) {
    final w = brain.weatherNow;
    final day = !now.isBefore(sun.sunrise) && now.isBefore(sun.sunset);
    if (w == null) {
      return Row(children: [
        const Icon(Icons.place_outlined, size: 18, color: _white, shadows: _shade),
        const SizedBox(width: 6),
        Flexible(child: Text(brain.placeLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(15, weight: FontWeight.w600, color: _white).copyWith(shadows: _shade))),
      ]);
    }
    final sky = day && w.code <= 1 ? tr('রোদ') : w.sky;
    // Owner, 19 Nov: a tap opens the weather page, as the date opens the calendar.
    return InkWell(
      key: const Key('home-temp'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeatherScreen())),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Text(w.short, style: display(62, weight: 400, height: 1.05, color: _white).copyWith(shadows: _shade)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$sky · ${brain.placeLabel}', maxLines: 1, overflow: TextOverflow.ellipsis, style: body(16.5, weight: FontWeight.w600, color: _white).copyWith(shadows: _shade)),
            // Arrows as icons: neither font has ↑ ↓ (they showed as boxes).
            Text.rich(
              TextSpan(children: [
                WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(Icons.arrow_upward_rounded, size: 13, color: _soft, shadows: _shade)),
                TextSpan(text: '${deg(w.max)}  '),
                WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(Icons.arrow_downward_rounded, size: 13, color: _soft, shadows: _shade)),
                TextSpan(text: '${deg(w.min)} · ${trf('অনুভূত {0}°', [degN(w.feels)])}'),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: body(12.5, color: _soft).copyWith(shadows: _shade),
            ),
          ]),
        ),
      ]),
    );
  }

  /// The times pinned from মুসলিম টাইম, each in a glass pill; a tap opens the page.
  Widget _pinned(BuildContext context, List<(IconData, String)> items) {
    Widget pill((IconData, String) x) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(x.$1, size: 18, color: _white),
            const SizedBox(width: 6),
            Text(x.$2, style: body(14, weight: FontWeight.w600, color: _white)),
          ]),
        );
    return GestureDetector(
      key: const Key('home-slot'),
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IbadahScreen())),
      child: Wrap(spacing: 8, runSpacing: 8, children: [for (final x in items) pill(x)]),
    );
  }

  /// Sunrise on the left, sunset on the right, along the river.
  Widget _sunRow(SlotFact f) {
    final style = body(12.5, weight: FontWeight.w500, color: _white).copyWith(shadows: _shade);
    return Row(children: [
      const Icon(Icons.wb_twilight_rounded, size: 17, color: _white, shadows: _shade),
      const SizedBox(width: 5),
      Text('${f.label} ${f.time}', style: style),
      const Spacer(),
      const Icon(Icons.nightlight_outlined, size: 16, color: _white, shadows: _shade),
      const SizedBox(width: 5),
      Text(f.second, style: style),
    ]);
  }
}

/// One slim line: days in a row the member kept their records, and what
/// this month left over (hidden when neither is worth saying).
class KeepGoingCard extends StatelessWidget {
  const KeepGoingCard({super.key});

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final now = brain.services.now();
    final days = keptDays(brain.data, now);
    // Without accounts the money card's "হাতে থাকল" already says it: not twice.
    final saved = cashOnHand(brain.data) != null ? savedThisMonth(brain.data, now) : 0;
    if (days < 2 && saved <= 0) return const SizedBox.shrink();
    final parts = [
      if (days >= 2) trf('টানা {0} দিন হিসাব রাখছেন', [bnDigits(days)]),
      if (saved > 0) trf('এ মাসে বাঁচল {0}', [taka(saved)]),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        key: const Key('home-keep-going'),
        onTap: () => goToTab(context, ShellTab.money),
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(children: [
          Icon(days >= 2 ? Icons.local_fire_department_rounded : Icons.savings_outlined, size: 19, color: days >= 2 ? C.orange : C.green),
          const SizedBox(width: 9),
          Expanded(child: Text(parts.join(' · '), maxLines: 2, style: body(13, weight: FontWeight.w600))),
          Icon(Icons.chevron_right_rounded, size: 18, color: C.muted),
        ]),
      ),
    );
  }
}

/// টাকার হিসাব: what is in hand, this month's in and out, পাবো / দেবো, and the week.
class _MoneyCard extends StatelessWidget {
  const _MoneyCard();

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final d = brain.data;
    final now = brain.services.now();
    final today = dayOnly(now);
    final month = monthSums(d.cash, now);
    final hand = cashOnHand(d);
    final owe = totals(d.ledger);
    final week = spendHealth(d, now);
    final weekWarn = week.hasIncome && (week.pct(week.wants) > wantCap || week.spent > week.income);
    // A pay-back day today, and the next day I have to give back.
    final dueToday = d.ledger.where((e) => e.kind == LedgerKind.lent && e.due != null && dayOnly(e.due!) == today).map((e) => e.person).toSet();
    final nextGive = (d.ledger.where((e) => e.kind == LedgerKind.borrowed && e.due != null && !dayOnly(e.due!).isBefore(today)).toList()
          ..sort((a, b) => a.due!.compareTo(b.due!)))
        .firstOrNull;
    void money() => goToTab(context, ShellTab.money);

    Widget stat(IconData icon, String label, String value, Color color) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(icon, size: 14, color: C.muted), const SizedBox(width: 4), Text(label, style: body(11.5, color: C.muted))]),
          const SizedBox(height: 4),
          Text(value, style: body(14, weight: FontWeight.w600, color: color)),
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeading(tr('টাকার হিসাব'), link: '${monthName(now.month)} · ${tr('খুলুন')}', onLink: money),
      AppCard(
        key: const Key('home-stat-spent'),
        onTap: money,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(hand != null ? tr('এখন আছে') : tr('হাতে থাকল'), style: body(11.5, color: C.muted)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: RollingAmount(value: hand ?? month.balance, format: taka, style: display(27, weight: 600, height: 1.45)),
                ),
              ]),
            ),
            const IconTile(Icons.account_balance_wallet_outlined),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            stat(Icons.south_rounded, tr('আয়'), taka(month.income), C.green),
            const SizedBox(width: 26),
            stat(Icons.north_rounded, tr('খরচ'), taka(month.expense), C.ink),
          ]),
          const SizedBox(height: 12),
          if (owe.receivable > 0 || owe.payable > 0) ...[
            const Hairline(),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(trf('পাব · {0} জনের কাছে', [bnDigits(owe.owingPeople)]), style: body(11.5, color: C.muted)),
                      Text(taka(owe.receivable), style: body(15, weight: FontWeight.w600)),
                      if (dueToday.isNotEmpty)
                        Text(trf('আজ {0} ফেরতের দিন', [dueToday.map(possessive).join(', ')]), maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11, color: C.warn)),
                    ]),
                  ),
                ),
                VerticalDivider(width: 1, thickness: 1, color: C.border),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(trf('দেব · {0} জনকে', [bnDigits(owe.owedPeople)]), style: body(11.5, color: C.muted)),
                      Text(taka(owe.payable), style: body(15, weight: FontWeight.w600, color: owe.payable > 0 ? C.warn : C.ink)),
                      if (nextGive != null) Text('${nextGive.person} · ${bnDigits(nextGive.due!.day)} ${monthName(nextGive.due!.month)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11, color: C.muted)),
                    ]),
                  ),
                ),
              ]),
            ),
          ],
          if (week.spent > 0) ...[
            const Hairline(),
            InkWell(
              key: const Key('home-spend-health'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SpendHealthScreen())),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(children: [
                  Icon(Icons.pie_chart_outline_rounded, size: 17, color: weekWarn ? C.warn : C.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      week.hasIncome
                          ? trf('এ সপ্তাহে আয়ের {0}% খরচ — শখের খাতে {1}%', [bnDigits(week.pct(week.spent)), bnDigits(week.pct(week.wants))])
                          : trf('এ সপ্তাহে খরচ {0} — কোথায় যাচ্ছে দেখুন', [taka(week.spent)]),
                      style: body(12.5, color: weekWarn ? C.warn : C.ink),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: C.muted),
                ]),
              ),
            ),
          ] else
            const SizedBox(height: 2),
        ]),
      ),
    ]);
  }
}

/// সামনের ছুটি: the lists the member keeps (owner, 19 Nov) in one, by date —
/// the profile's country, Bangladesh, any other country and the
/// international days. A chip hides or shows each; the button at the end
/// of the chips picks the lists. Always on the home.
class HomeHolidays extends StatelessWidget {
  const HomeHolidays();

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final now = brain.services.now();
    final today = dayOnly(now);
    final off = brain.holOff;
    final tokens = [...brain.holCountriesShown, if (brain.holLists.contains(holIntl)) holIntl];
    final rows = brain.homeHolidays(now);
    void cal() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CalendarScreen()));
    String label(String t) => t == holIntl ? tr('আন্তর্জাতিক') : countryName(t, short: true);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeading(tr('সামনের ছুটি'), link: tr('ক্যালেন্ডার'), onLink: cal),
      AppCard(
        key: const Key('home-holidays'),
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 6),
            child: Row(children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final t in tokens)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _HolChip(key: Key('hol-chip-$t'), label: label(t), on: !off.contains(t), onTap: () => brain.toggleHolOff(t)),
                      ),
                  ]),
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: tr('কোন কোন দেশের ছুটি দেখাবে'),
                child: InkWell(
                  key: const Key('hol-lists'),
                  customBorder: const CircleBorder(),
                  onTap: () => showHolidayLists(context),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.border)),
                    child: Icon(Icons.tune_rounded, size: 17, color: C.muted2),
                  ),
                ),
              ),
            ]),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Text(
                  tokens.every(off.contains) ? tr('সব তালিকা লুকানো — ওপরের চিপে চাপ দিয়ে দেখান।') : tr('এই দেশের ছুটির তালিকা এখনো আনা যায়নি — ইন্টারনেট চালু থাকলে নিজে আসবে।'),
                  style: body(12.5, color: C.muted)),
            ),
          for (final (i, h) in rows.indexed) ...[
            if (i > 0) const Hairline(),
            InkWell(
              onTap: cal,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Builder(builder: (context) {
                  final days = h.start.difference(today).inDays;
                  final whose = [for (final f in h.from) label(f)].join(' · ');
                  final sub = [weekdayName(h.start), if (h.days > 1) trf('টানা {0} দিন', [bnDigits(h.days)]), whose].join(' · ');
                  return Row(children: [
                    _DateBox(day: h.start.day, month: monthShort(h.start.month), outline: !h.official),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(days <= 0 && h.official ? trf('আজ ছুটি — {0}', [abroadName(h.name)]) : abroadName(h.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: body(14, weight: FontWeight.w500)),
                        const SizedBox(height: 1),
                        Row(children: [
                          Icon(h.official ? Icons.outlined_flag_rounded : Icons.public_rounded, size: 13, color: C.muted),
                          const SizedBox(width: 4),
                          Expanded(child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11.5, color: C.muted))),
                        ]),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    Counter(days > 1 ? trf('{0} দিন পর', [bnDigits(days)]) : (days == 1 ? tr('কাল') : (days == 0 ? tr('আজ') : tr('চলছে')))),
                  ]);
                }),
              ),
            ),
          ],
        ]),
      ),
    ]);
  }
}

/// A list's chip: ticked and tinted when shown, a plain outline when hidden.
class _HolChip extends StatelessWidget {
  const _HolChip({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: on ? C.greenTint : Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: on ? C.green.withValues(alpha: 0.35) : C.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (on) ...[Icon(Icons.check_rounded, size: 14, color: C.green), const SizedBox(width: 4)],
              Text(label, style: body(12.5, weight: on ? FontWeight.w600 : FontWeight.w400, color: on ? C.green : C.muted2, height: 1.2)),
            ]),
          ),
        ),
      );
}

/// কোন কোন দেশের ছুটি দেখাবে: tick the lists, add any country in the UN's
/// list by search or from the list by continent, then ঠিক আছে.
Future<void> showHolidayLists(BuildContext context) => showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _HolidayListsSheet(brain: BrainScope.of(context)),
    );

class _HolidayListsSheet extends StatefulWidget {
  const _HolidayListsSheet({required this.brain});
  final Brain brain;

  @override
  State<_HolidayListsSheet> createState() => _HolidayListsSheetState();
}

class _HolidayListsSheetState extends State<_HolidayListsSheet> {
  late final List<String> _picked = [...widget.brain.holLists];
  late final List<String> _rows;
  final _q = TextEditingController();

  String get _here => placeNamed(widget.brain.district).country;

  @override
  void initState() {
    super.initState();
    // Every list once: the profile's country, then the others, then INTL.
    _rows = [holAuto, for (final t in _picked) if (t != holAuto && t != holIntl && t != _here) t, if (_here != 'BD' && !_picked.contains('BD')) 'BD', holIntl];
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  /// The countries ticked now ('@' as the profile's country), each once.
  Set<String> get _countries => {for (final t in _picked) if (t != holIntl) t == holAuto ? _here : t};

  /// Already [holMaxCountries] countries: another one is not taken.
  bool _takes(String t) => t == holIntl || _countries.contains(t == holAuto ? _here : t) || _countries.length < holMaxCountries;

  /// Said when one more country was tried while full.
  bool _warn = false;

  void _toggle(String t) => setState(() {
        if (_picked.remove(t)) {
          _warn = false;
        } else if (_takes(t)) {
          _picked.add(t);
        } else {
          _warn = true;
        }
      });

  void _add(String cc) => setState(() {
        if (!_takes(cc)) {
          _warn = true;
          return;
        }
        if (cc == _here) {
          if (!_picked.contains(holAuto)) _picked.add(holAuto);
        } else {
          if (!_rows.contains(cc)) _rows.insert(_rows.length - 1, cc);
          if (!_picked.contains(cc)) _picked.add(cc);
        }
        _q.clear();
      });

  Widget _row(String t) {
    final (IconData icon, String title, String sub) = switch (t) {
      holAuto => (Icons.location_on_outlined, countryName(_here), trf('প্রোফাইলের লোকেশন · {0}', [widget.brain.placeLabel])),
      holIntl => (Icons.public_rounded, tr('আন্তর্জাতিক দিবস'), tr('জাতিসংঘের তালিকা থেকে')),
      'BD' => (Icons.outlined_flag_rounded, countryName('BD'), tr('নিজের দেশ')),
      _ => (Icons.outlined_flag_rounded, countryName(t), widget.brain.holMainOnly(t) ? tr('প্রধান ছুটিগুলো · জাতীয় ও ধর্মীয় দিবস') : ''),
    };
    final on = _picked.contains(t);
    return InkWell(
      key: Key('hol-row-$t'),
      onTap: () => _toggle(t),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.border)),
            child: Icon(icon, size: 18, color: C.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: body(15, weight: FontWeight.w600)),
              if (sub.isNotEmpty) Text(sub, style: body(12, color: C.muted)),
            ]),
          ),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: on ? C.green : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: on ? C.green : C.inputBorder, width: 1.6),
            ),
            child: on ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim();
    // Every country in the UN's list (owner, 20 Nov), by continent; a search
    // narrows it. The ones already above are ticked.
    final hits = q.isEmpty ? const <Country>[] : findCountries(q);
    Widget country(Country c) {
      final have = _rows.contains(c.code) || c.code == _here;
      final full = !have && !_takes(c.code);
      return InkWell(
        key: Key('hol-add-${c.code}'),
        onTap: have ? null : () => _add(c.code),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.label, style: body(15, weight: FontWeight.w500, color: have ? C.muted : C.ink)),
                Text(c.observer ? '${c.capitalLabel} · ${tr('জাতিসংঘের পর্যবেক্ষক')}' : c.capitalLabel, style: body(11.5, color: C.muted)),
              ]),
            ),
            if (have) Icon(Icons.check_rounded, size: 20, color: C.green) else Icon(Icons.add_circle_outline_rounded, size: 21, color: full ? C.muted.withValues(alpha: 0.45) : C.green),
          ]),
        ),
      );
    }

    Widget box(List<Widget> rows) => Container(
          decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(14)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [for (final (i, r) in rows.indexed) ...[if (i > 0) const Hairline(), r]]),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        // The list scrolls; ঠিক আছে stays at the foot (the list is long).
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(tr('কোন কোন দেশের ছুটি দেখাবে'), style: display(19, weight: 700)),
            const SizedBox(height: 3),
            Text(trf('একসাথে সর্বোচ্চ {0}টি দেশ · এখন {1}টি', [bnDigits(holMaxCountries), bnDigits(_countries.length)]), style: body(13, color: C.muted)),
            if (_warn)
              Container(
                key: const Key('hol-full'),
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                decoration: BoxDecoration(color: C.warnBg, border: Border.all(color: C.warnBorder), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: C.warn),
                  const SizedBox(width: 8),
                  Expanded(child: Text(trf('{0}টি দেশ হয়ে গেছে। নতুন দেশ নিতে আগে একটির টিক তুলে দিন।', [bnDigits(holMaxCountries)]), style: body(13, color: C.ink))),
                ]),
              ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(14)),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final (i, t) in _rows.indexed) ...[if (i > 0) const Hairline(), _row(t)],
              ]),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('hol-search'),
              controller: _q,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              style: body(15),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search_rounded, color: C.muted, size: 20),
                hintText: tr('দেশের নাম লিখুন — বাংলায় বা ইংরেজিতে'),
                hintStyle: body(14, color: C.muted),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: C.inputBorder)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: C.green, width: 1.6)),
              ),
            ),
            const SizedBox(height: 10),
            if (q.isNotEmpty)
              hits.isEmpty
                  ? Padding(padding: const EdgeInsets.all(14), child: Text(tr('এই নামে কোনো দেশ পাইনি।'), style: body(13, color: C.muted)))
                  : box([for (final c in hits) country(c)])
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 2, 2),
                child: Text(tr('জাতিসংঘের সব দেশ'), style: body(13.5, weight: FontWeight.w700)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
                child: Text(tr('১৯৩টি সদস্য দেশ ও ২টি পর্যবেক্ষক · মহাদেশ অনুযায়ী'), style: body(12, color: C.muted)),
              ),
              for (final k in continents.keys) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                  child: Row(children: [
                    Expanded(child: Text(continentLabel(k), style: body(12.5, weight: FontWeight.w600, color: C.muted))),
                    Text(bnDigits(countriesIn(k).length), style: body(12, color: C.muted)),
                  ]),
                ),
                box([for (final c in countriesIn(k)) country(c)]),
              ],
            ],
          ]),
        ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
        decoration: BoxDecoration(color: C.surface, border: Border(top: BorderSide(color: C.line2))),
        child: FilledButton(
              key: const Key('hol-done'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: C.green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
              onPressed: () {
                final keep = [for (final t in _rows) if (_picked.contains(t)) t];
                widget.brain.setHolLists(keep);
                Navigator.of(context).pop();
              },
              child: Text(tr('ঠিক আছে'), style: body(16, weight: FontWeight.w600, color: Colors.white)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox({required this.day, required this.month, this.outline = false});
  final int day;
  final String month;

  /// An international day: an outline, not filled (not a day off).
  final bool outline;

  @override
  Widget build(BuildContext context) => Container(
        width: 44,
        height: 46,
        decoration: BoxDecoration(color: outline ? Colors.transparent : C.surface2, borderRadius: BorderRadius.circular(12), border: outline ? Border.all(color: C.border) : null),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(bnDigits(day), style: body(17, weight: FontWeight.w700, height: 1.15)),
          Text(month, maxLines: 1, overflow: TextOverflow.clip, style: body(10.5, color: C.muted, height: 1.2)),
        ]),
      );
}

/// সব সুবিধা: every tool, always open (owner, 24 Oct night). Held and
/// dragged, the tiles go in the member's own order (owner, 29 Oct).
/// Every tool of সব সুবিধা: (key kept with the order, label, icon, open).
List<(String, String, IconData, VoidCallback)> appTools(BuildContext context) {
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    // (key kept with the order, label, icon, open)
    return <(String, String, IconData, VoidCallback)>[
      ('tasks', tr('কাজের তালিকা'), Icons.checklist_rounded, () => goToTab(context, ShellTab.diary)),
      ('reminders', trm('রিমাইন্ডার'), Icons.notifications_none_rounded, () => push(const AllTasksScreen())),
      ('money', trm('হিসাব'), Icons.account_balance_wallet_outlined, () => goToTab(context, ShellTab.money)),
      ('docs', tr('ডকুমেন্টস'), Icons.folder_outlined, () => push(const DocsScreen())),
      ('notes', trm('নোট'), Icons.description_outlined, () => push(const NotesScreen())),
      ('contacts', tr('যোগাযোগ'), Icons.person_outline_rounded, () => push(const CallsScreen())),
      ('health', tr('স্বাস্থ্য'), Icons.monitor_heart_outlined, () => push(const HealthScreen())),
      ('alarms', trm('অ্যালার্ম'), Icons.alarm_rounded, () => push(const AlarmsScreen())),
      ('vault', trm('পাসওয়ার্ড'), Icons.lock_outline_rounded, () => push(const VaultPage())),
      ('calendar', tr('ঋতুপঞ্জি'), Icons.calendar_month_outlined, () => push(const CalendarScreen())),
      ('compass', tr('মুসলিম টাইম'), Icons.mosque_outlined, () => push(const IbadahScreen())),
      ('zakat', tr('যাকাত'), Icons.volunteer_activism_outlined, () => push(const ZakatScreen())),
      ('family', tr('পরিবার'), Icons.family_restroom_rounded, () => push(const FamilyScreen())),
      if (!medicalOff) ('medicines', trm('ওষুধ'), Icons.medication_outlined, () => push(const MedicinesScreen())),
      // The Play app has no medicine pages, but a medicine reminder (owner, 13 Nov).
      if (medicalOff) ('med_reminder', tr('ওষুধের রিমাইন্ডার'), Icons.medication_outlined, () => push(const NewItemScreen(category: ItemCategory.reminder, medicine: true))),
      ('blood', trm('রক্তদান'), Icons.bloodtype_outlined, () => push(const RequestsScreen())),
      ('pro', tr('প্রিমিয়াম'), Icons.workspace_premium_outlined, () => push(const ProScreen())),
    ];
}

/// সব সুবিধা: on home all of them; on আরও (owner, 17 Nov) those the bottom
/// bar does not already have, first on the page so nothing is hidden.
class ToolsCard extends StatelessWidget {
  const ToolsCard({super.key, this.skip = const {}, this.cardKey = const Key('home-tools')});
  final Set<String> skip;
  final Key cardKey;

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final all = appTools(context);
    final saved = brain.orderOf('home_tools');
    final tools = [for (final x in inOrder(all, (x) => x.$1, saved)) if (!skip.contains(x.$1)) x];
    return AppCard(
      key: cardKey,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(children: [
        SizedBox(
          height: 50,
          child: Row(children: [
            Text(tr('সব সুবিধা'), style: body(14, weight: FontWeight.w600)),
            const SizedBox(width: 6),
            Text(trf('{0}টি', [bnDigits(tools.length)]), style: body(12, color: C.muted)),
            const Spacer(),
            if (saved.isNotEmpty)
              TextButton(
                key: const Key('home-tools-reset'),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6)),
                onPressed: () => brain.setOrder('home_tools', const []),
                child: Text(tr('আগের মতো করুন'), style: body(12, weight: FontWeight.w600, color: C.green)),
              )
            else
              Flexible(child: Text(tr('চেপে ধরে টেনে সাজান'), maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11.5, color: C.muted))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DragGrid<(String, String, IconData, VoidCallback)>(
            items: tools,
            keyOf: (x) => x.$1,
            tile: (x) => ToolTile(key: Key('tool-${x.$1}'), icon: x.$3, label: x.$2, onTap: x.$4),
            // On আরও some are left out: they keep their places, the rest fill the others.
            onReorder: (keys) {
              final full = [for (final x in inOrder(all, (x) => x.$1, saved)) x.$1];
              final it = keys.iterator;
              brain.setOrder('home_tools', [for (final k in full) skip.contains(k) ? k : (it.moveNext() ? it.current : k)]);
            },
          ),
        ),
      ]),
    );
  }
}

/// "২০–২৪ অক্টোবর", or "১৬ ডিসেম্বর".
String holidayRange(HolidayRun r) {
  if (r.days == 1) return '${bnDigits(r.start.day)} ${monthName(r.start.month)}';
  if (r.start.month == r.end.month) return '${bnDigits(r.start.day)}–${bnDigits(r.end.day)} ${monthName(r.start.month)}';
  return '${bnDigits(r.start.day)} ${monthName(r.start.month)} – ${bnDigits(r.end.day)} ${monthName(r.end.month)}';
}
