/// রিমাইন্ডার (owner, 14 Dec: "এপকে রিমাইন্ডার ফোকাস হতে হবে"): every
/// kind of reminder in one list — to-dos and timed reminders, money to pay
/// (bills and subscriptions, instalments, loans to give back), papers that
/// run out, and medicine — split into আজ, সামনে and মিস.
///
/// Also the money and paper notifications, which never fall under the daily
/// cap of the assistant's nudges: a bill or a passport is a reminder.
library;

import '../models/models.dart';
import '../services/notifications.dart';
import 'bn.dart';
import 'day_plan.dart';
import 'lang.dart';
import 'upcoming.dart';

enum HubKind { task, money, doc, medicine, other }

/// One line on the রিমাইন্ডার page or Home's আজকের রিমাইন্ডার.
class HubItem {
  HubItem({required this.kind, required this.title, required this.at, this.allDay = false, this.plan, this.due, this.doc, this.sub = ''});
  final HubKind kind;
  final String title;

  /// When: the ring's time, or the day (with [allDay]).
  final DateTime at;
  final bool allDay;

  /// The to-do or reminder behind it.
  final PlanItem? plan;

  /// The payment behind it.
  final Upcoming? due;

  /// The paper behind it.
  final Doc? doc;

  /// A short line under the title ("কাল শেষ দিন", "১ মাস বাকি").
  final String sub;

  int? get amount => due?.amount;
}

class Hub {
  Hub(this.today, this.ahead, this.missed);
  final List<HubItem> today;
  final List<HubItem> ahead;
  final List<HubItem> missed;
}

/// What a reminder is about, from what it belongs to.
Map<String, HubKind> reminderKinds(AppData d) => {
      for (final m in d.medicines) for (final id in m.reminderIds) id: HubKind.medicine,
      for (final x in d.docs) if (x.reminderId != null) x.reminderId!: HubKind.doc,
      for (final i in d.installments) if (i.reminderId != null) i.reminderId!: HubKind.money,
      for (final e in d.ledger) if (e.reminderId != null) e.reminderId!: HubKind.money,
      for (final h in d.habits) if (h.reminderId != null) h.reminderId!: HubKind.other,
      for (final s in d.specialDays) if (s.reminderId != null) s.reminderId!: HubKind.other,
    };

final _billWords = RegExp(r'বিল|ভাড়া|ফি\b|কিস্তি|রিচার্জ|ইএমআই|টাকা|bill|rent|fee|emi', caseSensitive: false);

HubKind _kindOf(PlanItem i, Map<String, HubKind> kinds) {
  final r = i.timed;
  final k = r == null ? null : kinds[r.id];
  if (k != null) return k;
  if (i.task == null && r != null && _billWords.hasMatch(r.title)) return HubKind.money;
  return HubKind.task;
}

/// "আজ", "কাল", "৩ দিন পর", "২ দিন আগে".
String daysText(DateTime day, DateTime now) {
  final n = dayOnly(day).difference(dayOnly(now)).inDays;
  if (n == 0) return tr('আজ');
  if (n == 1) return tr('কাল');
  if (n == -1) return tr('গতকাল');
  return n > 0 ? trf('{0} দিন পর', [bnDigits(n)]) : trf('{0} দিন আগে', [bnDigits(-n)]);
}

/// "১ মাস বাকি", "১২ দিন বাকি", "মেয়াদ শেষ".
String expiryLeft(DateTime exp, DateTime now) {
  final n = dayOnly(exp).difference(dayOnly(now)).inDays;
  if (n < 0) return tr('মেয়াদ শেষ');
  if (n == 0) return tr('আজ শেষ দিন');
  if (n >= 28 && n < 365) return trf('{0} মাস বাকি', [bnDigits((n / 30).round())]);
  return trf('{0} দিন বাকি', [bnDigits(n)]);
}

String _dueSub(Upcoming u, DateTime now) {
  final kind = switch (u.kind) {
    UpcomingKind.subscription => tr('বিল'),
    UpcomingKind.installment => tr('কিস্তি'),
    UpcomingKind.loan => tr('ধার শোধ'),
  };
  final n = dayOnly(u.date).difference(dayOnly(now)).inDays;
  final when = n == 1 ? tr('কাল শেষ দিন') : (n == 0 ? tr('আজ শেষ দিন') : daysText(u.date, now));
  return '$kind · $when';
}

/// আজ, সামনে (the next [days] days) and মিস — each soonest first.
Hub hubOf(AppData d, DateTime now, {int days = 30}) {
  final today = dayOnly(now);
  final until = today.add(Duration(days: days));
  final plan = planOf(d, now);
  final kinds = reminderKinds(d);
  // Payments are listed from their own records, so the reminders made for an
  // instalment or a loan are not listed a second time; papers the same.
  bool own(PlanItem i) {
    final k = i.timed == null ? null : kinds[i.timed!.id];
    return !(i.task == null && (k == HubKind.doc || (k == HubKind.money && i.reminder != null && kinds.containsKey(i.reminder!.id))));
  }

  HubItem fromPlan(PlanItem i, {String sub = ''}) =>
      HubItem(kind: _kindOf(i, kinds), title: i.title, at: i.sort, allDay: i.timed == null, plan: i, sub: sub);

  final todayL = <HubItem>[for (final i in joinTaskReminders(plan.today)) if (own(i)) fromPlan(i)];
  final aheadL = <HubItem>[for (final i in plan.ahead) if (own(i) && !i.sort.isAfter(until.add(const Duration(days: 1)))) fromPlan(i)];
  final missedL = <HubItem>[for (final i in plan.overdue) if (own(i)) fromPlan(i, sub: tr('সময় পেরিয়ে গেছে'))];

  for (final u in upcomingCosts(d, now, days: days)) {
    final day = dayOnly(u.date);
    final item = HubItem(kind: HubKind.money, title: u.title, at: day, allDay: true, due: u, sub: _dueSub(u, now));
    if (day.isBefore(today)) {
      missedL.add(HubItem(kind: HubKind.money, title: u.title, at: day, allDay: true, due: u, sub: trf('{0} — এখনো দেওয়া হয়নি', [shortDate(day)])));
    } else if (day == today || day == today.add(const Duration(days: 1))) {
      // Tomorrow's last day is today's job.
      todayL.add(item);
    } else {
      aheadL.add(item);
    }
  }

  for (final x in d.docs) {
    final exp = x.expiry;
    if (exp == null) continue;
    final day = dayOnly(exp);
    final left = day.difference(today).inDays;
    if (left < -60) continue;
    final item = HubItem(kind: HubKind.doc, title: trf('{0}-এর মেয়াদ', [x.title]), at: day, allDay: true, doc: x, sub: '${expiryLeft(exp, now)} · ${shortDate(day)}');
    if (left < 0) {
      missedL.add(item);
    } else if (left <= 30) {
      todayL.add(item);
    } else if (left <= 120) {
      aheadL.add(item);
    }
  }

  int timed(HubItem a, HubItem b) {
    // The whole-day ones (papers, payments, to-dos) after the timed ones of the day.
    final da = dayOnly(a.at), db = dayOnly(b.at);
    if (da != db) return da.compareTo(db);
    if (a.allDay != b.allDay) return a.allDay ? 1 : -1;
    return a.at.compareTo(b.at);
  }

  todayL.sort((a, b) {
    if (a.allDay != b.allDay) return a.allDay ? 1 : -1;
    return a.at.compareTo(b.at);
  });
  aheadL.sort(timed);
  missedL.sort((a, b) => b.at.compareTo(a.at));
  return Hub(todayL, aheadL, missedL);
}

/// What there is to pay in the next seven days (today included).
({int total, int count}) payThisWeek(AppData d, DateTime now) {
  final today = dayOnly(now);
  var total = 0, count = 0;
  for (final u in upcomingCosts(d, now, days: 7)) {
    if (dayOnly(u.date).isBefore(today)) continue;
    total += u.amount;
    count++;
  }
  return (total: total, count: count);
}

/// Papers that run out in the next [days] days (or ran out in the last 30).
List<Doc> expiringSoon(AppData d, DateTime now, {int days = 60}) {
  final today = dayOnly(now);
  final out = [
    for (final x in d.docs)
      if (x.expiry != null && dayOnly(x.expiry!).difference(today).inDays <= days && dayOnly(x.expiry!).difference(today).inDays >= -30) x,
  ]..sort((a, b) => a.expiry!.compareTo(b.expiry!));
  return out;
}

// ── Notifications ──

/// A bill or subscription to pay (its id after the tag). "পরিশোধ করেছি" on it pays it.
const nudgePay = 'nudge:pay:';

/// A paper running out, 3 months and a week ahead (its id after the tag).
const nudgeExp = 'nudge:exp:';

/// The button on a payment's notification.
const payAction = 'pay:paid';

DateTime _morning(DateTime day, [int hour = 9]) => DateTime(day.year, day.month, day.day, hour);

/// The money and paper notifications. They are reminders, not nudges: no
/// daily cap and no spacing drops them (owner, 14 Dec).
List<PlannedNotice> dueNotices(AppData d, DateTime now) {
  final out = <PlannedNotice>[];
  final until = dayOnly(now).add(const Duration(days: 62));
  for (final s in d.subscriptions) {
    if (s.paused) continue;
    var at = dayOnly(s.next);
    for (var n = 0; n < 3 && !at.isAfter(until); n++, at = dayOnly(s.after(at))) {
      final money = s.amount > 0 ? '${taka(s.amount)} · ' : '';
      final before = _morning(at.subtract(const Duration(days: 1)));
      if (before.isAfter(now)) {
        out.add(PlannedNotice(
          id: stableId('$nudgePay${s.id}:${dayKey(at)}:pre'),
          at: before,
          title: trf('কাল {0} দেওয়ার শেষ দিন', [s.name]),
          body: '$money${weekdayName(at)}, ${shortDate(at)}',
          reminderId: '$nudgePay${s.id}',
          gentle: true,
          asks: [(payAction, tr('পরিশোধ করেছি'))],
        ));
      }
      final on = _morning(at);
      if (on.isAfter(now)) {
        out.add(PlannedNotice(
          id: stableId('$nudgePay${s.id}:${dayKey(at)}'),
          at: on,
          title: trf('আজ {0} দেওয়ার দিন', [s.name]),
          body: '$money${tr('দিয়ে থাকলে “পরিশোধ করেছি” চাপুন, খরচে উঠে যাবে।')}',
          reminderId: '$nudgePay${s.id}',
          gentle: true,
          asks: [(payAction, tr('পরিশোধ করেছি'))],
        ));
      }
    }
  }
  // Papers: three months and one week ahead (a month ahead and the day itself are the paper's own reminder).
  for (final x in d.docs) {
    final exp = x.expiry;
    if (exp == null) continue;
    for (final (days, title) in [
      (91, trf('{0}-এর মেয়াদ আর ৩ মাস আছে', [x.title])),
      (7, trf('{0}-এর মেয়াদ আর ১ সপ্তাহ আছে', [x.title])),
    ]) {
      final at = _morning(dayOnly(exp).subtract(Duration(days: days)), 10);
      if (!at.isAfter(now)) continue;
      out.add(PlannedNotice(
        id: stableId('$nudgeExp${x.id}:$days'),
        at: at,
        title: title,
        body: trf('{0}-এ শেষ হবে। নবায়নের কাজ এখনই শুরু করুন।', [fullDate(exp)]),
        reminderId: '$nudgeExp${x.id}',
        gentle: true,
      ));
    }
  }
  return out;
}
