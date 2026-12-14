import 'dart:async';

import '../logic/app_stats.dart';
import 'package:flutter/material.dart';

import '../state/brain.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart' show SwipeSwitch;
import 'assistant_bar.dart';
import 'chat_home.dart';
import 'diary_screen.dart';
import 'home_page.dart';
import 'ledger_screen.dart';
import 'store_screen.dart';
import 'more_screen.dart' show MoreScreen;
import 'biz/biz_customers.dart';
import 'biz/biz_home.dart';
import 'biz/biz_sales.dart';
import 'biz/biz_stock.dart';
import 'notice_choice.dart' show offerNoticeChoice;
import 'update_screen.dart' show offerUpdate;
import '../logic/lang.dart';

/// হোম · দিনলিপি · হিসাব · সংরক্ষণ · আরও — an organiser, with the
/// assistant's box and mic at the bottom of every page. আরও holds the
/// settings, requests, Pro and feedback.
/// The bottom tabs. In business mode the pages are the shop's (owner, 23 Nov:
/// হোম → স্টক → বিক্রয় → গ্রাহক → আরও; diary = বিক্রয়, store = স্টক,
/// people = গ্রাহক; money is not used there).
enum ShellTab { home, diary, money, store, more, people }

/// The tabs in their order for the mode.
List<ShellTab> shellTabs(bool business) => business
    ? const [ShellTab.home, ShellTab.store, ShellTab.diary, ShellTab.people, ShellTab.more]
    : const [ShellTab.home, ShellTab.diary, ShellTab.money, ShellTab.store, ShellTab.more];

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  /// The open shell, so a page can switch tabs ([goToTab]).
  static HomeShellState? current;

  ShellTab _tab = ShellTab.home;
  ShellTab get tabNow => _tab;
  final _money = GlobalKey<MoneyScreenState>();

  @override
  void initState() {
    super.initState();
    current = this;
    // The recogniser starts in the background, so the first mic tap listens at once.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) BrainScope.read(context).services.voice.warmUp();
      // A newer version on Google Play: its page, once per opening (update_screen.dart).
      if (mounted) {
        offerUpdate(context).whenComplete(() {
          // Which notifications to get, asked once (owner, 30 Nov).
          if (mounted) offerNoticeChoice(context);
        });
      }
    });
  }

  @override
  void dispose() {
    if (current == this) current = null;
    _retire();
    _pages.dispose();
    super.dispose();
  }

  /// The tabs side by side: a swipe drags the page along with the finger.
  PageController _pages = PageController();

  /// [slide]: moved there with the pages sliding (a swipe that went past an
  /// inner tab's end); a tap on the bottom bar jumps.
  List<ShellTab> get _order => shellTabs(BrainScope.read(context).businessMode);

  /// Where [t] sits now (a tab the mode does not have goes home).
  int _at(ShellTab t) {
    final i = _order.indexOf(t);
    return i < 0 ? 0 : i;
  }

  void go(ShellTab t, {MoneyPart? money, bool slide = false}) {
    if (!_order.contains(t)) t = ShellTab.home;
    setState(() => _tab = t);
    final i = _at(t);
    if (_pages.hasClients && (_pages.page?.round() ?? -1) != i) {
      if (slide) {
        _pages.animateToPage(i, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
      } else {
        _pages.jumpToPage(i);
      }
    }
    if (money != null) WidgetsBinding.instance.addPostFrameCallback((_) => _money.currentState?.show(money));
  }

  /// The mode the pages were last laid out for: switching it moves the
  /// pages so the same tab stays in view (আরও is 5th in one, 6th in the other).
  bool? _laidOutFor;

  /// The last mode's controller, kept while its pages fade out.
  PageController? _old;
  Timer? _oldTimer;

  void _retire() {
    _oldTimer?.cancel();
    _oldTimer = null;
    _old?.dispose();
    _old = null;
  }

  @override
  Widget build(BuildContext context) {
    // কোম্পানির পরিসংখ্যান: which tab was opened today (the tab's name only).
    if (!BrainScope.of(context).businessMode) {
      final part = const {ShellTab.diary: 'diary', ShellTab.money: 'money', ShellTab.store: 'files'}[_tab];
      if (part != null) AppStats.open(part);
    }
    final business = BrainScope.of(context).businessMode;
    if (_laidOutFor != null && _laidOutFor != business) {
      // Owner, 7 Nov: switching the mode jerked (a frame of the wrong page,
      // then a jump). Now the new set of pages starts on the same tab with
      // its own controller and fades in over the old one.
      if (!shellTabs(business).contains(_tab)) _tab = ShellTab.home;
      _retire();
      _old = _pages;
      _pages = PageController(initialPage: shellTabs(business).indexOf(_tab));
      _oldTimer = Timer(const Duration(milliseconds: 800), _retire);
    }
    _laidOutFor = business;
    return PopScope(
      canPop: _tab == ShellTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) go(ShellTab.home);
      },
      child: Scaffold(
        body: Column(children: [
          Expanded(
            // Swiping across the page moves to the next (or previous) tab.
            // A page with tabs of its own takes the swipe first and hands it
            // on here at its last tab ([SwipeSwitch] without gestures).
            child: SwipeSwitch(
              key: const Key('shell-swipe'),
              gestures: false,
              onStep: (step) {
                final i = _at(_tab) + step;
                if (i < 0 || i >= _order.length) return false;
                go(_order[i], slide: true);
                return true;
              },
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: PageView(
                key: ValueKey('pages-$business'),
                controller: _pages,
                onPageChanged: (i) {
                  if (_at(_tab) != i && i < _order.length) setState(() => _tab = _order[i]);
                },
                // ব্যবসায়ী মোড (owner, 6 Nov): the same five places, the shop's own pages.
                children: BrainScope.of(context).businessMode
                    ? [
                        const _Kept(BizHome(), key: ValueKey('biz-home')),
                        const _Kept(SafeArea(bottom: false, child: BizStock()), key: ValueKey('biz-stock')),
                        const _Kept(SafeArea(bottom: false, child: BizSales()), key: ValueKey('biz-sales')),
                        const _Kept(SafeArea(bottom: false, child: BizCustomers()), key: ValueKey('biz-customers')),
                        // The same key in both modes: আরও stays as it was when the mode switches.
                        const _Kept(SafeArea(bottom: false, child: MoreScreen()), key: ValueKey('more')),
                      ]
                    : [
                        const _Kept(HomePage(), key: ValueKey('home')),
                        const _Kept(SafeArea(bottom: false, child: DiaryScreen()), key: ValueKey('diary')),
                        _Kept(SafeArea(bottom: false, child: MoneyScreen(key: _money)), key: const ValueKey('money')),
                        const _Kept(SafeArea(bottom: false, child: StoreScreen()), key: ValueKey('store')),
                        const _Kept(SafeArea(bottom: false, child: MoreScreen()), key: ValueKey('more')),
                      ],
              ),
              ),
            ),
          ),
          // One box for every page: find, save or ask; the mic beside it.
          // (Easy mode has its own big buttons.) In the body, so it rides above the keyboard.
          if ((!BrainScope.of(context).easyMode || _tab != ShellTab.home) && _tab != ShellTab.more)
            AssistantBar(
              questions: _tab == ShellTab.home && !BrainScope.of(context).businessMode,
            ),
        ]),
        bottomNavigationBar: _Nav(current: _tab, onTab: go, pages: _pages),
      ),
    );
  }
}

/// Switch the bottom tab from anywhere (e.g. a home shortcut).
void goToTab(BuildContext context, ShellTab t, {MoneyPart? money}) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  HomeShellState.current?.go(t, money: money);
}

/// The assistant, listening.
void openVoice(BuildContext context) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const ChatHome(listen: true)));
}

/// The assistant, ready to type.
void openAssistant(BuildContext context) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const ChatHome()));
}

/// The assistant with the list of earlier conversations open.
void openPastChats(BuildContext context) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const ChatHome(showPast: true)));
}

/// Something typed on another page: the assistant answers it.
void openChatWith(BuildContext context, String text) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => ChatHome(firstMessage: text)));
}

/// A page opened from a shortcut (আমি, সব তথ্য…), with a way back above its title.
class MenuPage extends StatelessWidget {
  const MenuPage({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 0, 0),
                child: IconButton(
                  tooltip: tr('ফিরে যান'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.chevron_left_rounded, size: 30, color: C.ink),
                ),
              ),
            ),
            Expanded(child: child),
          ]),
        ),
      );
}

class _Nav extends StatelessWidget {
  const _Nav({required this.current, required this.onTab, required this.pages});
  final ShellTab current;
  final void Function(ShellTab) onTab;

  /// The tab pages: the highlight slides along with them while swiping.
  final PageController pages;

  @override
  Widget build(BuildContext context) {
    final unread = BrainScope.of(context).feedbackUnread > 0;
    final tabs = BrainScope.of(context).businessMode
        ? const [
            (ShellTab.home, Icons.home_outlined, 'হোম'),
            (ShellTab.store, Icons.inventory_2_outlined, 'স্টক'),
            (ShellTab.diary, Icons.shopping_cart_outlined, 'বিক্রয়'),
            (ShellTab.people, Icons.people_outline_rounded, 'গ্রাহক'),
            (ShellTab.more, Icons.menu_rounded, 'আরও'),
          ]
        : const [
            (ShellTab.home, Icons.home_outlined, 'হোম'),
            (ShellTab.diary, Icons.notifications_none_rounded, 'রিমাইন্ডার'),
            (ShellTab.money, Icons.account_balance_wallet_outlined, 'হিসাব'),
            (ShellTab.store, Icons.inventory_2_outlined, 'আমার ফাইল'),
            (ShellTab.more, Icons.menu_rounded, 'আরও'),
          ];
    // The composer above has the top hairline on the pages that show it.
    final bare = current == ShellTab.more || (BrainScope.of(context).easyMode && current == ShellTab.home);
    return Container(
      decoration: BoxDecoration(color: C.surface, border: bare ? Border(top: BorderSide(color: C.border)) : null),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: AnimatedBuilder(
            animation: pages,
            builder: (context, _) {
              // Where the pages are now (between two tabs while swiping).
              final here = tabs.indexWhere((x) => x.$1 == current).toDouble();
              final at = pages.hasClients && pages.position.haveDimensions ? (pages.page ?? here) : here;
              return Row(children: [
                for (final (i, (t, icon, label)) in tabs.indexed)
                  () {
                    // 1 on its own tab, fading to 0 one tab away.
                    final near = (1 - (at - i).abs()).clamp(0.0, 1.0);
                    final color = Color.lerp(C.muted, C.green, near)!;
                    return Expanded(
                      child: Semantics(
                        selected: t == current,
                        button: true,
                        label: trm(label),
                        excludeSemantics: true,
                        child: InkWell(
                          highlightColor: Colors.transparent,
                          onTap: () => onTab(t),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Container(
                              width: 48,
                              height: 28,
                              decoration: BoxDecoration(color: C.greenTint.withValues(alpha: near), borderRadius: BorderRadius.circular(10)),
                              child: Badge(
                                isLabelVisible: t == ShellTab.more && unread,
                                smallSize: 8,
                                child: Icon(icon, size: 22, color: color),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(trm(label), style: body(11, weight: near > 0.5 ? FontWeight.w600 : FontWeight.w400, color: color, height: 1.2)),
                          ]),
                        ),
                      ),
                    );
                  }(),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

/// A tab page kept alive while another is shown (its scroll place and state stay).
class _Kept extends StatefulWidget {
  const _Kept(this.child, {super.key});
  final Widget child;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
