/// The small "keep going" line on Home (owner, 30 Nov): a reason to open the
/// app that is the member's own — days in a row they kept their records, and
/// what this month left over — instead of more notifications.
library;

import '../models/models.dart';
import 'cash.dart';

/// The days on which the member wrote something down: money, a to-do done,
/// a habit ticked.
Set<String> keptOn(AppData d) => {
      for (final e in d.cash) if (e.projectId == null) dayKey(e.date),
      for (final t in d.tasks) if (t.done && t.doneAt != null) dayKey(t.doneAt!),
      for (final h in d.habits) ...h.done,
    };

/// Days in a row up to today (or up to yesterday, while today has nothing yet).
int keptDays(AppData d, DateTime now) {
  final days = keptOn(d);
  var day = DateTime(now.year, now.month, now.day);
  if (!days.contains(dayKey(day))) day = day.subtract(const Duration(days: 1));
  var n = 0;
  while (days.contains(dayKey(day)) && n < 3650) {
    n++;
    day = day.subtract(const Duration(days: 1));
  }
  return n;
}

/// What this month's income left after this month's spending (0 when nothing,
/// no income written, or more spent than came in).
int savedThisMonth(AppData d, DateTime now) {
  final m = monthSums(d.cash, now);
  return m.income > 0 && m.income > m.expense ? m.income - m.expense : 0;
}
