/// "কোন নোটিফিকেশন চান?" — asked once (owner, 30 Nov: daily notifications
/// annoyed some members; let them choose). Reminders and medicine always
/// ring; the rest is the member's pick, with the morning time. Everything
/// here can be changed later in আরও › নোটিফিকেশন সেটিংস.
library;

import 'package:flutter/material.dart';

import '../logic/lang.dart';
import '../services/notifications.dart' show NotificationService;
import '../state/brain.dart';
import '../ui/forms.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// The pref that says it was asked.
const noticeAskedKey = 'notice_asked';

/// Shows the choice once, on a real phone (tests use a fake notifier and
/// never see it unless they call [showNoticeChoice]).
Future<void> offerNoticeChoice(BuildContext context) async {
  final brain = BrainScope.read(context);
  if (brain.flag(noticeAskedKey) || brain.services.notifier is! NotificationService) return;
  await showNoticeChoice(context);
}

Future<void> showNoticeChoice(BuildContext context) async {
  final brain = BrainScope.read(context);
  await showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _NoticeChoice(),
  );
  // Closed either way: asked (the choices already in place stay).
  await brain.setPref(noticeAskedKey, true);
}

class _NoticeChoice extends StatefulWidget {
  const _NoticeChoice();

  @override
  State<_NoticeChoice> createState() => _NoticeChoiceState();
}

class _NoticeChoiceState extends State<_NoticeChoice> {
  late final Brain brain = BrainScope.read(context);
  late bool morning = brain.morningOn;
  late int morningAt = brain.morningTime;
  // Picked here: the member's own time; else learned from when they open the app (owner, 6 Dec).
  late bool picked = brain.morningOwn;
  late bool night = brain.nightOn;
  late bool health = brain.flag('ask_sleep', true) || brain.flag('ask_water', true);
  late bool tips = brain.flag('n_quote') || brain.flag('n_festival') || brain.flag('n_jumuah') || brain.flag('n_health');
  late bool quiet = brain.flag('quiet_on', true);

  Future<void> _save() async {
    await brain.setPref('morning_on', morning);
    if (picked) await brain.setPref('morning_at', morningAt);
    await brain.setPref('night_on', night);
    await brain.setPref('ask_sleep', health);
    await brain.setPref('ask_water', health);
    for (final k in ['n_quote', 'n_festival', 'n_jumuah', 'n_health']) {
      await brain.setPref(k, tips);
    }
    await brain.setPref('quiet_on', quiet);
    if (mounted) Navigator.pop(context);
  }

  Widget _row(IconData icon, String title, String sub, bool v, ValueChanged<bool>? on, {Widget? extra, Key? key}) => Padding(
        key: key,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, color: C.muted2, size: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: body(15, weight: FontWeight.w600)),
              Text(sub, style: body(12.5, color: C.muted, height: 1.4)),
              if (extra != null) extra,
            ]),
          ),
          Switch(value: v, onChanged: on),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('কোন নোটিফিকেশন চান?'), style: display(22, weight: 700)),
          const SizedBox(height: 4),
          Text(tr('যেটা দরকার, শুধু সেটাই আসবে। পরে আরও › নোটিফিকেশন সেটিংসে বদলাতে পারবেন।'), style: body(14, color: C.muted, height: 1.45)),
          const SizedBox(height: 14),
          Panel(
            child: Rows(children: [
              _row(Icons.alarm_rounded, tr('রিমাইন্ডার আর ওষুধ'), tr('আপনার রাখা সময়ে সবসময় বাজবে'), true, null),
              _row(Icons.wb_sunny_outlined, tr('প্রতিদিনের "আজকের দিন"'), tr('প্রতিদিন একবার: আজকের কাজ, রিমাইন্ডার, গতকালের খরচ আর আবহাওয়া'), morning,
                  (v) => setState(() => morning = v),
                  key: const Key('choice-morning'),
                  extra: morning
                      ? InkWell(
                          onTap: () async {
                            final m = await askTime(context, morningAt);
                            if (m != null) {
                              setState(() {
                                morningAt = m;
                                picked = true;
                              });
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(picked ? trf('সময়: {0} · বদলান', [minutesText(morningAt)]) : tr('সময়: আপনি সাধারণত যখন অ্যাপ খোলেন, তার একটু আগে · বদলান'), style: body(13, weight: FontWeight.w600, color: C.green)),
                          ),
                        )
                      : null),
              _row(Icons.nights_stay_outlined, tr('রাতে বাকি কাজ'), tr('শুধু কাজ বাকি থাকলে, এক চাপে কালকে সরানো যায়'), night, (v) => setState(() => night = v)),
              _row(Icons.favorite_border_rounded, tr('ঘুম আর পানির প্রশ্ন'), tr('দিনে দুবার, এক ট্যাপে উত্তর'), health, (v) => setState(() => health = v), key: const Key('choice-health')),
              _row(Icons.format_quote_rounded, tr('টিপস ও শুভেচ্ছা'), tr('অর্থ-কথা, জুমা, উৎসব, মৌসুমি স্বাস্থ্য পরামর্শ'), tips, (v) => setState(() => tips = v), key: const Key('choice-tips')),
              _row(Icons.bedtime_outlined, trf('{0} থেকে {1} চুপ', [minutesText(brain.number('quiet_from', 22 * 60)), minutesText(brain.number('quiet_to', 7 * 60))]), tr('এই সময়ে কিছু আসবে না; আপনার অ্যালার্ম আর রিমাইন্ডার ঠিকই বাজবে'), quiet, (v) => setState(() => quiet = v)),
            ]),
          ),
          const SizedBox(height: 16),
          PrimaryButton(key: const Key('choice-save'), label: tr('ঠিক আছে'), height: 50, onPressed: _save),
        ]),
      ),
    );
  }
}
