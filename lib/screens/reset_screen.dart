import 'package:flutter/material.dart';

import '../logic/bn.dart';
import '../logic/lang.dart';
import '../logic/reset.dart';
import '../state/brain.dart';
import '../ui/pin.dart' show verifyUser;
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// আরও › রিসেট (owner, 30 Nov): ব্যক্তিগত or ব্যবসায়ী মোড started again.
/// The member ticks what goes (files, passwords, settings stay unless they
/// tick them); after it, Google Drive gets a new backup of what is left.
class ResetScreen extends StatefulWidget {
  const ResetScreen({super.key, this.business = false});

  /// Opens on the ব্যবসা side (from the business আরও).
  final bool business;

  @override
  State<ResetScreen> createState() => _ResetScreenState();
}

class _ResetScreenState extends State<ResetScreen> {
  late bool _biz = widget.business;
  final Set<ResetPart> _picked = {...ResetPart.preset};
  bool _busy = false;

  static (String, String, IconData, Color, Color) _about(ResetPart p) => switch (p) {
        ResetPart.tasks => (tr('কাজ ও রিমাইন্ডার'), tr('কাজ, রিমাইন্ডার, অ্যালার্ম, অভ্যাস'), Icons.checklist_rounded, C.green, C.greenTint),
        ResetPart.money => (tr('টাকার হিসাব'), tr('আয়-ব্যয়, ধার-দেনা, আলাদা হিসাব, সঞ্চয়, কিস্তি, যাকাত'), Icons.account_balance_wallet_outlined, C.ochre, C.ochreTint),
        ResetPart.notes => (tr('নোট'), tr('সব নোট ও তার ছবি'), Icons.sticky_note_2_outlined, C.purple, C.purpleTint),
        ResetPart.health => (tr('স্বাস্থ্য ও ওষুধ'), tr('ওষুধ, মাপজোখ, টিকা, পরিবারের সদস্য, জরুরি কার্ড'), Icons.favorite_border_rounded, C.red, C.roseTint),
        ResetPart.contacts => (tr('যোগাযোগ'), tr('অ্যাপে রাখা নাম-নম্বর (ফোনের কন্টাক্ট থাকবে)'), Icons.call_outlined, C.blue, C.blueTint),
        ResetPart.specialDays => (tr('বিশেষ দিন'), tr('জন্মদিন, বিবাহবার্ষিকী'), Icons.cake_outlined, C.orange, C.orangeTint),
        ResetPart.memories => (tr('সহকারীর মনে রাখা কথা'), tr('মনে রাখা কথা ও আগের চ্যাট'), Icons.psychology_outlined, C.teal, C.tealTint),
        ResetPart.files => (tr('ফাইল ও ডকুমেন্ট'), tr('আমার ফাইল, ব্যাংক কার্ড, ব্যাংক একাউন্ট'), Icons.folder_copy_outlined, C.blue, C.blueTint),
        ResetPart.vault => (tr('পাসওয়ার্ড'), tr('রাখা সব পাসওয়ার্ড ও পিন'), Icons.lock_outline_rounded, C.teal, C.tealTint),
        ResetPart.settings => (tr('সেটিংস ও প্রোফাইল'), tr('নাম, ছবি, থিম, সহকারী ও নোটিফিকেশনের সেটিংস (ভাষা ও অ্যাপের পিন থাকবে)'), Icons.tune_rounded, C.muted2, C.surface2),
        ResetPart.bizBook => (tr('ব্যবসার সব লেনদেন'), tr('বিক্রি, মেমো, কেনা, খরচ, ক্যাশ বই, ঋণ, মাল ফেরত, শুরুর হিসাব'), Icons.receipt_long_outlined, C.green, C.greenTint),
        ResetPart.bizProducts => (tr('পণ্যের তালিকা'), tr('না দিলে নাম ও দাম থাকবে, স্টক শূন্য থেকে শুরু'), Icons.inventory_2_outlined, C.ochre, C.ochreTint),
        ResetPart.bizPeople => (tr('গ্রাহক ও সাপ্লায়ার'), tr('না দিলে নাম-নম্বর থাকবে, বাকি শূন্য থেকে শুরু'), Icons.groups_outlined, C.blue, C.blueTint),
        ResetPart.bizProfile => (tr('দোকানের নাম, মেমো ও লোগো'), tr('মেমোতে যা ছাপা হয়'), Icons.storefront_outlined, C.purple, C.purpleTint),
      };

  List<ResetPart> get _parts => _biz ? ResetPart.shop : ResetPart.personal;

  /// What this side resets (the business book always, with a business reset).
  Set<ResetPart> get _chosen => {for (final p in _parts) if (_picked.contains(p) || p == ResetPart.bizBook) p};

  Future<void> _go() async {
    final brain = BrainScope.read(context);
    final chosen = _chosen;
    if (chosen.isEmpty) return;
    final goes = [for (final p in _parts) if (chosen.contains(p)) _about(p).$1].join(', ');
    final stays = [for (final p in _parts) if (!chosen.contains(p)) _about(p).$1].join(', ');
    final drive = brain.driveOn && brain.signedIn;
    final ok = await confirmDialog(
      context,
      title: _biz ? tr('ব্যবসা রিসেট করবেন?') : tr('ব্যক্তিগত মোড রিসেট করবেন?'),
      text: [
        trf('মুছে যাবে: {0}।', [goes]),
        if (stays.isNotEmpty) trf('থাকবে: {0}।', [stays]),
        drive ? tr('এরপর Google Drive-এ নতুন ব্যাকআপ হবে, আগের ব্যাকআপ তার বদলে মুছে যাবে। মুছে যাওয়া তথ্য আর ফেরত আনা যাবে না।') : tr('মুছে যাওয়া তথ্য আর ফেরত আনা যাবে না।'),
      ].join('\n\n'),
      yes: tr('রিসেট করুন'),
      danger: true,
    );
    if (!ok || !mounted) return;
    if (!await verifyUser(context, reason: tr('রিসেট করতে যাচাই করুন'))) return;
    setState(() => _busy = true);
    String? err;
    try {
      err = await brain.resetParts(chosen);
    } catch (e) {
      err = '$e';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    toast(
      context,
      !drive
          ? tr('রিসেট হয়েছে।')
          : err == null
              ? tr('রিসেট হয়েছে। Google Drive-এ নতুন ব্যাকআপও হয়ে গেছে।')
              : trf('রিসেট হয়েছে, কিন্তু Drive-এ ব্যাকআপ হয়নি: {0}', [err]),
    );
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _row(Brain brain, ResetPart p) {
    final (title, sub, icon, fg, bg) = _about(p);
    final locked = p == ResetPart.bizBook;
    final on = locked || _picked.contains(p);
    final n = resetCount(brain.data, p);
    void flip() => setState(() => on ? _picked.remove(p) : _picked.add(p));
    return _Line(
      key: Key('reset-${p.name}'),
      icon: icon,
      fg: fg,
      bg: bg,
      title: n > 0 && p != ResetPart.bizProfile ? '$title · ${bnDigits(n)}' : title,
      subtitle: locked ? '$sub · ${tr('ব্যবসা রিসেটে এটা সব সময় মুছে যায়')}' : sub,
      trailing: Checkbox(value: on, onChanged: locked || _busy ? null : (_) => flip(), activeColor: C.red),
      onTap: locked || _busy ? null : flip,
    );
  }

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final drive = brain.driveOn && brain.signedIn;
    final chosen = _chosen;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          TopBar(title: tr('রিসেট')),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
              SegTabs<bool>(
                key: const Key('reset-side'),
                items: [(false, tr('ব্যক্তিগত মোড')), (true, tr('ব্যবসায়ী মোড'))],
                value: _biz,
                onChanged: (v) => setState(() => _biz = v),
              ),
              const SizedBox(height: 12),
              InfoBanner(
                text: _biz
                    ? tr('ব্যবসার হিসাব শূন্য থেকে শুরু হবে, শুরুর প্রশ্নগুলো আবার আসবে। ব্যক্তিগত মোডের কিছু বদলাবে না।')
                    : tr('যেগুলোতে টিক দেবেন সেগুলো মুছে যাবে। টিক না দেওয়াগুলো যেমন আছে থাকবে। ব্যবসার হিসাবে হাত পড়বে না।'),
                icon: Icons.restart_alt_rounded,
                fg: C.orangeDark,
                iconColor: C.orange,
                bg: C.orangeTint,
              ),
              SectionTitle(tr('কী কী রিসেট করবেন')),
              Panel(child: Rows(children: [for (final p in _parts) _row(brain, p)])),
              SectionTitle(tr('রিসেটের পর ব্যাকআপ')),
              Panel(
                child: _Line(
                  key: const Key('reset-drive'),
                  icon: drive ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                  fg: drive ? C.blue : C.muted,
                  bg: drive ? C.blueTint : C.surface2,
                  title: drive ? tr('Google Drive-এ নতুন ব্যাকআপ হবে') : tr('Google Drive ব্যাকআপ চালু নেই'),
                  subtitle: drive ? trf('{0} · আগের ব্যাকআপের বদলে রিসেটের পরেরটা থাকবে', [brain.googleEmail]) : tr('চালু থাকলে রিসেটের পরের তথ্য দিয়েই নতুন ব্যাকআপ হতো'),
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                key: const Key('reset-go'),
                label: _busy ? tr('রিসেট হচ্ছে…') : (_biz ? tr('ব্যবসা রিসেট করুন') : trf('{0}টি রিসেট করুন', [bnDigits(chosen.length)])),
                icon: Icons.restart_alt_rounded,
                color: C.red,
                onPressed: _busy || chosen.isEmpty ? null : _go,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A row whose explanation may take two lines (ListRow keeps it to one).
class _Line extends StatelessWidget {
  const _Line({super.key, required this.icon, required this.fg, required this.bg, required this.title, required this.subtitle, this.trailing, this.onTap});
  final IconData icon;
  final Color fg, bg;
  final String title, subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          child: Row(children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(11)), child: Icon(icon, color: fg, size: 20)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: body(14.5, weight: FontWeight.w500)),
                Text(subtitle, style: body(12, color: C.muted, height: 1.4)),
              ]),
            ),
            if (trailing != null) trailing!,
          ]),
        ),
      );
}
