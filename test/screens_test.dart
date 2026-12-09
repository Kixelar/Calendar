// Logic checks, plus screen renders to PNG for comparing with the mockup without a device:
//   $env:CAL_SHOTS='C:\some\folder'; flutter test test/screens_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:calendar/google.dart';
import 'package:calendar/l10n/app_localizations.dart';
import 'package:calendar/help.dart';
import 'package:calendar/ics.dart';
import 'package:calendar/local.dart';
import 'package:calendar/main.dart';
import 'package:calendar/notify.dart';
import 'package:calendar/rrule.dart';
import 'package:calendar/screens/calendars.dart';
import 'package:calendar/screens/event.dart';
import 'package:calendar/screens/home.dart';
import 'package:calendar/screens/invite.dart';
import 'package:calendar/screens/repeat.dart';
import 'package:calendar/screens/onboarding.dart';
import 'package:calendar/screens/notifications.dart';
import 'package:calendar/screens/search.dart';
import 'package:calendar/screens/settings.dart';
import 'package:calendar/screens/update.dart';
import 'package:calendar/screens/views.dart';
import 'package:calendar/store.dart';
import 'package:calendar/view.dart';
import 'package:calendar/ui.dart';
import 'package:flutter/material.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

final _out = Platform.environment['CAL_SHOTS'];
final _lang = Platform.environment['CAL_LANG']; // optional: render the shots in another app language (README)

/// Sample text in the shot language: [pl] by default, [en] when the shots are rendered in English.
String _s(String pl, String en) => _lang == 'en' ? en : pl;
AppLocalizations get _l => lookupAppLocalizations(Locale(_lang ?? 'pl'));

/// The mockup's 03.1 example: repeating, with guests, starting in 12 minutes.
Ev _demo() => Ev(_s('Demo sprintu', 'Sprint demo'), 'w', DateTime.now().add(const Duration(minutes: 12)), DateTime.now().add(const Duration(minutes: 72)),
    id: 'demo_1', recurringId: 'demo', location: _s('Sala 4B', 'Room 4B'), reminder: 15, notes: _s('Pokaz nowego widoku tygodnia.', 'Showing the new week view.'),
    guests: [
      Guest(_s('Marek Wiśniewski', 'Mark Wilson'), 'marek@example.com', 'accepted'),
      Guest(_s('Ola Zielińska', 'Olivia Brown'), 'ola@example.com', 'tentative'),
      Guest(_s('Piotr Kamiński', 'Peter Hall'), 'piotr@example.com', 'needsAction'),
    ]);

/// A one-off event (no series), for screens where the repeat question would get in the way.
Ev _single() {
  final d = dayOf(DateTime.now());
  return Ev(_s('Demo sprintu', 'Sprint demo'), 'w', DateTime(d.year, d.month, d.day, 14), DateTime(d.year, d.month, d.day, 15),
      id: 'single', location: _s('Sala 4B', 'Room 4B'), updated: DateTime.now().subtract(const Duration(hours: 1)));
}

/// The mockup's 03.5 example: an invitation from Marek that clashes with another event.
Ev _invitation() {
  final d = dayOf(DateTime.now());
  return Ev(_s('Planowanie Q1', 'Q1 planning'), 'p', DateTime(d.year, d.month, d.day + 2, 9, 30), DateTime(d.year, d.month, d.day + 2, 11),
      id: 'inv', organizer: false, organizerName: _s('Marek Wiśniewski', 'Mark Wilson'), location: _s('Sala 4B', 'Room 4B'),
      guests: [
        Guest(_s('Marek Wiśniewski', 'Mark Wilson'), 'marek@example.com', 'accepted'),
        Guest(_s('Ola Zielińska', 'Olivia Brown'), 'ola@example.com', 'tentative'),
        Guest(_s('Piotr Kamiński', 'Peter Hall'), 'piotr@example.com', 'needsAction'),
        Guest(_s('Anna Nowak', 'Emma Clark'), _s('anna.nowak@gmail.com', 'emma.clark@gmail.com'), 'needsAction', self: true),
      ]);
}

/// Google account without a network: calendars and events are made up around today.
class _FakeGoogle extends GoogleCalendar {
  @override
  String? get email => _s('anna.nowak@gmail.com', 'emma.clark@gmail.com');
  @override
  Future<bool> restore({bool silentOnly = false}) async => true;
  @override
  Future<List<Cal>> calendars(Set<String>? enabled,
          {Map<String, Shape> shapes = const {}, String? primaryName}) async =>
      [
        Cal('p', _s('Osobisty', 'Personal'), shared: false, holiday: false, shape: Shape.dot, on: true),
        Cal('w', _s('Praca', 'Work'), shared: false, holiday: false, shape: Shape.square, on: true),
        Cal('f', _s('Rodzina', 'Family'), shared: false, holiday: false, shape: Shape.half, on: true),
        Cal('ola.zielinska@gmail.com', _s('Ola Zielińska', 'Olivia Brown'), shared: true, holiday: false, shape: Shape.dash, on: true, writable: false, role: 'reader'),
        Cal('design', _s('Zespół Design', 'Design team'), shared: true, holiday: false, shape: Shape.dash, on: false, role: 'writer'),
        Cal('h', _s('Święta w Polsce', 'Holidays in Poland'), shared: false, holiday: true, shape: Shape.ring, on: true),
      ];
  @override
  Future<List<Ev>> events(List<Cal> cals, DateTime from, DateTime to) async {
    fetched.addAll([for (final c in cals) '${c.id}@${from.year}']);
    final d = dayOf(DateTime.now());
    DateTime at(int day, double h) => DateTime(d.year, d.month, d.day + day, h.floor(), ((h % 1) * 60).round());
    final evs = [
      Ev(_s('Urodziny Oli', 'Olivia’s birthday'), 'f', at(0, 0), at(1, 0), allDay: true),
      Ev(_s('Standup zespołu', 'Team standup'), 'w', at(0, 8.5), at(0, 9), location: 'Zoom'),
      Ev(_s('Warsztaty UX', 'UX workshop'), 'w', at(0, 10), at(0, 12), location: _s('Sala konferencyjna, 3 piętro', 'Conference room, 3rd floor')),
      _demo(),
      _invitation(),
      Ev(_s('Przegląd kodu', 'Code review'), 'w', at(2, 10), at(2, 11)),
      Ev(_s('Trening', 'Workout'), 'p', at(0, 22), at(0, 23), location: _s('Siłownia', 'Gym')),
      Ev(_s('Brunch z Olą', 'Brunch with Olivia'), 'ola.zielinska@gmail.com', at(1, 11), at(1, 13), location: _s('U Oli', 'At Olivia’s')),
      Ev(_s('Koncert', 'Concert'), 'p', at(1, 19), at(1, 22), location: _s('Stodoła', 'Roundhouse')),
      Ev(_s('Wszystkich Świętych', 'All Saints’ Day'), 'h', DateTime(d.year, 11, 1), DateTime(d.year, 11, 2), allDay: true),
      for (var i = -40; i < 60; i += 3) Ev(_s('Spotkanie', 'Meeting'), 'w', at(i, 9), at(i, 10 + i % 4)),
    ];
    return evs.where((e) => e.start.isBefore(to) && e.end.isAfter(from)).toList()..sort((a, b) => a.start.compareTo(b.start));
  }

  @override
  Future<void> respond(Ev e, String status) async {}

  /// Google's incremental sync, faked: a calendar has changed when its [version] moved past the token; [pending]
  /// are the changed events Google reports (none set: a change the app cannot apply itself, so it fetches again).
  final version = <String, int>{};
  final pending = <String, List<gcal.Event>>{};
  final changeCalls = <String>[], fetched = <String>[];
  @override
  Future<(bool, String?, List<gcal.Event>?)> changes(String calId, String? token) async {
    changeCalls.add(calId);
    final v = '${version[calId] ?? 0}';
    if (token == null) return (true, v, null);
    return (token != v, v, token == v ? <gcal.Event>[] : pending.remove(calId));
  }

  @override
  Future<List<String>> recurrence(String calId, String seriesId) async => const ['RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=FR'];

  @override
  Future<void> save(Ev e, {String? fromCal, required String timeZone, bool force = false}) async {
    if (force) return;
    // Someone moved the meeting in Google meanwhile (06.3).
    throw EditConflict(Ev(e.title, e.calId, e.start.add(const Duration(minutes: 30)), e.end.add(const Duration(minutes: 30)),
        location: _s('Sala 2', 'Room 2'), updated: DateTime.now().subtract(const Duration(minutes: 1))));
  }

  @override
  Future<List<Access>> access(String calId) async => [
        Access('user:me', 'user', _s('anna.nowak@gmail.com', 'emma.clark@gmail.com'), 'owner'),
        Access('user:marek@example.com', 'user', 'marek@example.com', 'writer'),
        Access('user:ola@example.com', 'user', 'ola@example.com', 'reader'),
      ];
}

/// Counts calendar list requests, to see a refresh happen.
class _CountingGoogle extends _FakeGoogle {
  var calendarCalls = 0;
  @override
  Future<List<Cal>> calendars(Set<String>? enabled, {Map<String, Shape> shapes = const {}, String? primaryName}) {
    calendarCalls++;
    return super.calendars(enabled, shapes: shapes, primaryName: primaryName);
  }
}

/// Records what an address subscription sends to Google.
class _SubGoogle extends _FakeGoogle {
  final imported = <String>[], deleted = <String>[];
  @override
  Future<String> createCalendar(String name, String timeZone) async => 'sub1';
  @override
  Future<void> importEvent(String calId, gcal.Event e) async => imported.add(e.iCalUID!);
  @override
  Future<List<gcal.Event>> allEvents(String calId) async => [for (final u in imported.toSet()) gcal.Event(id: 'id-$u', iCalUID: u)];
  @override
  Future<void> deleteEvent(String calId, String id) async {
    deleted.add(id);
    imported.removeWhere((u) => 'id-$u' == id);
  }
}

/// Creates the subscription calendar, then fails to import (not a rate limit).
class _FailingSubGoogle extends _SubGoogle {
  final deletedCalendars = <String>[];
  @override
  Future<void> importEvent(String calId, gcal.Event e) async => throw StateError('no');
  @override
  Future<void> deleteCalendar(String id) async => deletedCalendars.add(id);
}

/// The first import hits Google's rate limit.
class _LimitedSubGoogle extends _SubGoogle {
  var tries = 0;
  @override
  Future<void> importEvent(String calId, gcal.Event e) async {
    if (++tries == 1) throw gcal.DetailedApiRequestError(403, 'Rate Limit Exceeded');
    await super.importEvent(calId, e);
  }
}

/// No network: every Google call fails, as on a phone without internet.
class _OfflineGoogle extends GoogleCalendar {
  @override
  Future<bool> restore({bool silentOnly = false}) async => throw const SocketException('offline');
  @override
  Future<(bool, String?, List<gcal.Event>?)> changes(String calId, String? token) async => throw const SocketException('offline');
  @override
  Future<List<Ev>> events(List<Cal> cals, DateTime from, DateTime to) async => throw const SocketException('offline');
}

Future<void> _fonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter'}/bin/cache/artifacts/material_fonts';
  // flutter test does not load the app's own fonts (pubspec.yaml): add them from the files.
  final fonts = {
    'Roboto': ['$dir/Roboto-Regular.ttf'],
    'MaterialIcons': ['$dir/MaterialIcons-Regular.otf'],
    'Ndot': ['assets/fonts/Ndot57-Regular.otf'],
    'NType82': ['assets/fonts/NType82-Regular.otf'],
    'Lettera Mono': ['assets/fonts/LetteraMonoLL-Regular.otf'],
    'Space Grotesk': ['assets/fonts/SpaceGrotesk-Regular.otf'],
    'Space Mono': ['assets/fonts/SpaceMono-Regular.otf'],
  };
  for (final f in fonts.entries) {
    final l = FontLoader(f.key);
    for (final file in f.value) {
      l.addFont(Future.value(ByteData.view(Uint8List.fromList(File(file).readAsBytesSync()).buffer)));
    }
    await l.load();
  }
}

void main() {
  test('review fixes: old daily series, atomic writes, snooze marker, DST-safe reminder times', () async {
    // A daily series from 2005 (over 5000 days back) still shows today; COUNT still counts from the start.
    final from = DateTime(2026, 12, 1), to = DateTime(2026, 12, 4);
    expect(occurrences(['RRULE:FREQ=DAILY'], DateTime(2005, 1, 1, 8), from, to), [for (var d = 1; d < 4; d++) DateTime(2026, 12, d, 8)]);
    expect(occurrences(['RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=TU'], DateTime(2000, 1, 4, 9), from, DateTime(2026, 12, 31)), [DateTime(2026, 12, 1, 9), DateTime(2026, 12, 15, 9), DateTime(2026, 12, 29, 9)]);
    expect(occurrences(['RRULE:FREQ=DAILY;COUNT=3'], DateTime(2026, 11, 29), from, to), [DateTime(2026, 12, 1)]);
    expect(occurrences(['RRULE:FREQ=DAILY;INTERVAL=0'], DateTime(2026, 12, 1), from, to).length, 3); // bad data, no endless loop

    final dir = Directory.systemTemp.createTempSync('cal');
    final f = File('${dir.path}/local.json')..writeAsStringSync('old');
    writeAtomic(f, 'new');
    expect([f.readAsStringSync(), File('${f.path}.tmp').existsSync()], ['new', false]);
    dir.deleteSync(recursive: true);

    expect([isSnooze('{"c":"x","z":1}'), isSnooze('{"c":"x"}'), isSnooze(null)], [true, false, false]);

    // 29 March 2026: clocks go forward; the summary still comes at 7:30 wall time.
    await initializeDateFormatting();
    final p = plan([Ev('A', 'c', DateTime(2026, 3, 29, 10), DateTime(2026, 3, 29, 11), reminder: 10)], DateTime(2026, 3, 28, 12),
        const NotifyPrefs(), _l, 'pl');
    expect(p.where((n) => n.summary).single.at, DateTime(2026, 3, 29, 7, 30));
  });

  test('multi-day and midnight-ending events land on the right days', () {
    final evs = [
      Ev('trip', 'p', DateTime(2026, 12, 30), DateTime(2027, 1, 2), allDay: true), // all-day end is exclusive
      Ev('late', 'p', DateTime(2026, 3, 1, 22), DateTime(2026, 3, 2)), // ends exactly at midnight
      Ev('night', 'p', DateTime(2026, 3, 5, 23), DateTime(2026, 3, 6, 1)),
    ];
    final m = indexByDay(evs, 2026);
    expect(m.keys.toSet(), {DateTime(2026, 12, 30), DateTime(2026, 12, 31), DateTime(2026, 3, 1), DateTime(2026, 3, 5), DateTime(2026, 3, 6)});
    expect(indexByDay(evs, 2027).keys, [DateTime(2027, 1, 1)]);
  });

  test('search finds parts of titles, places, guests and calendars, offline, without Polish letters', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    final online = Store(_FakeGoogle(), Directory.systemTemp.createTempSync());
    await online.start();
    online.on(DateTime.now());
    await Future<void>.delayed(const Duration(milliseconds: 100));
    Future<List<String>> titles(Store s, String q) async => [for (final e in await s.search(q)) e.title];
    expect(await titles(online, 'warszt'), ['Warsztaty UX']); // part of a title
    expect(await titles(online, 'konferencyjna'), ['Warsztaty UX']); // part of the place
    expect((await titles(online, 'wisniew')).toSet(), {'Demo sprintu', 'Planowanie Q1'}); // guest, no Polish letters
    expect(await titles(online, 'zielin brunch'), ['Brunch z Olą']); // every word, one from the calendar name
    expect(await titles(online, 'nic takiego'), isEmpty);
  });

  test('invitations are told apart from own events (Google omits organizer.self when false)', () {
    gcal.Event ev(Map<String, Object?> organizer) => gcal.Event.fromJson({'organizer': organizer});
    expect(organizes(ev({'email': 'marek@example.com', 'displayName': 'Marek'}), 'anna@gmail.com'), isFalse); // invitation
    expect(organizes(ev({'email': 'anna@gmail.com', 'self': true}), 'anna@gmail.com'), isTrue); // own event
    expect(organizes(ev({'email': 'team@group.calendar.google.com'}), 'team@group.calendar.google.com'), isTrue); // shared calendar's own event
    expect(organizes(gcal.Event(), 'anna@gmail.com'), isTrue);
  });

  test('day slots: clashes, overlaps, clipping and the hour range', () {
    final d = DateTime(2026, 10, 30);
    DateTime at(double h) => DateTime(2026, 10, 30).add(Duration(minutes: (h * 60).round()));
    final xs = slotsOf(d, [
      Ev('demo', 'w', at(14), at(15)),
      Ev('review', 'w', at(14.5), at(15.5)),
      Ev('call', 'w', at(15.25), at(16.5)),
      Ev('late', 'p', at(22.25), at(24.5)),
      Ev('all day', 'p', d, at(24), allDay: true),
    ]);
    expect(xs.map((x) => x.e.title), ['demo', 'review', 'call', 'late']);
    expect(xs.map((x) => x.coll), [false, true, true, false]);
    expect(xs.map((x) => x.base), [true, false, false, false]);
    expect(xs.last.end, 1440); // clipped at midnight
    expect(hourRange(xs), (8, 24));
    expect(hourRange(const []), (8, 22));
  });

  test('.ics: import reads zones, all-day, durations, repeats; export round-trips', () {
    tzdata.initializeTimeZones();
    const file = 'BEGIN:VCALENDAR\r\nBEGIN:VTIMEZONE\r\nTZID:Europe/Warsaw\r\nBEGIN:STANDARD\r\nDTSTART:19701025T030000\r\nEND:STANDARD\r\nEND:VTIMEZONE\r\n'
        'BEGIN:VEVENT\r\nUID:a@x\r\nDTSTART;TZID=Europe/Warsaw:20261030T140000\r\nDTEND;TZID=Europe/Warsaw:20261030T150000\r\n'
        'SUMMARY:Demo\\, sprint\r\nLOCATION:Sala 4B\r\nDESCRIPTION:line one\\nline two that is long enough to be\r\n  folded\r\n'
        'RRULE:FREQ=WEEKLY;BYDAY=FR\r\nEXDATE;TZID=Europe/Warsaw:20261106T140000\r\nBEGIN:VALARM\r\nTRIGGER:-PT10M\r\nEND:VALARM\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nUID:b@x\r\nDTSTART;VALUE=DATE:20261101\r\nSUMMARY:Wszystkich Świętych\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nUID:c@x\r\nDTSTART:20261031T090000Z\r\nDURATION:PT1H30M\r\nSUMMARY:Call\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nUID:a@x\r\nRECURRENCE-ID;TZID=Europe/Warsaw:20261113T140000\r\nDTSTART;TZID=Europe/Warsaw:20261113T160000\r\nSUMMARY:Moved\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nUID:d@x\r\nSTATUS:CANCELLED\r\nDTSTART:20261031T090000Z\r\nSUMMARY:Gone\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
    final all = parseIcs(file, local: 'Europe/Warsaw');
    // The changed occurrence comes last, with its series' UID and the start it replaces.
    expect(all.map((e) => e.summary), ['Demo, sprint', 'Wszystkich Świętych', 'Call', 'Moved']);
    expect([all.last.iCalUID, all.last.originalStartTime!.dateTime!.toUtc(), all.last.recurrence], ['a@x', DateTime.utc(2026, 11, 13, 13), isEmpty]);
    expect(icsKey(all.last), 'a@x|${DateTime.utc(2026, 11, 13, 13).millisecondsSinceEpoch}');
    // On the phone the change replaces that occurrence of the series.
    final tmp = Directory.systemTemp.createTempSync('cal');
    final lc = LocalCalendar(File('${tmp.path}/local.json'));
    final cid = lc.createCalendar('X');
    lc.importEvents(cid, all);
    final week = lc.events([Cal(cid, 'X', shared: false, holiday: false, shape: Shape.dot, on: true)], DateTime(2026, 11, 12), DateTime(2026, 11, 15));
    expect(week.map((e) => (e.title, e.start.toUtc())), [('Moved', DateTime.utc(2026, 11, 13, 15))]);
    tmp.deleteSync(recursive: true);
    final evs = all.take(3).toList();
    expect(evs.map((e) => e.summary), ['Demo, sprint', 'Wszystkich Świętych', 'Call']);
    final demo = evs.first;
    expect(demo.iCalUID, 'a@x');
    expect(demo.start!.dateTime!.toUtc(), DateTime.utc(2026, 10, 30, 13)); // CET, after the October change
    expect(demo.start!.timeZone, 'Europe/Warsaw');
    expect(demo.description, 'line one\nline two that is long enough to be folded');
    expect(demo.recurrence, ['RRULE:FREQ=WEEKLY;BYDAY=FR', 'EXDATE;TZID=Europe/Warsaw:20261106T140000']);
    expect(evs[1].start!.date, DateTime.utc(2026, 11, 1));
    expect(evs[1].end!.date, DateTime.utc(2026, 11, 2));
    expect(evs[2].end!.dateTime!.toUtc(), DateTime.utc(2026, 10, 31, 10, 30));

    final out = writeIcs(evs, local: 'Europe/Warsaw');
    expect(out.split('\r\n').every((line) => utf8.encode(line).length <= 75), isTrue);
    expect(out, contains('DTSTART;TZID=Europe/Warsaw:20261030T140000'));
    expect(out, contains('DTSTART;VALUE=DATE:20261101'));
    final again = parseIcs(out, local: 'Europe/Warsaw');
    String key(e) => '${e.summary}|${e.iCalUID}|${e.description}|${e.recurrence}|${e.start!.toJson()}|${e.end!.toJson()}';
    expect(again.map(key), evs.map(key));
  });

  test('address subscription: a failed copy takes the new calendar back', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) => r.response
      ..write('BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:x\r\nDTSTART:20261107T150000Z\r\nSUMMARY:M\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n')
      ..close());
    addTearDown(server.close);
    final g = _FailingSubGoogle();
    final store = Store(g, Directory.systemTemp.createTempSync());
    await store.start();
    await expectLater(store.subscribe('http://127.0.0.1:${server.port}/x.ics'), throwsA(isA<StateError>()));
    expect(store.subscriptions, isEmpty);
    expect(g.deletedCalendars, ['sub1']);
  });

  test('address subscription: waits and tries again when Google hits its rate limit', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) => r.response
      ..write('BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:x\r\nDTSTART:20261107T150000Z\r\nSUMMARY:M\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n')
      ..close());
    addTearDown(server.close);
    final g = _LimitedSubGoogle();
    final store = Store(g, Directory.systemTemp.createTempSync());
    await store.start();
    await store.subscribe('http://127.0.0.1:${server.port}/x.ics');
    expect(g.imported, ['x']);
    expect(g.tries, 2);
  });

  test('names sort the Polish way', () {
    final names = ['Zimbabwe', 'Łotwa', 'Luksemburg', 'Macedonia', 'Święta Lucia', 'Szwecja', 'Tajlandia']..sort((a, b) => sortKey(a).compareTo(sortKey(b)));
    expect(names, ['Luksemburg', 'Łotwa', 'Macedonia', 'Szwecja', 'Święta Lucia', 'Tajlandia', 'Zimbabwe']);
  });

  test('own calendars get different shapes until all 22 are used', () {
    final used = {Shape.square}; // picked by the user for another calendar
    final shapes = [for (var n = 0; n < 23; n++) freeShape(used, n)];
    expect(ownShapes.length, 22);
    expect(shapes.take(21).toSet().length, 21);
    expect(shapes.take(21), isNot(contains(Shape.square)));
    expect(shapes.take(21).any((s) => s == Shape.ring || s == Shape.dash), isFalse);
  });

  test('ISO week numbers', () {
    expect(isoWeek(DateTime(2026, 10, 30)), 44);
    expect(isoWeek(DateTime(2027, 1, 1)), 53); // Friday: belongs to the last week of 2026
    expect(isoWeek(DateTime(2026, 1, 1)), 1);
    expect(isoWeek(DateTime(2024, 12, 30)), 1);
  });

  test('"delete this and following" ends the series just before the occurrence', () {
    expect(endRuleBefore('RRULE:FREQ=WEEKLY;COUNT=10;BYDAY=FR', DateTime.utc(2026, 10, 30, 13), allDay: false),
        'RRULE:FREQ=WEEKLY;BYDAY=FR;UNTIL=20261030T125959Z');
    expect(endRuleBefore('RRULE:FREQ=DAILY;UNTIL=20271231', DateTime(2026, 11, 1), allDay: true), 'RRULE:FREQ=DAILY;UNTIL=20261031');
    expect(endRuleBefore('EXDATE:20261106T130000Z', DateTime(2026, 11, 1), allDay: false), 'EXDATE:20261106T130000Z');
  });

  test('events and calendars come from the disk cache when Google is unreachable', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    final dir = Directory.systemTemp.createTempSync();
    final online = Store(_FakeGoogle(), dir);
    await online.start();
    final today = dayOf(DateTime.now());
    online.on(today);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final fetched = online.on(today)!;
    expect(fetched, isNotEmpty);

    final offline = Store(_OfflineGoogle(), dir);
    await offline.start();
    expect(offline.signedIn, isTrue);
    expect(offline.cals.map((c) => c.name), contains('Praca'));
    expect(offline.on(today), isNull); // loading: cache is read asynchronously
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(offline.on(today)!.map((e) => e.title), fetched.map((e) => e.title));
    expect(offline.error, isNotNull);
  });

  test('calendars on this phone: first calendar, save, move, import, export, delete, kept when Google is disconnected', () async {
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync();
    final store = Store(_OfflineGoogle(), dir);
    await store.start();
    await store.finishOnboarding(); // "continue without account"
    expect(store.cals.map((c) => c.name), ['My calendar']);
    final mine = store.cals.single;
    expect(store.isLocal(mine.id), isTrue);
    expect(store.writable, [mine]);

    final day = DateTime(2026, 11, 9);
    await store.save(Ev('Dentysta', mine.id, DateTime(2026, 11, 9, 10), DateTime(2026, 11, 9, 11), location: 'Gabinet'));
    store.on(day);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    var e = store.on(day)!.single;
    expect((e.title, e.location, e.start.hour, e.reminder), ('Dentysta', 'Gabinet', 10, 10)); // global default reminder

    // Kept on disk: a new start reads it back; moving to another phone calendar keeps one copy.
    await store.createCalendar('Dom', onPhone: true);
    final again = Store(_OfflineGoogle(), dir);
    await again.start();
    final home = again.cals.firstWhere((c) => c.name == 'Dom');
    expect(home.shape, isNot(mine.shape));
    again.on(day);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    e = again.on(day)!.single;
    await again.save(Ev('Dentysta 2', home.id, e.start, e.end, id: e.id), fromCal: mine.id);
    again.on(day);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(again.on(day)!.map((e) => (e.title, e.calId)), [('Dentysta 2', home.id)]);

    // .ics in and out; importing the same file again replaces instead of doubling.
    final ics = await again.readIcs('BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:a1\r\nSUMMARY:Imported\r\n'
        'DTSTART;VALUE=DATE:20261109\r\nDTEND;VALUE=DATE:20261110\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n');
    expect(await again.importIcs(ics, mine.id, (_) {}), 0);
    expect(await again.importIcs(ics, mine.id, (_) {}), 0);
    again.on(day);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(again.on(day)!.map((e) => e.title), unorderedEquals(['Imported', 'Dentysta 2']));
    expect(await again.exportIcs(), allOf(contains('SUMMARY:Imported'), contains('SUMMARY:Dentysta 2')));

    await again.delete(again.on(day)!.firstWhere((e) => e.title == 'Imported'), DeleteScope.one, notify: false);
    again.on(day);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(again.on(day)!.map((e) => e.title), ['Dentysta 2']);

    await again.forget(keepLocal: true); // 05.4 disconnect Google
    expect(again.cals.map((c) => c.name), ['My calendar', 'Dom']);
    await again.forget(); // 05.5 clear data
    expect(again.cals, isEmpty);
  });

  test('incremental sync: Google is asked what changed, and only changed calendars are fetched again', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    final dir = Directory.systemTemp.createTempSync();
    final now = DateTime.now().year;
    // An old cache (plain list, before sync tokens) must be fetched again in full.
    File('${dir.path}/events_${now - 1}.json').writeAsStringSync('[]');
    final g = _FakeGoogle();
    final store = Store(g, dir);
    await store.start();
    final shown = {for (final c in store.cals) if (c.on) c.id}; // p, w, f, ola, h (design is hidden)
    expect({for (final f in g.fetched) f.substring(0, f.lastIndexOf('@'))}, shown); // first start: everything once
    expect(g.fetched.every((f) => f.endsWith('@$now')), isTrue);

    g.fetched.clear();
    await store.refresh(); // nothing changed in Google
    expect(g.fetched, isEmpty);
    expect(g.changeCalls.toSet(), shown);

    store.on(DateTime(now - 1, 6)); // last year: its old cache knows no calendars, so all are fetched
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(g.fetched.toSet(), {for (final id in shown) '$id@${now - 1}'});

    g.fetched.clear();
    g.version['w'] = 1; // someone edits the Work calendar
    await store.refresh();
    expect(g.fetched.toSet(), {'w@$now', 'w@${now - 1}'}); // both years in memory, Work only

    // After a write only that calendar is asked, and fetched only if Google reports a change.
    g.fetched.clear();
    g.changeCalls.clear();
    await store.respond(_invitation(), 'accepted');
    expect(g.changeCalls, ['p']);
    expect(g.fetched, isEmpty);

    // A new run (nothing in memory): a changed calendar is dropped from other cached years and fetched when opened.
    final again = Store(g, dir);
    await again.start();
    g.fetched.clear();
    g.version['f'] = 1;
    await again.refresh();
    expect(g.fetched, ['f@$now']); // current year at once
    again.on(DateTime(now - 1, 6));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(g.fetched, ['f@$now', 'f@${now - 1}']); // last year when opened, only Family

    // A calendar switched on is fetched (it missed its changes while hidden).
    g.fetched.clear();
    await again.toggle(again.cal('design')!, true);
    again.on(DateTime(now, 6));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(g.fetched, ['design@$now']);
  });

  test('incremental sync puts changed single events in place without fetching; a changed series is fetched', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    final g = _FakeGoogle();
    final store = Store(g, Directory.systemTemp.createTempSync());
    await store.start();
    final d = dayOf(DateTime.now());
    Future<List<String>> titles() async {
      store.on(d);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return [for (final e in store.on(d)!) e.title];
    }

    g.fetched.clear();
    gcal.EventDateTime at(int h) => gcal.EventDateTime(dateTime: DateTime(d.year, d.month, d.day, h).toUtc());
    g.version['w'] = 1;
    g.pending['w'] = [gcal.Event(id: 'n1', summary: 'Lunch', start: at(13), end: at(14))];
    await store.refresh();
    expect(g.fetched, isEmpty); // applied from the change itself
    expect(await titles(), contains('Lunch'));

    g.version['w'] = 2;
    g.pending['w'] = [gcal.Event(id: 'n1', status: 'cancelled')];
    await store.refresh();
    expect(g.fetched, isEmpty);
    expect(await titles(), isNot(contains('Lunch')));

    g.version['w'] = 3;
    g.pending['w'] = [gcal.Event(id: 's1', summary: 'Yoga', recurrence: ['RRULE:FREQ=WEEKLY'], start: at(7), end: at(8))];
    await store.refresh();
    expect(g.fetched, ['w@${d.year}']); // a series: Google expands it, so the calendar is fetched

    // A series deleted elsewhere: Google reports only its id, cancelled. Its occurrences (here the sprint demo,
    // an occurrence of series "demo") disappear without a fetch.
    expect(await titles(), contains(_s('Demo sprintu', 'Sprint demo')));
    g.fetched.clear();
    g.version['w'] = 4;
    g.pending['w'] = [gcal.Event(id: 'demo', status: 'cancelled')];
    await store.refresh();
    expect(g.fetched, isEmpty);
    expect(await titles(), isNot(contains(_s('Demo sprintu', 'Sprint demo'))));
  });

  test('automatic refreshes reload the calendar list at most every 6 hours; a pull always does', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    final g = _CountingGoogle();
    final store = Store(g, Directory.systemTemp.createTempSync());
    await store.start();
    await store.refresh(auto: true);
    final n = g.calendarCalls;
    await store.refresh(auto: true);
    expect(g.calendarCalls, n);
    await store.refresh();
    expect(g.calendarCalls, n + 1);
  });

  test('repeat rules expand into occurrences', () {
    final start = DateTime(2026, 1, 31, 9);
    List<String> days(List<String> lines, {DateTime? from, DateTime? to, bool allDay = false}) => [
          for (final t in occurrences(lines, start, from ?? DateTime(2026), to ?? DateTime(2027), allDay: allDay))
            DateFormat('MM-dd HH').format(t),
        ];
    expect(days(['RRULE:FREQ=DAILY;INTERVAL=2;COUNT=3']), ['01-31 09', '02-02 09', '02-04 09']);
    // Monthly on the 31st skips shorter months; UNTIL counts its own day.
    expect(days(['RRULE:FREQ=MONTHLY;UNTIL=20260531T235959Z']), ['01-31 09', '03-31 09', '05-31 09']);
    expect(days(['RRULE:FREQ=WEEKLY;BYDAY=MO,WE;COUNT=4']), ['02-02 09', '02-04 09', '02-09 09', '02-11 09']);
    expect(days(['RRULE:FREQ=MONTHLY;BYDAY=-1FR;COUNT=2']), ['02-27 09', '03-27 09']);
    expect(days(['RRULE:FREQ=YEARLY;COUNT=2']), ['01-31 09']); // 2027 is outside [from, to)
    expect(days(['RRULE:FREQ=DAILY;COUNT=3', 'EXDATE:20260201T090000']), ['01-31 09', '02-02 09']);
    // COUNT counts from the series start even when the range starts later.
    expect(days(['RRULE:FREQ=DAILY;COUNT=3'], from: DateTime(2026, 2, 2)), ['02-02 09']);
    // "This and following" from the 3rd of 5: 3 are left.
    expect(continueRule('RRULE:FREQ=DAILY;COUNT=5', start, DateTime(2026, 2, 2, 9)), 'RRULE:FREQ=DAILY;COUNT=3');
    // Daylight saving: the wall-clock hour stays.
    expect(days(['RRULE:FREQ=WEEKLY;COUNT=10'], from: DateTime(2026, 3, 27), to: DateTime(2026, 4, 5)), ['03-28 09', '04-04 09']);
  });

  test('repeating events on this phone: change one, this and following, delete one and following', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store(_OfflineGoogle(), Directory.systemTemp.createTempSync());
    await store.start();
    await store.finishOnboarding();
    final cal = store.cals.single.id;
    Future<List<(String, int)>> week() async {
      store.on(DateTime(2026, 11, 9));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return [
        for (var d = 9; d <= 15; d++)
          for (final e in store.on(DateTime(2026, 11, d))!) (e.title, e.start.day),
      ];
    }

    await store.save(Ev('Gym', cal, DateTime(2026, 11, 9, 18), DateTime(2026, 11, 9, 19), recurrence: const ['RRULE:FREQ=DAILY;COUNT=5']));
    expect(await week(), [for (var d = 9; d <= 13; d++) ('Gym', d)]);
    final tue = store.on(DateTime(2026, 11, 10))!.single;
    expect(await store.recurrence(cal, tue.recurringId!), ['RRULE:FREQ=DAILY;COUNT=5']);

    // Only Tuesday: new title, an hour later.
    await store.save(Ev('Gym late', cal, DateTime(2026, 11, 10, 19), DateTime(2026, 11, 10, 20), id: tue.id, recurringId: tue.recurringId));
    expect((await week())[1], ('Gym late', 10));

    // Wednesday deleted alone, then Friday and following.
    await week();
    await store.delete(store.on(DateTime(2026, 11, 11))!.single, DeleteScope.one, notify: false);
    await week();
    await store.delete(store.on(DateTime(2026, 11, 13))!.single, DeleteScope.following, notify: false);
    expect(await week(), [('Gym', 9), ('Gym late', 10), ('Gym', 12)]);

    // Thursday and following renamed: the old series ends before it, a new one starts there.
    final thu = store.on(DateTime(2026, 11, 12))!.single;
    await store.saveSeries(Ev('Swim', cal, thu.start, thu.end, id: thu.id, recurringId: thu.recurringId), DeleteScope.following,
        originalStart: thu.start);
    expect(await week(), [('Gym', 9), ('Gym late', 10), ('Swim', 12)]);

    // The whole first series moved by an hour; its changed Tuesday goes back to the series.
    final mon = store.on(DateTime(2026, 11, 9))!.single;
    await store.saveSeries(Ev('Gym', cal, mon.start.add(const Duration(hours: 1)), mon.end.add(const Duration(hours: 1)),
        id: mon.id, recurringId: mon.recurringId), DeleteScope.all, originalStart: mon.start);
    expect(await week(), [('Gym', 9), ('Gym', 10), ('Gym', 11), ('Swim', 12)]);
    expect(store.on(DateTime(2026, 11, 9))!.single.start.hour, 19);
    expect(await store.exportIcs(), allOf(contains('RRULE:FREQ=DAILY;UNTIL='), contains('SUMMARY:Swim')));
  });

  test('without Google an address subscription goes to a calendar on this phone and follows the file', () async {
    SharedPreferences.setMockInitialValues({});
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null; // talk to the local server below
    addTearDown(() => HttpOverrides.global = overrides);
    String feed(List<String> uids) => [
          'BEGIN:VCALENDAR', 'X-WR-CALNAME:Liga', //
          for (final u in uids) ...['BEGIN:VEVENT', 'UID:$u', 'DTSTART:20261107T150000Z', 'SUMMARY:Mecz $u', 'END:VEVENT'],
          'END:VCALENDAR',
        ].join('\r\n');
    var body = feed(['a', 'b']);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) => r.response
      ..write(body)
      ..close());
    addTearDown(server.close);
    final store = Store(_OfflineGoogle(), Directory.systemTemp.createTempSync());
    await store.start();
    await store.finishOnboarding();

    expect(await store.subscribe('http://127.0.0.1:${server.port}/liga.ics'), 'Liga');
    final liga = store.cals.firstWhere((c) => c.name == 'Liga');
    expect(store.isLocal(liga.id), isTrue);
    expect(store.writable.map((c) => c.name), ['My calendar']); // read-only copy
    Future<List<String>> titles() async {
      store.on(DateTime(2026, 11, 7));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return [for (final e in store.on(DateTime(2026, 11, 7))!) e.title]..sort();
    }

    expect(await titles(), ['Mecz a', 'Mecz b']);
    body = feed(['b']);
    await store.refreshSubscriptions(force: true);
    expect(await titles(), ['Mecz b']);
    await store.unsubscribe(store.cal(liga.id)!);
    expect(store.cals.map((c) => c.name), ['My calendar']);
  });

  test('address subscription: copies the file, skips it unchanged, drops events that left it', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    String feed(List<String> uids) => [
          'BEGIN:VCALENDAR', 'X-WR-CALNAME:Liga', //
          for (final u in uids) ...['BEGIN:VEVENT', 'UID:$u', 'DTSTART:20261107T150000Z', 'SUMMARY:Mecz $u', 'END:VEVENT'],
          'END:VCALENDAR',
        ].join('\r\n');
    // The test binding answers every HttpClient request with 400; this test talks to its own local server.
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    var body = feed(['a', 'b']);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) => r.response
      ..write(body)
      ..close());
    addTearDown(server.close);
    final g = _SubGoogle();
    final store = Store(g, Directory.systemTemp.createTempSync());
    await store.start();

    expect(await store.subscribe('http://127.0.0.1:${server.port}/liga.ics'), 'Liga');
    expect(store.subscriptions, {'sub1': 'http://127.0.0.1:${server.port}/liga.ics'});
    expect(g.imported, ['a', 'b']);
    expect(store.writable.map((c) => c.id), isNot(contains('sub1')));

    await store.refreshSubscriptions(force: true); // same file: nothing sent to Google
    expect(g.imported, ['a', 'b']);

    body = feed(['b']);
    await store.refreshSubscriptions(force: true);
    expect(g.imported, ['b']); // 'b' did not change, so it was not sent again; 'a' left the file and was deleted
    expect(g.deleted, ['id-a']);
  });

  test('repeat rules round-trip and read like the mockup', () async {
    final pl = await AppLocalizations.delegate.load(const Locale('pl'));
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final r = Rule.parse('RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,FR')!;
    expect(r.describe(pl, 'pl'), 'Co 2 tygodnie we wtorek i piątek, bez końca.');
    expect(r.describe(en, 'en'), 'Every 2 weeks on Tuesday and Friday, forever.');
    expect(r.format(), 'RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,FR');
    expect(Rule.parse('RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=10')!.describe(pl, 'pl'),
        'Co tydzień w poniedziałek, środę i piątek, 10 razy.');
    final until = Rule.parse('RRULE:FREQ=DAILY;UNTIL=20261231T225959Z')!;
    expect(until.until, DateTime(2026, 12, 31));
    expect(until.format(), 'RRULE:FREQ=DAILY;UNTIL=20261231T235959Z');
    expect(Rule.parse('RRULE:FREQ=MONTHLY;INTERVAL=3')!.describe(pl, 'pl'), 'Co 3 miesiące, bez końca.');
    expect(Rule.parse('RRULE:FREQ=YEARLY;COUNT=1')!.describe(pl, 'pl'), 'Co rok, 1 raz.');
    // Parts the screen does not edit survive a round trip.
    expect(Rule.parse('RRULE:FREQ=MONTHLY;BYDAY=1MO')!.format(), 'RRULE:FREQ=MONTHLY;BYDAY=1MO');
    expect(Rule.parse('EXDATE:20261106'), isNull);
  });

  test('notification plan: reminders, all-day, daily summary', () async {
    final pl = await AppLocalizations.delegate.load(const Locale('pl'));
    await initializeDateFormatting();
    final now = DateTime(2026, 10, 30, 13, 0);
    final evs = [
      Ev('Demo sprintu', 'w', DateTime(2026, 10, 30, 14), DateTime(2026, 10, 30, 15), id: 'a', reminder: 15, location: 'Sala 4B'),
      Ev('Bez przypomnienia', 'w', DateTime(2026, 10, 30, 16), DateTime(2026, 10, 30, 17), id: 'b', customReminder: true),
      Ev('Domyślne', 'w', DateTime(2026, 10, 31, 10), DateTime(2026, 10, 31, 11), id: 'c'),
      Ev('Odrzucone', 'w', DateTime(2026, 10, 31, 12), DateTime(2026, 10, 31, 13), id: 'd', organizer: false,
          guests: const [Guest('Ja', 'ja@x.pl', 'declined', self: true)]),
      Ev('Wszystkich Świętych', 'h', DateTime(2026, 11, 1), DateTime(2026, 11, 2), id: 'e', allDay: true),
      Ev('Minione', 'w', DateTime(2026, 10, 30, 9), DateTime(2026, 10, 30, 10), id: 'f', reminder: 10),
    ];
    final p = plan(evs, now, const NotifyPrefs(), pl, 'pl');
    final byTitle = {for (final n in p) n.title: n};
    expect(byTitle['Demo sprintu']!.at, DateTime(2026, 10, 30, 13, 45));
    expect(byTitle['Demo sprintu']!.body, 'Za 15 min · 14:00–15:00 · Sala 4B');
    expect(byTitle.containsKey('Bez przypomnienia'), isFalse); // "none" chosen in Google
    expect(byTitle['Domyślne']!.at, DateTime(2026, 10, 31, 9, 50)); // app default: 10 min
    expect(byTitle.containsKey('Odrzucone'), isFalse);
    expect(byTitle['Wszystkich Świętych']!.at, DateTime(2026, 10, 31, 9)); // 9:00 the day before
    expect(byTitle.containsKey('Minione'), isFalse);
    // Summaries: not for today (7:30 has passed), yes for the 31st with its two timed events (declined one left out).
    final summaries = [for (final n in p) if (n.summary) n];
    expect(summaries.map((n) => n.at), [DateTime(2026, 10, 31, 7, 30)]);
    expect(summaries.single.title, 'Dziś: 1 wydarzenie');
    expect(plan(evs, now, const NotifyPrefs(summary: false, allDayAt: -1, defaultReminder: -1), pl, 'pl').map((n) => n.title), ['Demo sprintu']);
  });

  testWidgets('marquee waits, runs until its copy is back at the start, then waits again', (t) async {
    await t.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: SizedBox(width: 60, child: Marquee('A VERY LONG CALENDAR NAME', style: TextStyle(fontSize: 11)))),
    ));
    await t.pump(); // post-frame start
    double x() => t.widget<Transform>(find.byType(Transform)).transform.getTranslation().x;
    await t.pump(const Duration(milliseconds: 1000));
    expect(x(), 0); // still in the first pause
    await t.pump(const Duration(milliseconds: 1000));
    expect(x(), lessThan(0)); // scrolling
    const turn = 25 * 11 + 32.0; // Ahem test font: every glyph is fontSize wide; plus the gap before the copy
    await t.pump(Duration(milliseconds: (turn / 30 * 1000).round() - 510)); // 0.5 s of the run is behind us
    expect(x(), closeTo(-turn, 1)); // the copy is where the text began
    await t.pump(const Duration(milliseconds: 1000));
    expect(x(), 0); // waiting at the start again, which looks the same
    expect(find.text('A VERY LONG CALENDAR NAME'), findsNWidgets(2)); // text and its copy
    await t.pumpWidget(const SizedBox()); // dispose the repeating controller
  });

  testWidgets('marquee stays still when the text fits', (t) async {
    await t.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: SizedBox(width: 200, child: Marquee('SHORT', style: TextStyle(fontSize: 11)))),
    ));
    await t.pump();
    expect(find.byType(Transform), findsNothing);
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('app lock covers the app at start until unlocked', (t) async {
    await _fonts();
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true, 'appLock': true});
    t.platformDispatcher.localesTestValue = const [Locale('pl')];
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final store = Store(_FakeGoogle(), Directory.systemTemp.createTempSync());
    await t.runAsync(store.start);
    await t.pumpWidget(App(store));
    await t.pump();
    await t.pump();
    expect(find.text('Kalendarz jest zablokowany'), findsOneWidget);
    await t.pumpWidget(const SizedBox()); // stops the minute ticker
  });

  testWidgets('pulling down on the month grid refreshes', (t) async {
    await _fonts();
    await initializeDateFormatting();
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    t.view.physicalSize = const Size(390, 1000); // tall enough for the fixed grid (a phone like the owner's)
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.localesTestValue = const [Locale('pl')];
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final g = _CountingGoogle();
    final store = Store(g, Directory.systemTemp.createTempSync());
    await t.runAsync(store.start);
    await t.pumpWidget(App(store));
    await t.pump();
    final before = g.calendarCalls;
    await t.fling(find.text('15').first, const Offset(0, 300), 1000); // on the grid, not the list
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
    expect(g.calendarCalls, greaterThan(before)); // Store.refresh reloaded the calendars
    await t.pumpWidget(const SizedBox()); // stops the minute ticker
  });

  testWidgets('tapping a view tab twice quickly jumps back to today', (t) async {
    await _fonts();
    await initializeDateFormatting();
    SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.localesTestValue = const [Locale('pl')];
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final store = Store(_FakeGoogle(), Directory.systemTemp.createTempSync());
    await t.runAsync(store.start);
    await t.pumpWidget(App(store));
    await t.pump();
    await t.tap(find.text('DZIEŃ'));
    await t.pump();
    await t.pump(const Duration(seconds: 1)); // the view switch animation leaves one view
    await t.pump();
    final weekday = DateFormat.EEEE('pl').format(DateTime.now()).toUpperCase();
    expect(find.text(weekday), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await t.tap(find.byTooltip('Następny'));
      await t.pump(); // the first frame starts the animation clock
      await t.pump(const Duration(seconds: 1));
      await t.pump(); // the old view leaves after its animation ends
    }
    expect(find.text(weekday), findsNothing);
    await t.tap(find.text('DZIEŃ'));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('DZIEŃ'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(find.text(weekday), findsOneWidget);
    await t.pumpWidget(const SizedBox()); // stops the minute ticker
  });

  group('screens', () {
    setUpAll(() async {
      await _fonts();
      await initializeDateFormatting();
    });

    Future<void> shot(WidgetTester t, String name,
        {int tab = -1,
        bool onboarded = true,
        Brightness b = Brightness.dark,
        Widget Function(Store)? page,
        String? tapText,
        Future<void> Function(WidgetTester)? act,
        void Function(Store)? setup,
        Map<String, Object> prefs = const {}}) async {
      SharedPreferences.setMockInitialValues({'onboarded': onboarded, 'google': onboarded, 'language': ?_lang, ...prefs});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.localesTestValue = const [Locale('pl')];
      t.platformDispatcher.platformBrightnessTestValue = b;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final store = Store(_FakeGoogle(), Directory.systemTemp.createTempSync());
      final key = GlobalKey();
      await t.runAsync(store.start);
      setup?.call(store);
      await t.pumpWidget(RepaintBoundary(key: key, child: App(store)));
      await t.pump();
      // Fixed pumps instead of pumpAndSettle: marquees and the minute ticker under the page never settle.
      if (page != null) {
        Navigator.of(t.element(find.byType(Scaffold).first)).push(MaterialPageRoute(builder: (_) => page(store)));
        await t.pump();
        await t.pump(const Duration(milliseconds: 600));
      }
      if (tapText != null) {
        await t.tap(find.text(tapText).last);
        await t.pump();
        await t.pump(const Duration(milliseconds: 600));
      }
      if (tab >= 0) {
        await t.tap(find.text([_l.year, _l.month, _l.week, _l.day][tab].toUpperCase()));
        await t.pump();
        await t.pump(const Duration(seconds: 1)); // the view switch animation ends
        await t.pump();
      }
      await act?.call(t);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // fake event load
      await t.pump();
      await t.pump(const Duration(seconds: 2)); // entrance animations (motion.dart) finish
      expect(t.takeException(), isNull);
      await t.runAsync(() async {
        final img = await t.renderObject<RenderRepaintBoundary>(find.byKey(key)).toImage();
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$_out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
      // The minute ticker in Home must not outlive the test.
      await t.pumpWidget(const SizedBox());
    }

    testWidgets('language', (t) => shot(t, '01_0_language', onboarded: false));
    testWidgets('welcome', (t) => shot(t, '01_1_welcome', onboarded: false, page: (s) => Welcome(s)));
    testWidgets('syncing', (t) async {
      final store = Store(_FakeGoogle(), Directory.systemTemp.createTempSync());
      await t.runAsync(store.start);
      await t.runAsync(store.loadCalendars);
      await shot(t, '01_4_syncing', onboarded: false, page: (_) => Syncing(store));
    });
    testWidgets('choose', (t) async {
      final store = Store(_FakeGoogle(), Directory.systemTemp.createTempSync());
      await t.runAsync(store.start);
      await t.runAsync(store.loadCalendars);
      await shot(t, '01_3_choose', onboarded: false, page: (_) => Choose(store, onboarding: true));
    });
    testWidgets('connect', (t) => shot(t, '01_2_connect', onboarded: false, page: (s) => Connect(s)));
    testWidgets('search', (t) => shot(t, '02_5_search', page: (s) => Search(s, backLabel: _s('Miesiąc', 'Month')), act: (t) async {
          await t.enterText(find.byType(TextField), 'demo');
          await t.pump(const Duration(milliseconds: 500)); // debounce
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await t.pump();
        }));
    testWidgets('event', (t) => shot(t, '03_1_event', page: (s) => EventDetails(_demo(), s)));
    testWidgets('new event', (t) => shot(t, '03_2_new_event', page: (s) => EventEdit(s)));
    testWidgets('edit event', (t) => shot(t, '03_2_edit_event', page: (s) => EventEdit(s, ev: _demo())));
    testWidgets('custom repeat', (t) => shot(t, '03_3_custom_repeat',
        page: (_) => CustomRepeat(rule: Rule.parse('RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,FR')!, start: DateTime.now())));
    testWidgets('invite', (t) => shot(t, '03_4_invite', page: (s) {
          s.on(DateTime.now()); // loads people for suggestions
          return Invite(s,
              subtitle: 'Demo sprintu · Pt 30 paź',
              initial: (guests: const [Guest('Magda Lewandowska', 'magda.l@gmail.com', 'needsAction')], invite: true, modify: false, see: true),
              sendLabel: 'Wyślij');
        }));
    testWidgets('invitation', (t) => shot(t, '03_5_invitation', page: (s) => EventDetails(_invitation(), s)));
    testWidgets('delete dialog', (t) => shot(t, '06_2_delete', page: (s) => EventDetails(_demo(), s), tapText: _l.delete.toUpperCase()));
    testWidgets('year', (t) => shot(t, '02_1_year', tab: 0));
    testWidgets('month', (t) => shot(t, '02_2_month'));
    testWidgets('week', (t) => shot(t, '02_3_week', tab: 2));
    testWidgets('day', (t) => shot(t, '02_4_day', tab: 3));
    testWidgets('empty day', (t) => shot(t, '06_1_empty_day', tab: 3, act: (t) async {
          for (var i = 0; i < 3; i++) {
            await t.tap(find.byTooltip(_l.following));
            await t.pump();
            await t.pump(const Duration(seconds: 1)); // the old day slides out
            await t.pump();
          }
        }));
    testWidgets('save repeating', (t) => shot(t, '03_2_save_repeating', page: (s) => EventEdit(s, ev: _demo()), tapText: _l.save.toUpperCase()));
    testWidgets('sync conflict', (t) => shot(t, '06_3_conflict', page: (s) => EventEdit(s, ev: _single()), tapText: _l.save.toUpperCase(), act: (t) async {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // save reaches the fake Google
          await t.pump();
          await t.pump(const Duration(milliseconds: 600));
        }));
    testWidgets('calendars', (t) => shot(t, '04_1_calendars', page: (s) => Calendars(s, backLabel: _s('Miesiąc', 'Month'))));
    testWidgets('add calendar', (t) => shot(t, '04_2_add_calendar', page: (s) => AddCalendar(s)));
    testWidgets('add calendar on the phone', (t) => shot(t, '04_2_add_calendar_phone', page: (s) => AddCalendar(s), tapText: _l.onPhone.toUpperCase()));
    testWidgets('calendars without Google', (t) => shot(t, '04_1_calendars_phone', onboarded: false, page: (s) => Calendars(s, backLabel: _s('Miesiąc', 'Month')),
        act: (t) async {
          await t.runAsync(() => t.element(find.byType(Scaffold).first).findAncestorWidgetOfExactType<App>()!.store.finishOnboarding());
          await t.pump();
        }));
    testWidgets('markers', (t) => shot(t, 'markers', page: (s) => Scaffold(
          body: Center(
            child: Wrap(spacing: 36, runSpacing: 36, children: [
              for (final m in Shape.values) Transform.scale(scale: 3, child: Marker(m)),
            ]),
          ),
        )));
    testWidgets('subscribe dialog', (t) => shot(t, '04_2_subscribe', page: (s) => AddCalendar(s), tapText: _l.subscribeUrl));
    testWidgets('holidays', (t) => shot(t, '04_3_holidays', page: (s) => Holidays(s)));
    testWidgets('share', (t) => shot(t, '04_4_share', page: (s) => Share(s, s.cal('w')!)));
    testWidgets('shared with you', (t) => shot(t, '04_5_shared_with_you', page: (s) => SharedWithYou(s, s.cal('ola.zielinska@gmail.com')!)));
    testWidgets('settings', (t) => shot(t, '05_1_settings', page: (s) => Settings(s, backLabel: _s('Miesiąc', 'Month'))));
    testWidgets('appearance', (t) => shot(t, '05_2_appearance', page: (s) => Appearance(s)));
    // 05.8 update (proposals A, B, C), with a made-up newer version.
    final update = Update('2026.11.20', [
      _s('Widżet tygodnia w dwóch rozmiarach', 'Week widget in two sizes'),
      _s('Szybsze odświeżanie świąt', 'Faster holiday refresh'),
      _s('Poprawki powtarzania „to i następne”', 'Fixes for “this and following” repeats'),
    ], size: 22540000);
    testWidgets('update screen', (t) => shot(t, '05_9_update', setup: (s) => s.update = update,
        page: (s) => UpdateScreen(s, update, current: '2026.11.08')));
    testWidgets('update banner', (t) => shot(t, '05_9_update_banner', setup: (s) => s.update = update));
    testWidgets('update in about', (t) => shot(t, '05_9_update_about', setup: (s) => s.update = update, page: (s) => About(s)));
    // Every language: the screens with the longest labels, to catch text that does not fit.
    for (final lang in ['de', 'es', 'fr', 'it', 'pt', 'nl']) {
      testWidgets('home $lang', (t) => shot(t, 'lang_${lang}_home', prefs: {'language': lang}));
      testWidgets('new event $lang', (t) => shot(t, 'lang_${lang}_event', prefs: {'language': lang}, page: (s) => EventEdit(s)));
      testWidgets('settings $lang', (t) => shot(t, 'lang_${lang}_settings', prefs: {'language': lang}, page: (s) => Settings(s, backLabel: 'x')));
      testWidgets('notifications $lang', (t) => shot(t, 'lang_${lang}_notify', prefs: {'language': lang}, page: (s) => Notifications(s)));
      testWidgets('language $lang', (t) => shot(t, 'lang_${lang}_onboarding', onboarded: false, prefs: {'language': lang}));
    }
    testWidgets('notifications', (t) => shot(t, '05_3_notifications', page: (s) => Notifications(s)));
    testWidgets('notifications on a phone with Glyph lights', (t) async {
      const channel = MethodChannel('calendar/device');
      String? sent;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
        if (c.method == 'glyph') return 'strip';
        if (c.method == 'widgets') return sent = c.arguments as String;
        throw MissingPluginException();
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await shot(t, '05_3_notifications_glyph', page: (s) => Notifications(s), act: (t) async {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // the channel answers
        await t.pump();
        expect(find.text(_l.glyphPulse.toUpperCase()), findsOneWidget); // default pattern, lights off (owner)
        await t.tap(find.byWidgetPredicate((w) => w is Toggle && w.label == _l.glyphLight));
        await t.pump();
      });
      final glyph = jsonDecode(sent!)['glyph'];
      expect(glyph['light'], isTrue);
      expect(glyph['countdown'], isFalse);
      expect(glyph['pattern'], 'pulse');
    });
    testWidgets('accounts', (t) => shot(t, '05_4_accounts', page: (s) => Accounts(s)));
    testWidgets('data', (t) => shot(t, '05_5_data', page: (s) => DataPrivacy(s)));
    testWidgets('help', (t) => shot(t, '05_6_help', page: (s) => Help(s)));
    testWidgets('help article', (t) => shot(t, '05_7_article', page: (s) => HelpArticle(s, helpFor('pl').first)));
    testWidgets('about', (t) => shot(t, '05_8_about', page: (s) => About(s)));
    testWidgets('custom reminder', (t) => shot(t, '03_2_custom_reminder', page: (s) => EventEdit(s), act: (t) async {
          for (final label in [_l.reminder, '${_l.custom}…']) {
            await t.tap(find.text(label).last);
            await t.pump();
            await t.pump(const Duration(milliseconds: 600));
          }
        }));
    testWidgets('day 12h', (t) async {
      addTearDown(() => Look.use24h = true);
      await shot(t, '02_4_day_12h', tab: 3, prefs: {'use24h': false});
    });
    testWidgets('month light', (t) => shot(t, '02_2_month_light', b: Brightness.light));
    // Frames of the animations (motion.dart) every 1/30 s in motion/, e.g. for a GIF: next month, the year, back
    // into a month, a day, the next day, then an event screen.
    testWidgets('motion frames', (t) async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'google': true, 'language': ?_lang});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.localesTestValue = const [Locale('pl')];
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final store = Store(_FakeGoogle(), Directory.systemTemp.createTempSync());
      final key = GlobalKey(), dir = Directory('$_out/motion')..createSync(recursive: true);
      await t.runAsync(store.start);
      await t.pumpWidget(RepaintBoundary(key: key, child: App(store)));
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(seconds: 2));
      var n = 0;
      Future<void> frames(int count) async {
        for (var i = 0; i < count; i++) {
          await t.runAsync(() async {
            final img = await t.renderObject<RenderRepaintBoundary>(find.byKey(key)).toImage();
            final data = await img.toByteData(format: ui.ImageByteFormat.png);
            File('${dir.path}/${'${n++}'.padLeft(4, '0')}.png').writeAsBytesSync(data!.buffer.asUint8List());
          });
          await t.pump(const Duration(milliseconds: 33));
        }
      }

      Future<void> tap(Finder f, int count) async {
        await t.tap(f);
        await t.pump();
        await frames(count);
      }

      await frames(10);
      await tap(find.byTooltip(_l.following).first, 24);
      await tap(find.text(_l.year.toUpperCase()).last, 30);
      await tap(find.text(_l.year.toUpperCase()).last, 30); // twice: back to today's year
      await tap(find.text('GRU').first, 26);
      await tap(find.text('15').first, 18);
      await tap(find.text('15').first, 26); // the picked day again: its day view
      await tap(find.byTooltip(_l.following).first, 24);
      await tap(find.byTooltip(_l.settings), 22);
      await t.pumpWidget(const SizedBox());
    });
  }, skip: _out == null);
}
