import '../logic/repeat_text.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Color, DartPluginRegistrant;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../logic/bn.dart';
import '../logic/lang.dart';
import '../models/models.dart';

/// How a planned notice repeats on its own, without the app being opened.
enum NoticeRepeat { none, daily, weekly, monthly, yearly }

class PlannedNotice {
  const PlannedNotice({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.reminderId,
    this.every,
    this.repeat = NoticeRepeat.none,
    this.early = false,
    this.gentle = false,
    this.asks = const [],
  });
  final int id;

  /// Quick-answer buttons (action id, label) — the daily questions' "৭ ঘণ্টা".
  final List<(String, String)> asks;
  final DateTime at;

  /// Rings again and again ("প্রতি ৩০ মিনিটে"), first at [at].
  final Duration? every;

  /// Rings every day / month / year at [at]'s time.
  final NoticeRepeat repeat;
  bool get daily => repeat == NoticeRepeat.daily;

  /// The advance notice ("২ দিন আগে"), not the reminder itself.
  final bool early;

  /// A summary or nudge from the assistant: a normal, quiet notification, not an alarm.
  final bool gentle;
  final String title;
  final String body;
  final String reminderId;

  String payload([String? sound]) => noticePayload(reminderId, title, body, every != null, sound: sound);
}

/// What a notification carries, so a snooze can ring again with the same
/// words even when the app is closed.
String noticePayload(String reminderId, String title, String body, bool repeating, {String? sound}) =>
    jsonEncode({'r': reminderId, 't': title, 'b': body, 'x': repeating, if (sound != null) 's': sound});

class NoticeInfo {
  const NoticeInfo(this.reminderId, this.title, this.body, this.repeating, {this.sound});
  final String reminderId;
  final String title;
  final String body;
  final bool repeating;

  /// The chosen ringtone (null = the phone's alarm tone).
  final String? sound;

  static NoticeInfo? parse(String? p) {
    if (p == null || p.isEmpty) return null;
    if (p.startsWith('reminder:')) return NoticeInfo(p.substring(9), '', '', false);
    try {
      final j = jsonDecode(p) as Map<String, dynamic>;
      return NoticeInfo('${j['r'] ?? ''}', '${j['t'] ?? ''}', '${j['b'] ?? ''}', j['x'] == true, sound: j['s'] as String?);
    } catch (_) {
      return null;
    }
  }
}

/// A notification the user opened, or one of its buttons.
class NoticeTap {
  const NoticeTap(this.info, {this.action});
  final NoticeInfo info;

  /// null = the notification itself (or its full-screen alarm); 'stop' =
  /// "আর বাজাবে না" on a repeating reminder.
  final String? action;
}

/// Stable 31-bit id for a string, so a reminder keeps its notification id.
int stableId(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return 1 + (h % 900000000);
}

int snoozeId(String reminderId) => stableId('snooze:$reminderId');

/// The notifications for the reminders: each rings on its own day and time
/// (and, if asked, once more some days before). Past one-time reminders are
/// skipped. The text never contains vault details.
List<PlannedNotice> plannedNotices(List<Reminder> reminders, DateTime now) {
  final out = <PlannedNotice>[];
  for (final r in reminders) {
    if (!r.enabled) continue;
    final note = r.note.trim();
    String bodyFor(String when) => note.isEmpty ? when : '$when · $note';
    if (r.repeat.isInterval) {
      out.add(PlannedNotice(
        id: stableId('rem:${r.id}'),
        at: r.anchor,
        title: r.title,
        body: bodyFor(r.repeat.label),
        reminderId: r.id,
        every: Duration(minutes: r.repeat.minutes),
      ));
      continue;
    }
    if (r.repeat == Repeat.weekly) {
      // One repeating notice per weekday it rings on.
      for (final wd in r.ringDays) {
        final today = DateTime(now.year, now.month, now.day);
        var at = DateTime(today.year, today.month, today.day, r.hour, r.minute).add(Duration(days: (wd - today.weekday) % 7));
        final start = DateTime(r.date.year, r.date.month, r.date.day);
        while (!at.isAfter(now) || DateTime(at.year, at.month, at.day).isBefore(start)) {
          at = at.add(const Duration(days: 7));
        }
        out.add(PlannedNotice(
          id: stableId('rem:${r.id}:w$wd'),
          at: at,
          title: r.title,
          body: bodyFor('${bnWeekdays[wd - 1]} · ${bnTime(r.hour, r.minute)}'),
          reminderId: r.id,
          repeat: NoticeRepeat.weekly,
        ));
        if (r.minutesBefore > 0) {
          var e = at.subtract(Duration(minutes: r.minutesBefore));
          while (!e.isAfter(now)) {
            e = e.add(const Duration(days: 7));
          }
          out.add(_minutesEarly(r, e, at, 'w$wd', NoticeRepeat.weekly));
        }
      }
      continue;
    }
    final at = r.notifyAt(now);
    if (at.isAfter(now)) {
      out.add(PlannedNotice(
        id: stableId('rem:${r.id}'),
        at: at,
        title: r.title,
        body: bodyFor(r.repeat == Repeat.none ? 'এখন · ${bnTime(r.hour, r.minute)}' : '${repeatText(r)} · ${bnTime(r.hour, r.minute)}'),
        reminderId: r.id,
        repeat: switch (r.repeat) {
          Repeat.daily => NoticeRepeat.daily,
          Repeat.monthly => NoticeRepeat.monthly,
          Repeat.yearly => NoticeRepeat.yearly,
          _ => NoticeRepeat.none,
        },
      ));
    }
    if (r.minutesBefore > 0) {
      final rep = switch (r.repeat) {
        Repeat.daily => NoticeRepeat.daily,
        Repeat.monthly => NoticeRepeat.monthly,
        Repeat.yearly => NoticeRepeat.yearly,
        _ => NoticeRepeat.none,
      };
      var e = at.subtract(Duration(minutes: r.minutesBefore));
      if (!e.isAfter(now) && rep == NoticeRepeat.daily) e = e.add(const Duration(days: 1));
      if (!e.isAfter(now) && (rep == NoticeRepeat.monthly || rep == NoticeRepeat.yearly)) {
        // This time's notice has passed: the one before the following ring.
        final later = r.notifyAt(at.add(const Duration(minutes: 1)));
        e = later.subtract(Duration(minutes: r.minutesBefore));
      }
      if (e.isAfter(now)) out.add(_minutesEarly(r, e, at, 'm', rep));
    }
    final early = r.earlyAt(now);
    if (early != null) {
      out.add(PlannedNotice(
        id: stableId('rem:${r.id}:early'),
        at: early,
        title: trf('{0} দিন পর: {1}', [bnDigits(r.daysBefore), r.title]),
        body: bodyFor('${fullDate(at)}, ${bnTime(r.hour, r.minute)}'),
        reminderId: r.id,
        early: true,
      ));
    }
  }
  return out;
}

/// "৩০ মিনিট আগে": the early notice before a ring at [main].
PlannedNotice _minutesEarly(Reminder r, DateTime at, DateTime main, String tag, NoticeRepeat repeat) => PlannedNotice(
      id: stableId('rem:${r.id}:before:$tag'),
      at: at,
      title: trf('{0} পর: {1}', [beforeLabel(r.minutesBefore), r.title]),
      body: trf('{0}-এ। এখন থেকে প্রস্তুতি নিতে পারেন।', [bnTime(r.hour, r.minute)]),
      reminderId: r.id,
      repeat: repeat,
      early: true,
    );

/// A sound on the phone the user can choose for reminders.
class SoundOption {
  const SoundOption(this.uri, this.title, this.kind);
  final String uri;
  final String title;

  /// alarm, ringtone or notification.
  final String kind;
}

/// Why a reminder might not ring on this phone, and the fixes.
class AlarmHealth {
  const AlarmHealth({
    required this.notificationsOn,
    required this.exactOn,
    required this.batteryFree,
    required this.fullScreenOn,
    required this.brand,
    required this.hasAutostart,
    this.alarmVolumeOn = true,
  });
  final bool notificationsOn;
  final bool exactOn;

  /// Not stopped by battery saving.
  final bool batteryFree;

  /// Can light up a locked screen (Android 14 asks).
  final bool fullScreenOn;

  /// Phone maker, lower case ("xiaomi", "samsung"…).
  final String brand;

  /// The maker has its own "auto-start" switch that must be on.
  final bool hasAutostart;

  /// The alarm volume is above zero: reminders ring on it, also with the
  /// phone on silent (owner, 26 Oct) — at zero they make no sound at all.
  final bool alarmVolumeOn;

  bool get allGood => notificationsOn && exactOn && batteryFree && alarmVolumeOn;

  static const unknown = AlarmHealth(notificationsOn: true, exactOn: true, batteryFree: true, fullScreenOn: true, brand: '', hasAutostart: false);
}

abstract class Notifier {
  ValueNotifier<NoticeTap?> get tapped;
  Future<void> init();
  Future<void> requestPermission();
  Future<void> schedule(List<PlannedNotice> notices);

  /// Keep ringing until the notification is seen (like an alarm).
  bool insistent = true;

  /// The ringtone the user chose (null = the phone's alarm tone).
  String? soundUri;

  /// The user said they set "no restrictions" in the phone's own battery
  /// page (some phones never report it to apps).
  bool batteryConfirmed = false;

  /// Android's sound picker: (uri, title), or null if cancelled.
  Future<(String, String)?> pickSound();

  /// Any audio file on the phone (an mp3…), copied where the system can
  /// play it: (uri, title), or an error ('too_big', 'not_audio', 'failed'),
  /// or null if cancelled.
  Future<({String uri, String title, String error})?> pickSoundFile();

  /// Removes a tone this app copied (when the member chooses another).
  Future<void> removeOwnSound(String uri);

  /// The phone's own tones, for the app's picker (with preview).
  Future<List<SoundOption>> sounds();
  Future<void> playSound(String uri);
  Future<void> stopSound();

  /// Can notifications ring on the exact minute? (Android 14 asks the user.)
  Future<bool> exactAllowed();
  Future<void> requestExact();

  Future<AlarmHealth> health();
  Future<void> fixBattery();
  Future<void> openAutostart();
  Future<void> requestFullScreen();
  Future<void> openNotificationSettings();
  Future<void> openAppSettings();

  /// Rings once, [after] from now (a snooze or the "test" button).
  Future<void> ringOnce(String reminderId, String title, String body, Duration after);

  /// Reminders whose "হয়ে গেছে" was pressed on the notification while the
  /// app was closed (each given once).
  Future<List<String>> takeDone();

  /// Stops the sound of a reminder that is ringing now.
  Future<void> stopRinging(String reminderId);

  /// Lets the alarm page show over the lock screen (only while it is open).
  Future<void> showOverLock(bool on);

  /// Turns the alarm volume up (to at least 80%), which reminders ring on.
  Future<void> raiseAlarmVolume();

  /// The alarm page opened by a reminder that is still ringing: if the phone
  /// muted its sound (some do in silent mode), the page rings it itself on
  /// the alarm volume until [stopRinging].
  Future<void> ringOnPage(String reminderId, String? sound);

  /// The emergency card on the lock screen (null removes it).
  Future<void> showEmergency(String? text);

  /// A mic in the notification panel, to talk to the assistant in one tap.
  Future<void> showPanelMic(bool on, {String title, String body});
}

// '_v3': made fresh with vibration (Android never changes a channel once
// made — and a phone may have turned vibration off on an older one — so the
// older ids are removed in [schedule]).
const _channelId = 'reminder_alarm_v3';
const _alarmTone = 'content://settings/system/alarm_alert';

/// Android never changes a channel's sound after it is made, so each
/// ringtone gets its own channel.
/// Which waiting notices to cancel before setting them all again: not a
/// snooze still to ring (unless its reminder is gone), and never one that
/// is on the screen now — cancelling it would also silence a ringing
/// reminder (it is set again with the rest, which replaces its next time).
List<int> idsToCancel(Iterable<(int, String?)> pending, {required Set<String> live, required Set<int> shown}) => [
      for (final (id, reminderId) in pending)
        if (!shown.contains(id) && !(reminderId != null && id == snoozeId(reminderId) && (live.contains(reminderId) || reminderId == 'test'))) id,
    ];

String channelFor(String? sound) => sound == null ? _channelId : '${_channelId}_${stableId(sound)}';
const _platform = MethodChannel('my_assistant/alarm');

/// Rings like an alarm (the alarm tone on the alarm volume, with
/// vibration), so it is heard with the phone in a pocket. Android never
/// changes a channel's sound after it is made.
NotificationDetails _details({required bool insistent, required bool repeating, String? sound}) => NotificationDetails(
      android: AndroidNotificationDetails(
        channelFor(sound),
        'রিমাইন্ডার (অ্যালার্ম)',
        channelDescription: 'সময়মতো মনে করানো — অ্যালার্মের মতো বাজে',
        icon: 'ic_stat_reminder',
        color: const Color(0xFF0E7A5F),
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        sound: UriAndroidNotificationSound(sound ?? _alarmTone),
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 700, 400, 700, 400, 700]),
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        ticker: 'রিমাইন্ডার',
        // Lights up a locked phone with the big alarm page.
        fullScreenIntent: true,
        autoCancel: true,
        // FLAG_INSISTENT: the sound repeats until the notification is opened or swiped.
        additionalFlags: insistent ? Int32List.fromList([4]) : null,
        actions: repeating
            ? [
                AndroidNotificationAction('dismiss', tr('ঠিক আছে')),
                AndroidNotificationAction('stop', tr('আর বাজবে না'), showsUserInterface: true),
              ]
            : [
                // Owner, 14 Dec: "হয়ে গেছে" ticks the to-do; later in 10 minutes or an hour.
                AndroidNotificationAction('done', tr('হয়ে গেছে')),
                AndroidNotificationAction('snooze', tr('১০ মিনিট পর')),
                AndroidNotificationAction('snooze:60', tr('১ ঘণ্টা পর')),
              ],
      ),
    );

/// The assistant's own notes (summaries, nudges): a normal notification sound, no alarm.
NotificationDetails _gentleDetails(String body, [List<(String, String)> asks = const []]) => NotificationDetails(
      android: AndroidNotificationDetails(
        // A new id: the old 'assistant_notes' channel was made without
        // vibration, and Android never changes a channel once made.
        'assistant_notes_v3',
        'সহকারীর বার্তা',
        channelDescription: 'সকাল-রাতের সারাংশ আর দরকারি কথা মনে করানো',
        icon: 'ic_stat_reminder',
        color: const Color(0xFF0E7A5F),
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 400, 250, 400]),
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.private,
        styleInformation: BigTextStyleInformation(body),
        autoCancel: true,
        // A tap on one opens the app, which writes the answer (app.dart).
        actions: [for (final a in asks) AndroidNotificationAction(a.$1, a.$2, showsUserInterface: true, cancelNotification: true)],
      ),
    );

/// A button on a reminder was pressed while the app may be closed (runs
/// in its own little engine). "১০ মিনিট পরে" rings the same reminder again.
@pragma('vm:entry-point')
Future<void> onNoticeActionInBackground(NotificationResponse r) async {
  // "snooze" (the notification's ১০ মিনিট পরে) or "snooze:5" / "snooze:60" from the alarm page (AlarmActivity.kt).
  final a = r.actionId ?? '';
  if (a == 'done') {
    // The app may be closed: kept in a small file, ticked when it opens.
    final info = NoticeInfo.parse(r.payload);
    try {
      DartPluginRegistrant.ensureInitialized();
    } catch (_) {}
    if (info != null) await keepDoneFromNotice(info.reminderId);
    return;
  }
  if (a != 'snooze' && !a.startsWith('snooze:')) return;
  final minutes = a == 'snooze' ? 10 : (int.tryParse(a.substring(7)) ?? 10).clamp(1, 24 * 60);
  final info = NoticeInfo.parse(r.payload);
  if (info == null) return;
  try {
    tzdata.initializeTimeZones();
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_reminder')));
    await _ring(plugin, info.reminderId, info.title, info.body, Duration(minutes: minutes), insistent: true, sound: info.sound);
  } catch (e) {
    debugPrint('Snooze failed: $e');
  }
}

/// The reminders whose "হয়ে গেছে" was pressed while the app was closed.
Future<File> _doneFile() async => File('${(await getApplicationSupportDirectory()).path}/notice_done.txt');

Future<void> keepDoneFromNotice(String reminderId) async {
  try {
    await (await _doneFile()).writeAsString('$reminderId\n', mode: FileMode.append, flush: true);
  } catch (e) {
    debugPrint('Could not keep a done reminder: $e');
  }
}

/// Those kept by [keepDoneFromNotice], taken (the file is emptied).
Future<List<String>> takeDoneFromNotices() async {
  try {
    final f = await _doneFile();
    if (!await f.exists()) return const [];
    final ids = (await f.readAsLines()).map((l) => l.trim()).where((l) => l.isNotEmpty).toSet().toList();
    await f.delete();
    return ids;
  } catch (_) {
    return const [];
  }
}

Future<void> _ring(FlutterLocalNotificationsPlugin plugin, String reminderId, String title, String body, Duration after,
    {required bool insistent, String? sound}) async {
  final android = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  var exact = false;
  try {
    exact = await android?.canScheduleExactNotifications() ?? false;
  } catch (_) {}
  await plugin.zonedSchedule(
    id: snoozeId(reminderId),
    scheduledDate: tz.TZDateTime.from(clock.now().add(after), tz.UTC),
    notificationDetails: _details(insistent: insistent, repeating: false, sound: sound),
    androidScheduleMode: exact ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.inexactAllowWhileIdle,
    title: title,
    body: body.isEmpty ? tr('আবার মনে করিয়ে দিচ্ছি') : body,
    payload: noticePayload(reminderId, title, body, false, sound: sound),
  );
}

class NotificationService implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  @override
  final tapped = ValueNotifier<NoticeTap?>(null);

  @override
  bool insistent = true;

  @override
  String? soundUri;

  @override
  bool batteryConfirmed = false;

  @override
  Future<({String uri, String title, String error})?> pickSoundFile() async {
    try {
      final r = await _platform.invokeMapMethod<String, Object?>('pickToneFile');
      if (r == null) return null;
      return (uri: '${r['uri'] ?? ''}', title: '${r['title'] ?? ''}', error: '${r['error'] ?? ''}');
    } catch (e) {
      debugPrint('Tone file picker failed: $e');
      return (uri: '', title: '', error: 'failed');
    }
  }

  @override
  Future<void> removeOwnSound(String uri) async {
    try {
      await _platform.invokeMethod('removeTone', uri);
    } catch (_) {}
  }

  @override
  Future<(String, String)?> pickSound() async {
    try {
      final r = await _platform.invokeMapMethod<String, Object?>('pickSound', soundUri);
      if (r == null || r['uri'] == null) return null;
      final uri = '${r['uri']}';
      // "Default alarm" from the picker is the same as not choosing one.
      if (uri == _alarmTone) return (_alarmTone, '');
      return (uri, '${r['title'] ?? ''}');
    } catch (e) {
      debugPrint('Sound picker failed: $e');
      return null;
    }
  }

  @override
  Future<List<SoundOption>> sounds() async {
    try {
      final r = await _platform.invokeListMethod<Object?>('listSounds') ?? const [];
      return [
        for (final m in r)
          if (m is Map) SoundOption('${m['uri']}', '${m['title']}', '${m['kind']}'),
      ];
    } catch (e) {
      debugPrint('No sound list: $e');
      return const [];
    }
  }

  @override
  Future<void> playSound(String uri) => _call('playSound', uri);

  @override
  Future<void> stopSound() => _call('stopSound');

  void _onResponse(NotificationResponse r) {
    final info = NoticeInfo.parse(r.payload);
    if (info == null) return;
    final a = r.actionId ?? '';
    if (a == 'snooze' || a.startsWith('snooze:')) {
      final minutes = a == 'snooze' ? 10 : (int.tryParse(a.substring(7)) ?? 10).clamp(1, 24 * 60);
      ringOnce(info.reminderId, info.title, info.body, Duration(minutes: minutes));
      return;
    }
    if (a == 'dismiss') return;
    tapped.value = NoticeTap(info, action: r.actionId);
  }

  @override
  Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_reminder'),
        ),
        onDidReceiveNotificationResponse: _onResponse,
        onDidReceiveBackgroundNotificationResponse: onNoticeActionInBackground,
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final resp = launch?.notificationResponse;
      if ((launch?.didNotificationLaunchApp ?? false) && resp != null) {
        _onResponse(resp);
        // Handled once: the activity's launch intent is reset, so a later
        // look (the engine restarting with the same activity) is a plain open.
        try {
          await _platform.invokeMethod('clearLaunch');
        } catch (_) {}
      }
      _ready = true;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> requestPermission() async {
    try {
      await _android?.requestNotificationsPermission();
    } catch (_) {}
  }

  @override
  Future<bool> exactAllowed() async {
    try {
      return await _android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> requestExact() async {
    try {
      await _android?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  @override
  Future<AlarmHealth> health() async {
    var notificationsOn = true;
    try {
      notificationsOn = await _android?.areNotificationsEnabled() ?? true;
      final channels = await _android?.getNotificationChannels() ?? const [];
      for (final c in channels) {
        if (c.id == _channelId && c.importance == Importance.none) notificationsOn = false;
      }
    } catch (_) {}
    Map<Object?, Object?> p = const {};
    try {
      p = await _platform.invokeMapMethod<Object?, Object?>('status') ?? const {};
    } catch (_) {}
    return AlarmHealth(
      notificationsOn: notificationsOn,
      exactOn: await exactAllowed(),
      batteryFree: p['batteryFree'] != false || batteryConfirmed,
      fullScreenOn: p['fullScreen'] != false,
      brand: '${p['brand'] ?? ''}'.toLowerCase(),
      hasAutostart: p['hasAutostart'] == true,
      alarmVolumeOn: p['alarmVolume'] is! int || (p['alarmVolume'] as int) > 0,
    );
  }

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _platform.invokeMethod(method, args);
    } catch (e) {
      debugPrint('$method failed: $e');
    }
  }

  @override
  Future<void> fixBattery() => _call('askBattery');

  @override
  Future<void> openAutostart() => _call('openAutostart');

  @override
  Future<void> requestFullScreen() async {
    try {
      await _android?.requestFullScreenIntentPermission();
    } catch (_) {}
  }

  @override
  Future<void> openNotificationSettings() => _call('openNotificationSettings');

  @override
  Future<void> openAppSettings() => _call('openAppSettings');

  @override
  Future<void> showOverLock(bool on) => _call('showOverLock', on);

  @override
  Future<void> raiseAlarmVolume() => _call('raiseAlarmVolume');

  @override
  Future<void> ringOnPage(String reminderId, String? sound) async {
    try {
      final active = await _android?.getActiveNotifications() ?? const [];
      // Opened by a tap, the notification is gone and nothing should ring.
      if (!active.any((a) => NoticeInfo.parse(a.payload)?.reminderId == reminderId)) return;
      await _call('ringBackup', sound ?? _alarmTone);
    } catch (e) {
      debugPrint('ringOnPage: $e');
    }
  }

  static final _emergencyId = stableId('emergency-card');
  static final _micId = stableId('panel-mic');

  @override
  Future<void> showEmergency(String? text) async {
    if (!_ready) return;
    try {
      if (text == null) {
        await _plugin.cancel(id: _emergencyId);
        return;
      }
      await _plugin.show(
        id: _emergencyId,
        title: 'জরুরি তথ্য · Emergency',
        body: text.replaceAll('\n', ' · '),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'emergency_card',
            'জরুরি তথ্য (লক স্ক্রিনে)',
            channelDescription: 'রক্তের গ্রুপ, জরুরি নম্বর আর ওষুধ — বিপদে কেউ যেন দেখতে পারে',
            icon: 'ic_stat_reminder',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            playSound: false,
            enableVibration: false,
            visibility: NotificationVisibility.public,
            styleInformation: BigTextStyleInformation(text),
          ),
        ),
        payload: noticePayload('emergency', '', '', false),
      );
    } catch (e) {
      debugPrint('emergency card: $e');
    }
  }

  @override
  Future<void> showPanelMic(bool on, {String title = 'My Assistant', String body = 'চাপুন, তারপর বলুন'}) async {
    if (!_ready) return;
    try {
      if (!on) {
        await _plugin.cancel(id: _micId);
        return;
      }
      await _plugin.show(
        id: _micId,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'quick_mic',
            'দ্রুত মাইক',
            channelDescription: 'নোটিফিকেশন প্যানেল থেকে এক চাপে সহকারীকে বলা',
            icon: 'ic_stat_reminder',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            playSound: false,
            enableVibration: false,
            showWhen: false,
            visibility: NotificationVisibility.private,
          ),
        ),
        payload: noticePayload('quick:voice', '', '', false),
      );
    } catch (e) {
      debugPrint('panel mic: $e');
    }
  }

  @override
  Future<List<String>> takeDone() => takeDoneFromNotices();

  @override
  Future<void> ringOnce(String reminderId, String title, String body, Duration after) async {
    if (!_ready) return;
    try {
      await _ring(_plugin, reminderId, title, body, after, insistent: insistent, sound: soundUri);
    } catch (e) {
      debugPrint('Could not ring: $e');
    }
  }

  @override
  Future<void> stopRinging(String reminderId) async {
    await _call('stopBackup');
    try {
      final active = await _android?.getActiveNotifications() ?? const [];
      for (final a in active) {
        if (NoticeInfo.parse(a.payload)?.reminderId != reminderId || a.id == null) continue;
        // Only takes the shown copy off the screen: cancelling through the
        // plugin would also stop a repeating reminder's next rings.
        await _call('dismissShown', {'id': a.id, 'tag': a.tag});
      }
    } catch (e) {
      debugPrint('Could not stop: $e');
    }
  }

  @override
  Future<void> schedule(List<PlannedNotice> notices) async {
    if (!_ready) return;
    try {
      final exact = await exactAllowed();
      // alarmClock: Android treats it as an alarm clock — never delayed by
      // battery saving or Doze, which is what made reminders arrive late or
      // not at all on some phones.
      final mode = exact ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.inexactAllowWhileIdle;
      final repeatMode = exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
      final live = {for (final n in notices) n.reminderId};
      // What is on the screen (ringing) right now: cancelling its id would
      // also take the shown notification away and silence it — a daily
      // reminder went quiet a second after the app opened (owner, 27 Oct).
      var shown = const <int>{};
      try {
        shown = {for (final a in await _android?.getActiveNotifications() ?? const <ActiveNotification>[]) if (a.id != null) a.id!};
      } catch (_) {}
      final pending = [for (final p in await _plugin.pendingNotificationRequests()) (p.id, NoticeInfo.parse(p.payload)?.reminderId)];
      for (final id in idsToCancel(pending, live: live, shown: shown)) {
        await _plugin.cancel(id: id);
      }
      // Channels of ringtones no longer used.
      try {
        await _android?.deleteNotificationChannel(channelId: 'reminders');
        await _android?.deleteNotificationChannel(channelId: 'assistant_notes');
        await _android?.deleteNotificationChannel(channelId: 'assistant_notes_vibrate');
        for (final c in await _android?.getNotificationChannels() ?? const <AndroidNotificationChannel>[]) {
          if (c.id.startsWith('reminder_alarm') && !c.id.startsWith(_channelId)) await _android?.deleteNotificationChannel(channelId: c.id);
        }
        final keep = channelFor(soundUri);
        for (final c in await _android?.getNotificationChannels() ?? const <AndroidNotificationChannel>[]) {
          if (c.id.startsWith(_channelId) && c.id != keep) await _android?.deleteNotificationChannel(channelId: c.id);
        }
      } catch (_) {}
      final now = DateTime.now();
      for (final n in notices) {
        // One that cannot be set (a time already gone, the phone refusing)
        // never stops the rest from being set.
        try {
          await _scheduleOne(n, now, mode, repeatMode);
        } catch (e) {
          debugPrint('Could not schedule one notice: $e');
        }
      }
    } catch (e) {
      debugPrint('Could not schedule reminders: $e');
    }
  }

  Future<void> _scheduleOne(PlannedNotice n, DateTime now, AndroidScheduleMode mode, AndroidScheduleMode repeatMode) async {
    final every = n.every;
    if (every != null) {
      // The plugin counts the repeats from "now"; a fixed clock keeps
      // them on the reminder's own times however often we reschedule.
      await withClock(
        Clock.fixed(n.at),
        () => _plugin.periodicallyShowWithDuration(
          id: n.id,
          repeatDurationInterval: every,
          notificationDetails: _details(insistent: insistent, repeating: true, sound: soundUri),
          title: n.title,
          body: n.body,
          androidScheduleMode: repeatMode,
          payload: n.payload(soundUri),
        ),
      );
      return;
    }
    // A one-time notice whose time has gone is never handed to the
    // phone: Android would show it at once — an old notice on opening.
    if (n.repeat == NoticeRepeat.none && !n.at.isAfter(now)) return;
    // A repeating one is set for its next time, never a past one (the
    // phone would ring it at once and then repeat from there).
    final at = nextAhead(n, now);
    await _plugin.zonedSchedule(
      id: n.id,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: n.gentle ? _gentleDetails(n.body, n.asks) : _details(insistent: insistent && !n.early, repeating: false, sound: soundUri),
      androidScheduleMode: mode,
      title: n.title,
      body: n.body,
      payload: n.payload(soundUri),
      matchDateTimeComponents: switch (n.repeat) {
        NoticeRepeat.none => null,
        NoticeRepeat.daily => DateTimeComponents.time,
        NoticeRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
        NoticeRepeat.monthly => DateTimeComponents.dayOfMonthAndTime,
        NoticeRepeat.yearly => DateTimeComponents.dateAndTime,
      },
    );
  }
}

/// [n]'s time if still ahead; for a repeating one, its next time after
/// [now] (a day, week, month or year on). One-time notices are returned as
/// they are (the caller skips a gone one).
DateTime nextAhead(PlannedNotice n, DateTime now) {
  final a = n.at;
  if (a.isAfter(now) || n.repeat == NoticeRepeat.none) return a;
  // Each step counts from the first time, so a reminder on the 31st stays
  // on the 31st (or the month's last day) instead of drifting.
  DateTime step(int k) => switch (n.repeat) {
        NoticeRepeat.daily => DateTime(a.year, a.month, a.day + k, a.hour, a.minute),
        NoticeRepeat.weekly => DateTime(a.year, a.month, a.day + 7 * k, a.hour, a.minute),
        NoticeRepeat.monthly => _clampDay(a.year, a.month + k, a.day, a.hour, a.minute),
        NoticeRepeat.yearly => _clampDay(a.year + k, a.month, a.day, a.hour, a.minute),
        NoticeRepeat.none => a,
      };
  var k = 1;
  if (n.repeat == NoticeRepeat.daily) k = now.difference(a).inDays.clamp(1, 1 << 20);
  var at = step(k);
  for (var i = 0; i < 2000 && !at.isAfter(now); i++) {
    at = step(++k);
  }
  return at;
}

DateTime _clampDay(int year, int month, int day, int hour, int minute) {
  final first = DateTime(year, month);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, day > last ? last : day, hour, minute);
}

class FakeNotifier implements Notifier {
  List<PlannedNotice> scheduled = [];

  /// Tests: the phone refuses to schedule.
  bool failSchedule = false;
  final rung = <String>[];
  AlarmHealth state = AlarmHealth.unknown;
  (String, String)? picked;

  @override
  bool insistent = true;

  @override
  String? soundUri;

  @override
  bool batteryConfirmed = false;

  @override
  Future<(String, String)?> pickSound() async => picked;

  /// What the file picker gives in tests.
  ({String uri, String title, String error})? pickedFile;
  final removedSounds = <String>[];

  @override
  Future<({String uri, String title, String error})?> pickSoundFile() async => pickedFile;

  @override
  Future<void> removeOwnSound(String uri) async => removedSounds.add(uri);

  List<SoundOption> phoneSounds = const [SoundOption('content://media/internal/audio/media/7', 'Morning', 'alarm')];
  final played = <String>[];

  @override
  Future<List<SoundOption>> sounds() async => phoneSounds;

  @override
  Future<void> playSound(String uri) async => played.add(uri);

  @override
  Future<void> stopSound() async {}

  @override
  final tapped = ValueNotifier<NoticeTap?>(null);

  @override
  Future<void> init() async {}

  @override
  Future<void> requestPermission() async {}

  @override
  Future<void> schedule(List<PlannedNotice> notices) async {
    if (failSchedule) throw StateError('the phone refused');
    scheduled = [for (final n in notices) if (!n.gentle) n];
    assistant = [for (final n in notices) if (n.gentle) n];
  }

  /// The summaries and nudges (kept apart from the reminders).
  List<PlannedNotice> assistant = [];

  @override
  Future<bool> exactAllowed() async => state.exactOn;

  @override
  Future<void> requestExact() async {}

  @override
  Future<AlarmHealth> health() async => state;

  @override
  Future<void> fixBattery() async {}

  @override
  Future<void> openAutostart() async {}

  @override
  Future<void> requestFullScreen() async {}

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<void> openAppSettings() async {}

  /// Set by a test: "হয়ে গেছে" pressed while the app was closed.
  List<String> doneWaiting = [];

  @override
  Future<List<String>> takeDone() async {
    final out = doneWaiting;
    doneWaiting = [];
    return out;
  }

  @override
  Future<void> ringOnce(String reminderId, String title, String body, Duration after) async => rung.add(title);

  /// Reminders silenced (see [stopRinging]).
  final stopped = <String>[];

  @override
  Future<void> stopRinging(String reminderId) async => stopped.add(reminderId);

  @override
  Future<void> showOverLock(bool on) async {}

  int volumeRaised = 0;

  @override
  Future<void> raiseAlarmVolume() async {
    volumeRaised++;
    state = AlarmHealth(
        notificationsOn: state.notificationsOn,
        exactOn: state.exactOn,
        batteryFree: state.batteryFree,
        fullScreenOn: state.fullScreenOn,
        brand: state.brand,
        hasAutostart: state.hasAutostart);
  }

  /// Reminders the alarm page was asked to ring itself.
  final pageRings = <String>[];

  @override
  Future<void> ringOnPage(String reminderId, String? sound) async => pageRings.add(reminderId);

  String? emergency;
  bool micOn = false;

  @override
  Future<void> showEmergency(String? text) async => emergency = text;

  @override
  Future<void> showPanelMic(bool on, {String title = '', String body = ''}) async => micOn = on;
}
