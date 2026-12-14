/// The pieces of রিমাইন্ডার (owner, 14 Dec: "এপকে রিমাইন্ডার ফোকাস হতে
/// হবে"): one line for any kind of reminder, what there is to pay this week
/// and the papers running out, the "কিসের রিমাইন্ডার?" sheet, the bill and
/// paper forms and the ready list of Bangladesh's usual bills and papers.
library;

import 'package:flutter/material.dart';

import '../logic/bn.dart';
import '../logic/lang.dart';
import '../logic/pro.dart' show medicalOff;
import '../logic/reminder_hub.dart';
import '../logic/upcoming.dart';
import '../models/models.dart';
import '../state/brain.dart';
import '../ui/forms.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'docs_screen.dart' show DocsScreen;
import 'home_shell.dart';
import 'ledger_screen.dart' show MoneyPart;
import 'ledger_form_screen.dart';
import 'money_hub.dart' show SubscriptionsScreen, editSubscription, hid;
import 'new_item_screen.dart';
import 'plan_screens.dart';
import 'savings_screens.dart' show SavingsScreen;
import 'store_more_screens.dart' show ExpiryScreen;

/// Which list the রিমাইন্ডার page shows; set from Home ("মিস হয়েছে", "এই সপ্তাহে").
enum HubView { today, ahead, missed, diary }

final hubViewAsked = ValueNotifier<HubView?>(null);

/// Opens the রিমাইন্ডার tab on [v].
void openHub(BuildContext context, HubView v) {
  hubViewAsked.value = v;
  goToTab(context, ShellTab.diary);
}

(IconData, Color, Color) hubLook(HubKind k) => switch (k) {
      HubKind.task => (Icons.check_circle_outline_rounded, C.green, C.greenTint),
      HubKind.money => (Icons.payments_outlined, C.ochre, C.ochreTint),
      HubKind.doc => (Icons.description_outlined, C.blue, C.blueTint),
      HubKind.medicine => (Icons.medication_outlined, C.purple, C.purpleTint),
      HubKind.other => (Icons.event_outlined, C.teal, C.tealTint),
    };

String hubKindName(HubKind k) => switch (k) {
      HubKind.task => tr('কাজ'),
      HubKind.money => tr('টাকা'),
      HubKind.doc => tr('ডকুমেন্ট'),
      HubKind.medicine => tr('ওষুধ'),
      HubKind.other => tr('অন্যান্য'),
    };

/// Opens what a payment or a paper belongs to.
void openHubItem(BuildContext context, HubItem i) {
  void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
  final p = i.plan;
  if (p != null) {
    openPlanItem(context, p);
    return;
  }
  final u = i.due;
  if (u != null) {
    switch (u.kind) {
      case UpcomingKind.subscription:
        push(const SubscriptionsScreen());
      case UpcomingKind.installment:
        push(const SavingsScreen());
      case UpcomingKind.loan:
        goToTab(context, ShellTab.money, money: MoneyPart.loans);
    }
    return;
  }
  if (i.doc != null) push(const ExpiryScreen());
}

/// One line: the time (or the day), the kind's icon, the title and what is
/// under it, and on the right the amount, a tick or "নবায়ন".
class HubRow extends StatelessWidget {
  const HubRow({super.key, required this.item, this.showDay = false});
  final HubItem item;

  /// For সামনে and মিস: the date instead of the clock.
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final now = brain.services.now();
    final i = item;
    final (icon, fg, bg) = hubLook(i.kind);
    final t = i.plan?.task;
    final r = i.plan?.timed;
    final passed = t == null && r != null && r.repeat == Repeat.none && !r.notifyAt(now).isAfter(now);
    final done = (t?.done ?? false) || passed;
    String top, bottom;
    if (showDay) {
      top = bnDigits(i.at.day);
      bottom = monthShort(i.at.month);
    } else if (!i.allDay) {
      final w = bnTime(i.at.hour, i.at.minute).split(' ');
      top = isEn ? w.first : w.last.replaceAll('টা', '');
      bottom = isEn ? (w.length > 1 ? w.last : '') : (w.length > 1 ? w.first : '');
      if (!isEn && !top.contains(':')) top = '$top:০০';
    } else {
      top = '';
      bottom = tr('সারাদিন');
    }
    final sub = i.sub.isNotEmpty ? i.sub : [if (passed) tr('বেজেছে'), if (t != null && t.list.isNotEmpty) t.list, if (t?.note.isNotEmpty ?? false) t!.note].join(' · ');
    final amount = i.amount;
    return InkWell(
      onTap: () => openHubItem(context, i),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(
            width: 50,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (top.isNotEmpty) Text(top, maxLines: 1, style: body(15, weight: FontWeight.w700, color: done ? C.muted : C.ink, height: 1.2)),
              if (bottom.isNotEmpty) Text(bottom, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11, color: C.muted, height: 1.25)),
            ]),
          ),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 18, color: fg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: body(14.5, weight: FontWeight.w600, color: done ? C.muted : C.ink).copyWith(decoration: t?.done ?? false ? TextDecoration.lineThrough : null, decorationColor: C.muted)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11.5, color: i.kind == HubKind.money && i.at.isBefore(dayOnly(now)) ? C.red : C.muted)),
              ]),
            ),
          ),
          if (amount != null)
            Padding(padding: const EdgeInsets.only(left: 8), child: Text(hid(context, taka(amount)), style: body(14.5, weight: FontWeight.w700, color: C.ochre)))
          else if (i.doc != null)
            Padding(padding: const EdgeInsets.only(left: 8), child: SoftChip(tr('নবায়ন'), onTap: () => openHubItem(context, i)))
          else if (t != null)
            DoneCircle(done: t.done, onTap: () => brain.setTaskDone(t, !t.done))
          else
            SizedBox(width: 44, child: Icon(passed ? Icons.notifications_off_outlined : Icons.notifications_active_outlined, size: 20, color: passed ? C.muted : C.green)),
        ]),
      ),
    );
  }
}

/// "২টা মিস হয়েছে — ইন্টারনেট বিল, মায়ের ওষুধ": a tap opens মিস.
class MissedBanner extends StatelessWidget {
  const MissedBanner({super.key, required this.items});
  final List<HubItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final names = items.take(2).map((i) => i.title).join(', ');
    return Material(
      key: const Key('hub-missed'),
      color: C.warnBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: C.warnBorder)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openHub(context, HubView.missed),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(children: [
            Icon(Icons.warning_amber_rounded, size: 18, color: C.warn),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${trf('{0}টা মিস হয়েছে', [bnDigits(items.length)])} — $names',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, weight: FontWeight.w600, color: C.warn)),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: C.warn),
          ]),
        ),
      ),
    );
  }
}

/// এই সপ্তাহে দিতে হবে · মেয়াদ শেষ হচ্ছে — two small tiles under আজকের রিমাইন্ডার.
class DueTiles extends StatelessWidget {
  const DueTiles({super.key});

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final now = brain.services.now();
    final pay = payThisWeek(brain.data, now);
    final exp = expiringSoon(brain.data, now);
    if (pay.count == 0 && exp.isEmpty) return const SizedBox.shrink();
    Widget tile(Key key, String label, String big, String small, Color fg, Color bg, VoidCallback onTap) => Expanded(
          child: Material(
            key: key,
            color: bg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: fg.withValues(alpha: 0.22))),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(12, color: fg)),
                  Text(big, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(19, weight: FontWeight.w700, color: fg, height: 1.35)),
                  Text(small, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(11.5, color: C.muted)),
                ]),
              ),
            ),
          ),
        );
    final first = exp.firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          tile(const Key('home-pay-week'), tr('এই সপ্তাহে দিতে হবে'), pay.count == 0 ? tr('কিছু নেই') : hid(context, taka(pay.total)),
              pay.count == 0 ? tr('বিল যোগ করুন') : trf('{0}টা পেমেন্ট', [bnDigits(pay.count)]), C.ochre, C.ochreTint,
              () => pay.count == 0 ? editBill(context) : openHub(context, HubView.ahead)),
          const SizedBox(width: 8),
          tile(const Key('home-expiring'), tr('মেয়াদ শেষ হচ্ছে'), exp.isEmpty ? tr('কিছু নেই') : trf('{0}টা', [bnDigits(exp.length)]),
              first == null ? tr('ডকুমেন্টের মেয়াদ দিন') : '${first.title} · ${expiryLeft(first.expiry!, now)}', C.blue, C.blueTint,
              () => exp.isEmpty ? addDocExpiry(context) : Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ExpiryScreen()))),
        ]),
      ),
    );
  }
}

/// "+ রিমাইন্ডার": কিসের রিমাইন্ডার? — six kinds, say it, or the ready list.
Future<void> showReminderKinds(BuildContext context) async {
  void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
  final kinds = <(Key, IconData, Color, Color, String, String, VoidCallback)>[
    (const Key('kind-task'), Icons.check_circle_outline_rounded, C.green, C.greenTint, tr('কাজ'), tr('মিটিং, ফোন করা, কিছু আনা'), () => showAddSheet(context)),
    (const Key('kind-bill'), Icons.receipt_long_outlined, C.ochre, C.ochreTint, tr('বিল ও পেমেন্ট'), tr('বিদ্যুৎ, ভাড়া, ইন্টারনেট, ফি'), () => editBill(context)),
    (const Key('kind-installment'), Icons.account_balance_outlined, C.ochre, C.ochreTint, tr('কিস্তি ও সঞ্চয়'), tr('লোন, ডিপিএস, কিস্তি'), () => push(const SavingsScreen())),
    (const Key('kind-loan'), Icons.handshake_outlined, C.ochre, C.ochreTint, tr('ধার-দেনা'), tr('কে কবে টাকা দেবে বা পাবে'), () => push(const LedgerFormScreen())),
    (const Key('kind-doc'), Icons.description_outlined, C.blue, C.blueTint, tr('ডকুমেন্টের মেয়াদ'), tr('পাসপোর্ট, লাইসেন্স, কার্ড'), () => addDocExpiry(context)),
    (const Key('kind-med'), Icons.medication_outlined, C.purple, C.purpleTint, tr('ওষুধ'), tr('দিনে কয়বার, কতদিন'),
        () => push(NewItemScreen(category: ItemCategory.reminder, medicine: true))),
  ];
  final picked = await showAppSheet<VoidCallback>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('কিসের রিমাইন্ডার?'), style: display(20, weight: 700)),
          const SizedBox(height: 2),
          Text(tr('বেছে নিন — ২-৩টা ঘর পূরণ করলেই হবে'), style: body(13, color: C.muted)),
          const SizedBox(height: 12),
          for (var r = 0; r < kinds.length; r += 2) ...[
            if (r > 0) const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (n, k) in kinds.sublist(r, r + 2).indexed) ...[
                  if (n > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Material(
                      key: k.$1,
                      color: C.surface,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: C.border)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.pop(ctx, k.$7),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(color: k.$4, borderRadius: BorderRadius.circular(11)),
                              child: Icon(k.$2, size: 19, color: k.$3),
                            ),
                            const SizedBox(height: 8),
                            Text(k.$5, style: body(14.5, weight: FontWeight.w600)),
                            Text(k.$6, maxLines: 2, overflow: TextOverflow.ellipsis, style: body(11.5, color: C.muted, height: 1.35)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ],
          const SizedBox(height: 12),
          Material(
            color: C.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: C.border)),
            child: InkWell(
              key: const Key('kind-voice'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.pop(ctx, () => openVoice(context)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(children: [
                  Icon(Icons.mic_none_rounded, color: C.green),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr('অথবা বলুন: “রবিনের কাছে ৫ হাজার টাকার রিমাইন্ডার দাও”'), style: body(13, color: C.muted))),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: C.greenTint,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: const Key('kind-ready'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.pop(ctx, () => push(const ReadyRemindersScreen())),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(children: [
                  Icon(Icons.auto_awesome_outlined, size: 19, color: C.green),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr('তৈরি তালিকা থেকে বেছে নিন'), style: body(14, weight: FontWeight.w600))),
                  Icon(Icons.chevron_right_rounded, color: C.green),
                ]),
              ),
            ),
          ),
        ]),
      ),
    ),
  );
  picked?.call();
}

/// বিল ও পেমেন্ট: a payment that comes back (kept as a subscription), with
/// its name chosen or written. It reminds the day before and on the day.
Future<void> editBill(BuildContext context, {String? name}) => editSubscription(context, null, bill: true, title: name);

/// The usual papers with a last date.
List<String> get paperNames => [
      tr('পাসপোর্ট'),
      tr('ড্রাইভিং লাইসেন্স'),
      tr('ট্রেড লাইসেন্স'),
      tr('গাড়ির ট্যাক্স টোকেন'),
      tr('গাড়ির ফিটনেস'),
      tr('বীমা'),
      tr('ব্যাংক কার্ড'),
      tr('ভিসা'),
    ];

/// ডকুমেন্টের মেয়াদ: a paper's name and last date, kept in ডকুমেন্টস. It
/// reminds 3 months, 1 month and a week before, and on the day.
Future<void> addDocExpiry(BuildContext context, {String? name}) async {
  final brain = BrainScope.read(context);
  final now = brain.services.now();
  final title = TextEditingController(text: name ?? '');
  DateTime? expiry;
  final ok = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('ডকুমেন্টের মেয়াদ'), style: display(20, weight: 700)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in paperNames) ChoiceChip(label: Text(t), selected: title.text == t, onSelected: (_) => set(() => title.text = t)),
            ]),
            FieldLabel(tr('কোন ডকুমেন্ট')),
            TextField(key: const Key('docx-name'), textCapitalization: TextCapitalization.sentences, controller: title, onChanged: (_) => set(() {}), decoration: InputDecoration(hintText: tr('যেমন: পাসপোর্ট'))),
            FieldLabel(tr('মেয়াদ শেষ হবে')),
            OutlinedButton.icon(
              key: const Key('docx-date'),
              onPressed: () async {
                final p = await showDatePicker(context: ctx, initialDate: expiry ?? DateTime(now.year + 1, now.month, now.day), firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 20));
                if (p != null) set(() => expiry = p);
              },
              icon: const Icon(Icons.event_outlined),
              label: Text(expiry == null ? tr('তারিখ বাছুন') : fullDate(expiry!)),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: C.greenTint, borderRadius: BorderRadius.circular(12)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.notifications_active_outlined, size: 18, color: C.green),
                const SizedBox(width: 8),
                Expanded(child: Text(tr('মনে করাবে: ৩ মাস আগে, ১ মাস আগে, ১ সপ্তাহ আগে আর মেয়াদের দিন। ছবি পরে ডকুমেন্টস থেকে যোগ করতে পারবেন।'), style: body(12.5, height: 1.5))),
              ]),
            ),
            const SizedBox(height: 14),
            PrimaryButton(label: tr('রাখুন'), onPressed: title.text.trim().isEmpty || expiry == null ? null : () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    ),
  );
  final t = title.text.trim();
  title.dispose();
  if (ok != true || t.isEmpty || expiry == null) return;
  // The same paper already kept (by name): its date is set there.
  final old = brain.data.docs.where((x) => x.title.trim() == t).firstOrNull;
  final low = t.toLowerCase();
  final folder = t.contains('পাসপোর্ট') || low.contains('passport')
      ? 'পাসপোর্ট'
      : (t.contains('লাইসেন্স') || t.contains('গাড়ি') || low.contains('licen') || low.contains('car') || low.contains('vehicle') ? 'গাড়ি ও লাইসেন্স' : 'অন্যান্য');
  final doc = old ?? Doc(title: t, folder: folder);
  if (old == null) await brain.saveDoc(doc);
  await brain.setDocExpiry(doc, expiry);
  if (context.mounted) toast(context, trf('{0} — মেয়াদের আগে মনে করাব', [t]));
}

/// তৈরি তালিকা: Bangladesh's usual bills and papers; each opens its form, filled in.
class ReadyRemindersScreen extends StatelessWidget {
  const ReadyRemindersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final d = brain.data;
    bool haveBill(String n) => d.subscriptions.any((s) => s.name.trim() == n);
    bool havePaper(String n) => d.docs.any((x) => x.title.trim() == n && x.expiry != null);
    final bills = <(String, IconData)>[
      (tr('বিদ্যুৎ বিল'), Icons.bolt_outlined),
      (tr('গ্যাস বিল'), Icons.local_fire_department_outlined),
      (tr('পানির বিল'), Icons.water_drop_outlined),
      (tr('বাড়িভাড়া'), Icons.home_outlined),
      (tr('ইন্টারনেট'), Icons.wifi_rounded),
      (tr('স্কুল/কোচিং ফি'), Icons.school_outlined),
      (tr('ক্রেডিট কার্ড বিল'), Icons.credit_card_outlined),
      (tr('মোবাইল রিচার্জ'), Icons.phone_android_outlined),
    ];
    Widget row(Key key, String name, IconData icon, Color fg, Color bg, String sub, bool have, VoidCallback add) => ListTile(
          key: key,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: Icon(icon, size: 19, color: fg)),
          title: Text(name, style: body(14.5, weight: FontWeight.w600)),
          subtitle: Text(have ? tr('রাখা আছে') : sub, style: body(12, color: have ? C.green : C.muted)),
          trailing: have ? Icon(Icons.check_circle_rounded, color: C.green) : SoftChip(tr('যোগ করুন'), onTap: add),
          onTap: have ? null : add,
        );
    Widget box(List<Widget> rows) => Panel(
          child: Column(children: [
            for (final (i, r) in rows.indexed) ...[if (i > 0) const Hairline(), r],
          ]),
        );
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          TopBar(title: tr('তৈরি তালিকা')),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
              Text(tr('যেগুলো আপনার আছে, “যোগ করুন” চাপুন — টাকা আর তারিখ দিলেই হবে।'), style: body(13, color: C.muted, height: 1.5)),
              const SizedBox(height: 14),
              SectionTitle(tr('ঘরের বিল ও পেমেন্ট')),
              box([
                for (final (n, ic) in bills)
                  row(Key('ready-$n'), n, ic, C.ochre, C.ochreTint, tr('প্রতি মাসে · আগের দিন ও শেষ দিনে মনে করাবে'), haveBill(n), () => editBill(context, name: n)),
              ]),
              const SizedBox(height: 18),
              SectionTitle(tr('কাগজপত্রের মেয়াদ')),
              box([
                for (final n in paperNames)
                  row(Key('ready-$n'), n, Icons.badge_outlined, C.blue, C.blueTint, tr('৩ মাস, ১ মাস, ১ সপ্তাহ আগে মনে করাবে'), havePaper(n), () => addDocExpiry(context, name: n)),
              ]),
              const SizedBox(height: 18),
              SectionTitle(tr('আরও')),
              box([
                row(const Key('ready-installment'), tr('ডিপিএস / লোনের কিস্তি'), Icons.account_balance_outlined, C.ochre, C.ochreTint, tr('কিস্তির আগের দিন মনে করাবে'), false,
                    () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SavingsScreen()))),
                if (!medicalOff)
                  row(const Key('ready-med'), tr('ওষুধ খাওয়া'), Icons.medication_outlined, C.purple, C.purpleTint, tr('দিনে যতবার খেতে হয়'), false,
                      () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => NewItemScreen(category: ItemCategory.reminder, medicine: true)))),
                row(const Key('ready-docs'), tr('ডকুমেন্টস'), Icons.folder_outlined, C.blue, C.blueTint, tr('ছবি তুলে রাখুন, মেয়াদ নিজেই পড়ে নেবে'), false,
                    () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DocsScreen()))),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The রিমাইন্ডার page's own list for আজ, সামনে or মিস, in [kind] only (null = all).
List<Widget> hubList(BuildContext context, Hub hub, HubView view, HubKind? kind) {
  final brain = BrainScope.of(context);
  final now = brain.services.now();
  final today = dayOnly(now);
  final all = switch (view) { HubView.today => hub.today, HubView.ahead => hub.ahead, _ => hub.missed };
  final items = [for (final i in all) if (kind == null || i.kind == kind) i];
  Widget box(List<HubItem> list, {bool showDay = false}) => Panel(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(children: [
          for (final (n, i) in list.indexed) ...[if (n > 0) const Hairline(), HubRow(item: i, showDay: showDay)],
        ]),
      );
  Widget label(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 8), child: Text(t, style: body(12, weight: FontWeight.w600, color: C.muted)));
  if (items.isEmpty) {
    final text = switch (view) {
      HubView.today => tr('আজ কিছু নেই। নিচের “রিমাইন্ডার” চাপুন, বা বলুন — যেমন “কাল সকাল ১০টায় মিটিং মনে করিয়ে দিও”।'),
      HubView.ahead => tr('সামনের ৩০ দিনে কিছু রাখা নেই।'),
      _ => tr('কিছু মিস হয়নি।'),
    };
    return [const SizedBox(height: 12), Panel(padding: const EdgeInsets.all(16), child: Text(text, style: body(13.5, color: C.muted, height: 1.5)))];
  }
  final out = <Widget>[];
  if (view == HubView.ahead) {
    final pay = payThisWeek(brain.data, now);
    if (pay.count > 0 && (kind == null || kind == HubKind.money)) {
      out.add(const SizedBox(height: 12));
      out.add(Panel(
        color: C.ochreTint,
        borderColor: C.ochre.withValues(alpha: 0.25),
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('এই সপ্তাহে দিতে হবে'), style: body(12.5, color: C.ochre)),
          Text(hid(context, taka(pay.total)), style: body(26, weight: FontWeight.w700, color: C.ochre, height: 1.3)),
          Text(trf('{0}টা পেমেন্ট', [bnDigits(pay.count)]), style: body(12, color: C.muted)),
        ]),
      ));
    }
    // By day: কাল, this week, this month, later.
    final groups = <String, List<HubItem>>{};
    for (final i in items) {
      final n = dayOnly(i.at).difference(today).inDays;
      final g = n <= 1 ? tr('কাল') : (n <= 7 ? tr('এই সপ্তাহে') : (n <= 31 ? tr('এই মাসে') : tr('পরে')));
      (groups[g] ??= []).add(i);
    }
    for (final e in groups.entries) {
      out
        ..add(label(e.key))
        ..add(box(e.value, showDay: true));
    }
    return out;
  }
  if (view == HubView.missed) return [label(tr('সময় পেরিয়ে গেছে')), box(items, showDay: true)];
  final timed = items.where((i) => !i.allDay).toList();
  final morning = timed.where((i) => i.at.hour < 12).toList();
  final later = timed.where((i) => i.at.hour >= 12).toList();
  final day = items.where((i) => i.allDay).toList();
  if (morning.isNotEmpty) out..add(label(tr('সকাল')))..add(box(morning));
  if (later.isNotEmpty) out..add(label(tr('দুপুর থেকে রাত')))..add(box(later));
  if (day.isNotEmpty) out..add(label(tr('সারাদিন')))..add(box(day));
  return out;
}

/// The chips that narrow the list to one kind.
class HubKindChips extends StatelessWidget {
  const HubKindChips({super.key, required this.value, required this.onChanged});
  final HubKind? value;
  final ValueChanged<HubKind?> onChanged;

  @override
  Widget build(BuildContext context) {
    final kinds = <HubKind?>[null, HubKind.task, HubKind.money, HubKind.doc, if (!medicalOff) HubKind.medicine];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final k in kinds) ...[
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              key: Key('hub-kind-${k?.name ?? 'all'}'),
              avatar: k == null ? null : Icon(hubLook(k).$1, size: 16),
              label: Text(k == null ? tr('সব') : hubKindName(k)),
              selected: value == k,
              onSelected: (_) => onChanged(k),
            ),
          ),
        ],
      ]),
    );
  }
}
