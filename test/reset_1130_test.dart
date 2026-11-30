// Owner, 30 Nov: "ব্যক্তিগত এবং ব্যবসায়ী মোড রিসেট দেওয়ার সুযোগ থাকবে …
// ইউজার চাইলে ফাইল, সেটিংস ইত্যাদি বাদ দিয়ে রিসেট দিতে পারবে। এবং গুগল
// ড্রাইভে সেভাবে নতুন ব্যাকআপ তৈরি হবে".
import 'dart:typed_data';

import 'package:digital_brain/logic/reset.dart';
import 'package:digital_brain/logic/shop_logic.dart' show bizCash;
import 'package:digital_brain/models/models.dart';
import 'package:digital_brain/services/google_account.dart';
import 'package:digital_brain/state/brain.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show Rig;
import 'pro_test.dart' show keyServer, tokenGoogle;

AppData sample() {
  final day = DateTime(2026, 11, 20);
  final taskRem = Reminder(title: 'বাজার', date: day);
  final birthdayRem = Reminder(title: 'রহিমের জন্মদিন', date: day);
  final dueRem = Reminder(title: 'করিমের টাকা', date: day);
  final custRem = Reminder(title: 'তাগাদা', date: day);
  final docRem = Reminder(title: 'পাসপোর্টের মেয়াদ', date: day);
  final bizIn = CashEntry(kind: CashKind.income, amount: 500, date: day, projectId: bizCash);
  final note = Note(title: 'নোট', files: [DocFile(id: 'note-pic', name: 'a.jpg', mime: 'image/jpeg', size: 3)]);
  final doc = Doc(title: 'পাসপোর্ট', files: [DocFile(id: 'doc-pic', name: 'p.jpg', mime: 'image/jpeg', size: 3)], reminderId: docRem.id);
  return AppData(
    tasks: [Task(title: 'বাজার', reminderId: taskRem.id)],
    reminders: [taskRem, birthdayRem, dueRem, custRem, docRem, Reminder(title: 'একা রিমাইন্ডার', date: day)],
    specialDays: [SpecialDay(person: 'রহিম', month: 1, day: 2, reminderId: birthdayRem.id)],
    ledger: [LedgerEntry(person: 'করিম', kind: LedgerKind.lent, amount: 1000, date: day, reminderId: dueRem.id)],
    cash: [CashEntry(kind: CashKind.expense, amount: 200, date: day), bizIn],
    notes: [note],
    docs: [doc],
    vault: [VaultItem(name: 'ব্যাংক')],
    contacts: [Contact(name: 'রহিম')],
    memories: [Memory(text: 'আমি শুক্রবার অফিস করি না')],
    tags: {'note:${note.id}': ['জরুরি'], 'doc:${doc.id}': ['কাগজ']},
    members: [FamilyMember(id: FamilyMember.meId, name: 'আমি'), FamilyMember(name: 'মা')],
    medicines: [Medicine(name: 'নাপা')],
    emergency: const EmergencyCard(blood: 'B+'),
    cashStart: 5000,
    trash: [
      TrashItem(kind: 'notes', title: 'পুরনো নোট', deletedAt: day, items: [('notes', Note(title: 'পুরনো').toJson())]),
      TrashItem(kind: 'vault', title: 'পুরনো পাসওয়ার্ড', deletedAt: day, items: [('vault', VaultItem(name: 'x').toJson())]),
    ],
    shop: ShopBook(
      products: [Product(name: 'চাল', buy: 60, sell: 70, stock: 25)],
      customers: [Customer(name: 'সেলিম', opening: 300, reminderId: custRem.id)],
      sales: [Sale(at: day, lines: [SaleLine(name: 'চাল', qty: 2, unit: 'কেজি', amount: 140)], cashId: bizIn.id, no: 1)],
      profile: const ShopProfile(name: 'সাইফ স্টোর'),
      start: BizStart(at: day),
    ),
  );
}

void main() {
  test('personal reset: ticked parts go, files, passwords and the business stay, with their reminders', () {
    final d = sample();
    final out = resetData(d, {ResetPart.tasks, ResetPart.money, ResetPart.notes, ResetPart.health, ResetPart.memories});
    expect(out.tasks, isEmpty);
    expect(out.notes, isEmpty);
    expect(out.ledger, isEmpty);
    expect(out.memories, isEmpty);
    expect(out.medicines, isEmpty);
    expect(out.cashStart, isNull);
    expect(out.emergency.blood, '');
    expect(out.members.map((m) => m.id), [FamilyMember.meId]);
    // The personal cash went, the business cash stayed.
    expect(out.cash.single.projectId, bizCash);
    // Kept: files, passwords, contacts, special days and the business.
    expect(out.docs.single.title, 'পাসপোর্ট');
    expect(out.vault.single.name, 'ব্যাংক');
    expect(out.contacts.single.name, 'রহিম');
    expect(out.specialDays, hasLength(1));
    expect(out.shop.sales, hasLength(1));
    expect(out.shop.products.single.stock, 25);
    // Reminders: the birthday's, the document's and the customer's stay; the to-do's, the due's and the lone one go.
    expect(out.reminders.map((r) => r.title).toSet(), {'রহিমের জন্মদিন', 'পাসপোর্টের মেয়াদ', 'তাগাদা'});
    // Tags only on what is still there; the bin keeps only what was not reset.
    expect(out.tags.keys.single, startsWith('doc:'));
    expect(out.trash.map((t) => t.kind), ['vault']);
  });

  test('nothing ticked changes nothing', () {
    final d = sample();
    expect(resetData(d, {}).toJson(), d.toJson());
  });

  test('business reset keeping products and people: the book is empty, stock and dues start at zero, personal untouched', () {
    final d = sample();
    final out = resetData(d, {ResetPart.bizBook});
    final s = out.shop;
    expect(s.sales, isEmpty);
    expect(s.start, isNull);
    expect(s.products.single.name, 'চাল');
    expect(s.products.single.sell, 70);
    expect(s.products.single.stock, 0);
    expect(s.customers.single.name, 'সেলিম');
    expect(s.customers.single.opening, 0);
    expect(s.customers.single.reminderId, isNull);
    expect(s.profile.name, 'সাইফ স্টোর');
    expect(out.cash.where((e) => e.projectId == bizCash), isEmpty);
    expect(out.cash, hasLength(1));
    // The customer's tagada reminder went; every personal thing is as it was.
    expect(out.reminders.map((r) => r.title), isNot(contains('তাগাদা')));
    expect(out.reminders, hasLength(5));
    expect(out.tasks, hasLength(1));
    expect(out.ledger, hasLength(1));
    expect(out.notes, hasLength(1));
  });

  test('a full business reset removes products, people and the shop details too', () {
    final out = resetData(sample(), {ResetPart.bizBook, ResetPart.bizProducts, ResetPart.bizPeople, ResetPart.bizProfile});
    expect(out.shop.isEmpty, isTrue);
    expect(out.notes, hasLength(1));
  });

  test('the phone: removed files are deleted, settings go back to default (language and PIN stay), and Drive gets a new backup of the reset data', () async {
    final rig = Rig(server: keyServer(), google: tokenGoogle());
    final b = rig.brain;
    await b.load();
    final drive = rig.services.drive as FakeDrive;
    expect(await b.signInGoogle(), isNull);
    b.data = sample();
    await rig.services.store.saveDocFile('note-pic', Uint8List.fromList([1, 2, 3]));
    await rig.services.store.saveDocFile('doc-pic', Uint8List.fromList([4, 5, 6]));
    await b.setUserName('সাইফ');
    await b.setEnglish(true);
    await b.services.lock.setPin('1234');
    expect(await b.startDriveBackup(), isNull);
    final old = drive.files.keys.single;

    expect(await b.resetParts({ResetPart.notes, ResetPart.settings}), isNull);
    expect(b.data.notes, isEmpty);
    expect(b.data.docs, hasLength(1));
    expect(await rig.services.store.loadDocFile('note-pic'), isNull);
    expect(await rig.services.store.loadDocFile('doc-pic'), [4, 5, 6]);
    expect(b.userName, '');
    expect(b.english, isTrue);
    expect(await b.services.lock.keys.read('pin_hash'), isNotNull);

    // One backup in Drive, the new one, and it holds the reset data.
    expect(drive.files.keys.single, isNot(old));
    final (back, files, _) = await b.openDriveBackup(drive.files.values.single.$1);
    expect(back.notes, isEmpty);
    expect(back.docs.single.title, 'পাসপোর্ট');
    expect(files.keys, contains('doc-pic'));
    expect(files.keys, isNot(contains('note-pic')));
  });
}
