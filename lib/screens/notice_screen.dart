/// নোটিফিকেশন: what is coming in the next days and what already came —
/// reminders, the assistant's summaries and nudges, and messages from us.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../logic/bn.dart';
import '../logic/lang.dart';
import '../logic/notice_log.dart';
import '../logic/server_notices.dart';
import '../state/brain.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'notification_settings.dart';

/// A short Bangla name for a notification's kind.
String noticeKindLabel(String kind) {
  if (kind == 'reminder') return tr('রিমাইন্ডার');
  if (kind == 'reminder_early') return tr('আগাম রিমাইন্ডার');
  if (kind == 'server' || kind == 'push' || kind == 'news' || kind == 'update') return tr('My Assistant থেকে');
  if (kind.startsWith('brief:morning')) return tr('সকালের সারাংশ');
  if (kind.startsWith('brief:night') || kind.startsWith('brief:')) return tr('দিনের সারাংশ');
  return switch (kind) {
    'pro' => tr('প্রিমিয়াম'),
    'blood' => tr('রক্তদান'),
    'family' || 'family_item' => tr('পরিবার'),
    'feedback' => tr('মতামতের উত্তর'),
    'heir_claim' => tr('উত্তরাধিকার'),
    _ => tr('সহকারী'),
  };
}

IconData _icon(String kind) {
  if (kind == 'reminder') return Icons.alarm_rounded;
  if (kind == 'reminder_early') return Icons.schedule_rounded;
  if (kind.startsWith('brief:morning')) return Icons.wb_sunny_outlined;
  if (kind.startsWith('brief:')) return Icons.nights_stay_outlined;
  return switch (kind) {
    'server' || 'push' || 'news' || 'update' || 'pro' => Icons.campaign_outlined,
    'blood' => Icons.bloodtype_outlined,
    'family' || 'family_item' || 'heir_claim' => Icons.family_restroom_rounded,
    'feedback' => Icons.forum_outlined,
    _ => Icons.lightbulb_outline_rounded,
  };
}

/// One notification to show in full: a row of the list, or the one the
/// member tapped in the phone's notification panel (owner, 30 Nov: after
/// the lock, that notification opens first, to be read in full).
class OpenNotice {
  const OpenNotice({required this.at, required this.title, this.body = '', this.kind = 'server', this.link = ''});
  final DateTime at;
  final String title;
  final String body;
  final String kind;

  /// A web address to open ('' = none; addresses written in [body] are tappable too).
  final String link;
}

typedef _Row = OpenNotice;

class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key, this.open});

  /// Shown in full as soon as the page opens.
  final OpenNotice? open;

  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  /// Owner, 18 Nov: what already came first, what is coming on the next tab.
  int _tab = 1;
  List<PushRecord> _pushes = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen());
    BrainScope.read(context).pushLog().then((p) {
      if (mounted) setState(() => _pushes = p);
    }).catchError((_) {});
    final o = widget.open;
    if (o != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(o, BrainScope.read(context).services.now());
      });
    }
  }

  late final Brain _brain = BrainScope.read(context);

  /// Looked at: the bell's dot on Home goes (owner, 6 Dec), however the page
  /// was opened — the bell, আরও, or a tapped notification.
  void _markSeen() => _brain.setPref('notices_seen', _brain.services.now().toIso8601String()).catchError((_) {});

  @override
  void dispose() {
    // What came while the page was open was seen too (after the frame: no rebuilds mid-teardown).
    Future.microtask(_markSeen);
    super.dispose();
  }

  Future<void> _go(String link) async {
    final url = link.startsWith('http') ? link : 'https://$link';
    final u = Uri.tryParse(url);
    if (u == null) return;
    final ok = await BrainScope.read(context).services.launcher.openUrl(u);
    if (!ok && mounted) toast(context, tr('লিংকটা খোলা গেল না'));
  }

  /// [text] with its web addresses tappable.
  Widget _linked(String text) {
    final style = body(16, height: 1.55);
    final links = linksIn(text);
    if (links.isEmpty) return Text(text, style: style);
    final spans = <InlineSpan>[];
    var rest = text;
    for (final l in links) {
      final i = rest.indexOf(l);
      if (i < 0) continue;
      if (i > 0) spans.add(TextSpan(text: rest.substring(0, i)));
      spans.add(TextSpan(
        text: l,
        style: style.copyWith(color: C.blue, decoration: TextDecoration.underline, fontWeight: FontWeight.w600),
        recognizer: TapGestureRecognizer()..onTap = () => _go(l),
      ));
      rest = rest.substring(i + l.length);
    }
    if (rest.isNotEmpty) spans.add(TextSpan(text: rest));
    return Text.rich(TextSpan(style: style, children: spans), key: const Key('notice-linked'));
  }

  /// A notification opened: the whole message in a box.
  Future<void> _open(_Row r, DateTime now) async {
    final reminder = r.kind.startsWith('reminder');
    // The address the admin gave, else the first one written in the message.
    final link = r.link.isNotEmpty ? r.link : linksIn(r.body).firstOrNull ?? '';
    final fg = reminder ? C.orange : C.blue;
    final bg = reminder ? C.orangeTint : C.blueTint;
    await showAppSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              key: const Key('notice-box'),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: fg.withValues(alpha: 0.25))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(14)),
                    child: Icon(_icon(r.kind), color: fg, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(noticeKindLabel(r.kind), style: body(13, weight: FontWeight.w600, color: fg)),
                      Text('${relativeDay(r.at, now)} · ${bnTime(r.at.hour, r.at.minute)}', style: body(13, color: C.muted)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                Text(r.title.isEmpty ? noticeKindLabel(r.kind) : r.title, style: display(20, weight: 700, height: 1.3)),
                if (r.body.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _linked(r.body.trim()),
                ],
              ]),
            ),
            const SizedBox(height: 14),
            if (link.isNotEmpty) ...[
              PrimaryButton(key: const Key('notice-link'), label: tr('লিংক খুলুন'), icon: Icons.open_in_new_rounded, height: 48, onPressed: () => _go(link)),
              const SizedBox(height: 8),
              SecondaryButton(label: tr('ঠিক আছে'), onPressed: () => Navigator.pop(ctx)),
            ] else
              PrimaryButton(label: tr('ঠিক আছে'), height: 48, onPressed: () => Navigator.pop(ctx)),
          ]),
        ),
      ),
    );
  }

  List<Widget> _list(List<_Row> rows, DateTime now, bool coming, Brain brain) {
    final children = <Widget>[];
    var day = DateTime(0);
    var group = <Widget>[];
    void flush() {
      if (group.isEmpty) return;
      final rel = relativeDay(day, now);
      children
        ..add(SectionTitle(rel == shortDate(day) ? '${weekdayName(day)}, ${shortDate(day)}' : rel))
        ..add(Panel(child: Rows(children: group)))
        ..add(const SizedBox(height: 12));
      group = <Widget>[];
    }

    for (final r in rows.take(200)) {
      final d = dayOnly(r.at);
      if (day != d) {
        flush();
        day = d;
      }
      group.add(ListRow(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: r.kind.startsWith('reminder') ? C.orangeTint : C.blueTint, borderRadius: BorderRadius.circular(12)),
          child: Icon(_icon(r.kind), color: r.kind.startsWith('reminder') ? C.orange : C.blue, size: 20),
        ),
        title: r.title.isEmpty ? noticeKindLabel(r.kind) : r.title,
        subtitle: [noticeKindLabel(r.kind), if (r.body.trim().isNotEmpty) r.body.trim()].join(' · '),
        trailing: Text(bnTime(r.at.hour, r.at.minute), style: body(13, color: C.muted)),
        onTap: () => _open(r, now),
      ));
    }
    flush();
    return [
      if (coming && brain.scheduleFailed)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Panel(
            padding: const EdgeInsets.all(14),
            child: Text(tr('ফোন রিমাইন্ডার রাখতে দিচ্ছে না — নোটিফিকেশনের অনুমতি দেখুন।'), style: body(14, color: C.orange)),
          ),
        ),
      if (rows.isEmpty)
        EmptyState(
          icon: Icons.notifications_none_rounded,
          title: coming ? tr('সামনের ৭ দিনে কোনো নোটিফিকেশন নেই') : tr('এখনো কোনো নোটিফিকেশন আসেনি'),
          text: coming ? tr('রিমাইন্ডার রাখলে বা সারাংশ চালু করলে এখানে দেখাবে — কখন কোনটা আসবে।') : tr('যেগুলোর সময় হয়ে গেছে, সেগুলো এখানে থাকবে ৩০ দিন।'),
        )
      else
        ...children,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final brain = BrainScope.of(context);
    final now = brain.services.now();
    _Row row(NoticeEvent e) => _Row(at: e.at, title: e.title, body: e.body, kind: e.kind, link: serverNoticeFor(e.tag, brain.serverNoticeList)?.link ?? '');
    final coming = [for (final e in brain.noticePlan) if (e.at.isAfter(now)) row(e)];
    final came = <_Row>[
      for (final e in brain.noticeHistory) if (!e.at.isAfter(now)) row(e),
      // Plan items whose time came since the last look.
      for (final e in brain.noticePlan) if (!e.at.isAfter(now)) row(e),
      for (final p in _pushes)
        if (p.status == 'sent') _Row(at: p.at, title: p.title, body: p.body, kind: p.kind, link: p.link),
    ]..sort((a, b) => b.at.compareTo(a.at));

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          TopBar(title: tr('নোটিফিকেশন প্যানেল'), trailing: [
            IconButton(
              tooltip: tr('নোটিফিকেশন সেটিংস'),
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationSettingsScreen())),
            ),
          ]),
          // Swiped like the other pages' tabs.
          Expanded(
            child: TabPages<int>(
              items: [(1, tr('আগে এসেছে')), (0, trf('আসছে ({0})', [bnDigits(coming.length)]))],
              value: _tab,
              onChanged: (v) => setState(() => _tab = v),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              page: (t) => _list(t == 0 ? coming : came, now, t == 0, brain),
            ),
          ),
        ]),
      ),
    );
  }
}
