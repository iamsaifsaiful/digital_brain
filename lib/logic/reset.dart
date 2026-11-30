// রিসেট (owner, 30 Nov): ব্যক্তিগত or ব্যবসায়ী মোড started again, with the
// member choosing what goes ("ইউজার চাইলে ফাইল, সেটিংস ইত্যাদি বাদ দিয়ে
// রিসেট দিতে পারবে"). Pure: the data in, the data after the reset out.

import 'dart:convert';

import '../models/extras.dart' show FamilyMember;
import '../models/models.dart';
import 'shop_logic.dart' show bizCash;

/// One thing the member can reset.
enum ResetPart {
  // ব্যক্তিগত
  tasks,
  money,
  notes,
  health,
  contacts,
  specialDays,
  memories,
  files,
  vault,
  settings,
  // ব্যবসা: the book (sales, buying, cash, loans, the start) always goes;
  // the products, the people and the shop's own details may stay.
  bizBook,
  bizProducts,
  bizPeople,
  bizProfile;

  bool get business => index >= ResetPart.bizBook.index;

  static const personal = [tasks, money, notes, health, contacts, specialDays, memories, files, vault, settings];
  static const shop = [bizBook, bizProducts, bizPeople, bizProfile];

  /// Ticked when the page opens: the member's records go, what they keep
  /// for a long time (files, passwords, settings, the shop's name) stays.
  static const preset = {tasks, money, notes, health, specialDays, memories, bizBook, bizProducts, bizPeople};
}

/// How many things [part] would remove from [d] (for the page).
int resetCount(AppData d, ResetPart part) {
  final s = d.shop;
  return switch (part) {
    ResetPart.tasks => d.tasks.length + d.reminders.length + d.habits.length,
    ResetPart.money => d.cash.where((e) => e.projectId != bizCash).length + d.ledger.length + d.projects.length + d.accounts.length + d.goals.length + d.installments.length + d.subscriptions.length,
    ResetPart.notes => d.notes.length,
    ResetPart.health => d.health.length + d.medicines.length + d.members.where((m) => !m.isMe).length,
    ResetPart.contacts => d.contacts.length,
    ResetPart.specialDays => d.specialDays.length,
    ResetPart.memories => d.memories.length,
    ResetPart.files => d.docs.length + d.cards.length + d.bankAccounts.length,
    ResetPart.vault => d.vault.length,
    ResetPart.settings => 0,
    ResetPart.bizBook => s.sales.length + s.purchases.length + s.collections.length + s.payouts.length + s.customerReturns.length + s.supplierReturns.length + s.loans.length + s.ownerMoves.length + s.orders.length + d.cash.where((e) => e.projectId == bizCash).length,
    ResetPart.bizProducts => s.products.length,
    ResetPart.bizPeople => s.customers.length + s.dealers.length,
    ResetPart.bizProfile => s.profile.isEmpty ? 0 : 1,
  };
}

/// The trash kinds that go with [part] (what was deleted from it earlier).
const _trashKinds = <ResetPart, Set<String>>{
  ResetPart.tasks: {'tasks', 'reminders', 'habits'},
  ResetPart.money: {'ledger', 'projects', 'goals', 'installments', 'subscriptions'},
  ResetPart.notes: {'notes'},
  ResetPart.health: {'health', 'medicines'},
  ResetPart.contacts: {'contacts'},
  ResetPart.specialDays: {'specialDays'},
  ResetPart.memories: {'memories'},
  ResetPart.files: {'docs', 'cards', 'bankAccounts'},
  ResetPart.vault: {'vault'},
  ResetPart.bizProducts: {'product'},
  ResetPart.bizPeople: {'customer', 'dealer'},
};

typedef _J = Map<String, Object?>;

/// [d] after resetting [parts]. Whatever is not in [parts] stays exactly as
/// it was, except what only pointed at removed things: their reminders,
/// tags and recycle-bin entries go too, and a kept product's stock or a
/// kept customer's old due starts again at zero (the business starts anew).
AppData resetData(AppData d, Set<ResetPart> parts) {
  if (parts.isEmpty) return d;
  final j = (jsonDecode(jsonEncode(d.toJson())) as Map).cast<String, Object?>();
  List<_J> list(_J m, String k) => [for (final x in (m[k] as List?) ?? const []) if (x is Map) x.cast<String, Object?>()];
  bool has(ResetPart p) => parts.contains(p);
  final gone = <_J>[]; // removed things, for the reminders they held
  void drop(_J m, String k, [bool Function(_J)? which]) {
    final all = list(m, k);
    final out = [for (final x in all) if (which == null || which(x)) x];
    gone.addAll(out);
    m[k] = [for (final x in all) if (!(which == null || which(x))) x];
  }

  // ── ব্যক্তিগত ──
  if (has(ResetPart.tasks)) {
    drop(j, 'tasks');
    drop(j, 'habits');
    // Reminders: all of them, except ones a kept thing rings with (a
    // special day, a due date, a customer's tagada) — handled below.
    j['_allReminders'] = true;
  }
  if (has(ResetPart.money)) {
    drop(j, 'cash', (e) => e['projectId'] != bizCash);
    for (final k in ['ledger', 'projects', 'accounts', 'transfers', 'goals', 'installments', 'subscriptions', 'shops', 'receipts']) {
      drop(j, k);
    }
    for (final k in ['zakat', 'cashOffset', 'cashSetAt', 'cashStart', 'notInMain']) {
      j.remove(k);
    }
  }
  if (has(ResetPart.notes)) drop(j, 'notes');
  if (has(ResetPart.health)) {
    drop(j, 'health');
    drop(j, 'medicines');
    drop(j, 'members', (m) => m['id'] != FamilyMember.meId);
    j.remove('vaccines');
    j.remove('emergency');
  }
  if (has(ResetPart.contacts)) drop(j, 'contacts');
  if (has(ResetPart.specialDays)) drop(j, 'specialDays');
  if (has(ResetPart.memories)) drop(j, 'memories');
  if (has(ResetPart.files)) {
    drop(j, 'docs');
    drop(j, 'cards');
    drop(j, 'bankAccounts');
    j.remove('ownDocFolders');
  }
  if (has(ResetPart.vault)) drop(j, 'vault');

  // ── ব্যবসা ──
  final shop = ((j['shop'] as Map?) ?? const {}).cast<String, Object?>();
  final anyBiz = parts.any((p) => p.business);
  if (anyBiz) {
    // The book always goes with a business reset: what was sold, bought,
    // paid and borrowed, and the start (so the first questions come again).
    for (final k in ['sales', 'purchases', 'collections', 'payouts', 'customerReturns', 'supplierReturns', 'loans', 'loanMoves', 'ownerMoves', 'adjusts', 'orders']) {
      drop(shop, k);
    }
    shop.remove('start');
    final bizIds = {for (final e in list(j, 'cash')) if (e['projectId'] == bizCash) e['id']};
    drop(j, 'cash', (e) => e['projectId'] == bizCash || (e['linkId'] != null && bizIds.contains(e['linkId'])));
    if (has(ResetPart.bizProducts)) {
      drop(shop, 'products');
    } else {
      shop['products'] = [for (final p in list(shop, 'products')) {...p}..remove('stock')];
    }
    if (has(ResetPart.bizPeople)) {
      drop(shop, 'customers');
      drop(shop, 'dealers');
    } else {
      for (final k in ['customers', 'dealers']) {
        shop[k] = [
          for (final c in list(shop, k))
            {...c}
              ..remove('opening')
              ..remove('dueDay')
              ..remove('lastSent')
              ..also((m) {
                final r = m.remove('reminderId');
                if (r != null) gone.add({'reminderId': r});
              })
        ];
      }
    }
    if (has(ResetPart.bizProfile)) shop.remove('profile');
    j['shop'] = shop;
  }

  // The recycle bin: what was deleted earlier from a part that was reset.
  final kinds = {for (final p in parts) ...?_trashKinds[p]};
  j['trash'] = [
    for (final t in list(j, 'trash'))
      if (!kinds.contains(t['kind']) && !(t['kind'] == 'cash' && _trashCashGone(t, has(ResetPart.money), anyBiz))) t
  ];

  // Reminders: the ones only removed things rang with go, the rest stay.
  final kept = <String>{};
  _reminderRefs({...j}..remove('reminders'), kept);
  final removed = <String>{};
  for (final g in gone) {
    _reminderRefs(g, removed);
  }
  final allRem = j.remove('_allReminders') == true;
  drop(j, 'reminders', (r) => !kept.contains(r['id']) && (allRem || removed.contains(r['id'])));

  // Tags on things that are gone.
  final ids = <String>{
    for (final k in ['notes', 'docs', 'contacts']) for (final x in list(j, k)) '${x['id']}',
  };
  final tags = ((j['tags'] as Map?) ?? const {}).cast<String, Object?>();
  tags.removeWhere((k, _) {
    final i = k.indexOf(':');
    return i > 0 && !ids.contains(k.substring(i + 1));
  });
  j['tags'] = tags;

  return AppData.fromJson(j);
}

/// A deleted আয়-ব্যয় entry in the bin goes with the side it belonged to.
bool _trashCashGone(_J t, bool money, bool biz) {
  final items = (t['items'] as List?) ?? const [];
  final first = items.isEmpty || items.first is! Map ? null : ((items.first as Map)['j'] as Map?);
  final isBiz = first?['projectId'] == bizCash;
  return isBiz ? biz : money;
}

/// Every reminder id in [x] (under reminderId / reminderIds, at any depth).
void _reminderRefs(Object? x, Set<String> out) {
  if (x is Map) {
    for (final e in x.entries) {
      if (e.key == 'reminderId' && e.value is String) {
        out.add(e.value as String);
      } else if (e.key == 'reminderIds' && e.value is List) {
        out.addAll([for (final v in e.value as List) if (v is String) v]);
      } else {
        _reminderRefs(e.value, out);
      }
    }
  } else if (x is List) {
    for (final v in x) {
      _reminderRefs(v, out);
    }
  }
}

extension _Also<T> on T {
  T also(void Function(T) f) {
    f(this);
    return this;
  }
}
