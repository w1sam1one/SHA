import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/transport/fetch_plan.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/texts_en.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/test_jpeg.dart';

const sv = SvTexts();

void main() {
  test('the intervals: at once, 1, 5, 15 and 60 minutes and a value of its '
      'own, 5 minutes by default (0016, the owner 2026-11-30)', () {
    expect(FetchInterval.values.map((i) => i.duration?.inSeconds), [
      0,
      60,
      300,
      900,
      3600,
      null,
    ]);
    expect(sv.fetchInterval(FetchInterval.values.last), 'Eget värde');
    expect(
      sv.fetchInterval(FetchInterval.direct),
      'Direkt (medan appen är öppen)',
    );
    expect(const TransportSettings().interval, FetchInterval.five);
    expect(const TransportSettings().fetchEvery, const Duration(minutes: 5));
    expect(const TransportSettings().server, isNull);
  });

  test('a value of its own: at least a minute and at most a day, kept '
      'through the saved map; anything else falls back (0016, question 2)', () {
    const s = TransportSettings(
      interval: FetchInterval.custom,
      customInterval: Duration(seconds: 90),
    );
    expect(s.fetchEvery, const Duration(seconds: 90));
    final back = TransportSettings.fromMap(s.toMap());
    expect(back.interval, FetchInterval.custom);
    expect(back.fetchEvery, const Duration(seconds: 90));
    for (final bad in ['4', '0', '-5', '86401', 'x', '']) {
      final read = TransportSettings.fromMap({
        'fetch': 'custom',
        'fetchSeconds': bad,
      });
      expect(read.interval, FetchInterval.five, reason: bad);
    }
    expect(
      TransportSettings.fromMap({'fetch': 'custom', 'fetchSeconds': '60'})
          .fetchEvery,
      const Duration(minutes: 1),
    );
    expect(
      TransportSettings.isAllowedCustom(const Duration(seconds: 59)),
      isFalse,
    );
    expect(FetchInterval.shortest, const Duration(minutes: 1));
  });

  test('5, 10 and 30 seconds and a value of its own under a minute, saved '
      'before F25c, are read as "Direkt", which is how they behaved', () {
    for (final old in ['s5', 's10', 's30']) {
      expect(
        TransportSettings.fromMap({'fetch': old}).interval,
        FetchInterval.direct,
        reason: old,
      );
    }
    for (final seconds in ['5', '45', '59']) {
      final read = TransportSettings.fromMap({
        'fetch': 'custom',
        'fetchSeconds': seconds,
      });
      expect(read.interval, FetchInterval.direct, reason: seconds);
      expect(read.customInterval, TransportSettings.defaultCustomInterval);
    }
    const direct = TransportSettings(interval: FetchInterval.direct);
    expect(direct.toMap()['fetch'], 'direct');
    expect(
      TransportSettings.fromMap(direct.toMap()).interval,
      FetchInterval.direct,
    );
    expect(direct.fetchEvery, Duration.zero);
  });

  test(
    'a choice saved before F19 (minutes under "interval") is still read',
    () {
      expect(
        TransportSettings.fromMap({'interval': '15'}).interval,
        FetchInterval.fifteen,
      );
      expect(
        TransportSettings.fromMap({'interval': '60'}).interval,
        FetchInterval.sixty,
      );
      // A broken old value is the default, never the shortest interval.
      for (final bad in ['0', '-1', 'x']) {
        expect(
          TransportSettings.fromMap({'interval': bad}).interval,
          FetchInterval.five,
          reason: bad,
        );
      }
    },
  );

  test('how an interval is said', () {
    expect(sv.describeInterval(const Duration(seconds: 5)), 'Var 5:e sekund');
    expect(
      sv.settingsServerSummary('s.example', Duration.zero),
      's.example · direkt',
    );
    expect(
      const EnTexts().settingsServerSummary('s.example', Duration.zero),
      's.example · instantly',
    );
    expect(sv.describeInterval(const Duration(seconds: 1)), 'Varje sekund');
    expect(sv.describeInterval(const Duration(seconds: 21)), 'Var 21:a sekund');
    expect(sv.describeInterval(const Duration(seconds: 22)), 'Var 22:a sekund');
    expect(sv.describeInterval(const Duration(seconds: 11)), 'Var 11:e sekund');
    expect(sv.describeInterval(const Duration(seconds: 12)), 'Var 12:e sekund');
    expect(sv.describeInterval(const Duration(minutes: 1)), 'Varje minut');
    expect(sv.describeInterval(const Duration(minutes: 2)), 'Var 2:a minut');
    expect(sv.describeInterval(const Duration(seconds: 90)), 'Var 90:e sekund');
    expect(sv.describeInterval(const Duration(hours: 1)), 'Varje timme');
    expect(sv.describeInterval(const Duration(hours: 2)), 'Var 2:a timme');
    expect(sv.describeInterval(const Duration(days: 1)), 'Var 24:e timme');
    expect(sv.describeInterval(const Duration(minutes: 90)), 'Var 90:e minut');
  });

  test('the warning: 3 mailboxes per contact and at most 100 calls a minute '
      'give 33 contacts at 1 minute; "Direkt" has none up to 85 contacts '
      '(F19, F25c; the server allows 120)', () {
    const minute = Duration(minutes: 1);
    expect(stretchedRound(33 * 3, minute), isNull);
    expect(stretchedRound(34 * 3, minute), isNotNull);
    expect(stretchedRound(0, minute), isNull);
    // One call takes 256 mailboxes: 85 contacts.
    expect(stretchedRound(85 * 3, Duration.zero), isNull);
    expect(
      stretchedRound(86 * 3, Duration.zero),
      const Duration(microseconds: 154800000),
      reason: '258 calls at 100 a minute',
    );
    // The warning and the round agree: stretchedRound gives what planRound
    // makes the round, for every count and interval tried.
    for (final contacts in [1, 2, 3, 7, 20, 33, 34, 100]) {
      for (final seconds in [60, 90, 300]) {
        final every = Duration(seconds: seconds);
        final round = planRound(
          List.filled(contacts * mailboxesPerContact, 0),
          every,
          Random(1),
        );
        expect(
          stretchedRound(contacts * mailboxesPerContact, every) ?? every,
          round.length,
          reason: '$contacts contacts every $seconds s',
        );
      }
    }
    // 40 contacts every minute: 120 calls a round, at most 100 a minute.
    expect(stretchedRound(40 * 3, minute), const Duration(milliseconds: 72000));
  });

  test('round-trips through the saved map', () {
    final s = TransportSettings(
      server: Uri.parse('https://server.example.se'),
      interval: FetchInterval.sixty,
      history: HistoryLength.year,
    );
    expect(s.toMap(), {
      'server': 'https://server.example.se',
      'fetch': 'sixty',
      'fetchSeconds': '120',
      'history': '365',
      'lock': '5',
      'incognitoKeyboard': 'true',
      'theme': 'system',
      'textSize': '100',
      'language': 'system',
    });
    final back = TransportSettings.fromMap(s.toMap());
    expect(back.server, s.server);
    expect(back.interval, FetchInterval.sixty);
    expect(back.history, HistoryLength.year);

    final other = TransportSettings.fromMap(
      const TransportSettings(
        history: HistoryLength.forever,
        lockAfter: LockAfter.now,
        incognitoKeyboard: false,
        theme: ThemeChoice.dark,
        textSize: TextSize.largest,
      ).toMap(),
    );
    expect(other.theme, ThemeChoice.dark);
    expect(other.textSize, TextSize.largest);
    expect(other.history, HistoryLength.forever);
    expect(other.lockAfter, LockAfter.now);
    expect(other.incognitoKeyboard, isFalse);
  });

  test('the history: the owner\'s choices, "För alltid" last after "1 år", '
      '30 days by default (0010 (B), 2026-11-30)', () {
    expect(HistoryLength.values.map(sv.historyLength), [
      'Spara inte',
      '7 dagar',
      '30 dagar',
      '1 år',
      'För alltid',
    ]);
    expect(
      TransportSettings.fromMap(const {'history': 'forever'}).history,
      HistoryLength.forever,
    );
    expect(HistoryLength.forever.keeps, isTrue);
    final now = DateTime.utc(2026, 11, 30);
    expect(HistoryLength.forever.oldestKept(now), isNull);
    expect(HistoryLength.none.oldestKept(now), now);
    expect(HistoryLength.week.oldestKept(now), DateTime.utc(2026, 11, 23));
    expect(TransportSettings.fromMap(const {}).history, HistoryLength.month);
    expect(
      TransportSettings.fromMap(const {'history': '12'}).history,
      HistoryLength.month,
    );
    expect(
      TransportSettings.fromMap(const {'history': '0'}).history,
      HistoryLength.none,
    );
    expect(HistoryLength.none.keeps, isFalse);
    expect(HistoryLength.week.keeps, isTrue);
  });

  test('Tor (0019): off from the start with port 8118, kept through the '
      'saved map, and a broken value never turns it off', () {
    const none = TransportSettings();
    expect((none.tor, none.torPort), (false, 8118));
    expect(none.toMap().keys.where((k) => k.startsWith('tor')), isEmpty);
    final on = TransportSettings.fromMap(
      const TransportSettings(tor: true, torPort: 9050).toMap(),
    );
    expect((on.tor, on.torPort), (true, 9050));
    expect(on.copyWith(tor: false).tor, isFalse);
    expect(on.copyWith(history: HistoryLength.week).tor, isTrue);
    expect(TransportSettings.fromMap({'tor': 'false'}).tor, isFalse);
    // Anything else that was saved keeps Tor on: the app must not go
    // directly because a value is broken.
    for (final broken in ['', 'ja', 'TRUE', '0']) {
      expect(TransportSettings.fromMap({'tor': broken}).tor, isTrue);
    }
    for (final bad in ['0', '65536', '-1', 'x', '']) {
      final read = TransportSettings.fromMap({'tor': 'true', 'torPort': bad});
      expect((read.tor, read.torPort), (true, 8118), reason: bad);
    }
  });

  test('anything broken in the saved map falls back to the default', () {
    final s = TransportSettings.fromMap({
      'server': 'http://server.example.se',
      'interval': '7',
      'lock': '3',
      'incognitoKeyboard': 'nej',
    });
    expect(s.server, isNull);
    expect(s.interval, FetchInterval.five);
    expect(s.lockAfter, LockAfter.five);
    expect(s.incognitoKeyboard, isTrue);
    final empty = TransportSettings.fromMap({});
    expect(empty.interval, FetchInterval.five);
    expect(empty.lockAfter, LockAfter.five);
    expect(empty.incognitoKeyboard, isTrue);
  });

  test('the lock: at once, or after 1, 5 or 15 minutes, 5 by default (0011, '
      '2026-11-30)', () {
    expect(
      LockAfter.values.map((l) => (l.duration.inMinutes, sv.lockAfter(l))),
      [
        (0, 'Direkt'),
        (1, 'Efter 1 minut'),
        (5, 'Efter 5 minuter'),
        (15, 'Efter 15 minuter'),
      ],
    );
    expect(const TransportSettings().lockAfter, LockAfter.five);
    expect(const TransportSettings().incognitoKeyboard, isTrue);
  });

  test('parseServer adds https:// and refuses anything else', () {
    expect(
      TransportSettings.parseServer('  server.example.se  '),
      Uri.parse('https://server.example.se'),
    );
    expect(
      TransportSettings.parseServer('https://server.example.se:8443/'),
      Uri.parse('https://server.example.se:8443'),
    );
    for (final bad in [
      '',
      'http://server.example.se',
      'https://server.example.se/v1',
      'https://server.example.se?x=1',
      'ftp://server.example.se',
      'https://',
    ]) {
      expect(
        () => TransportSettings.parseServer(bad),
        throwsA(isA<ServerAddressException>()),
        reason: bad,
      );
    }
  });

  test('the theme: as the phone, light or dark, as the phone by default; '
      'the text size: four steps, normal by default (F17)', () {
    expect(ThemeChoice.values.map(sv.themeChoice), [
      'Som telefonen',
      'Ljust',
      'Mörkt',
    ]);
    expect(TextSize.values.map((t) => (t.factor, sv.textSize(t))), [
      (0.9, 'Mindre'),
      (1.0, 'Normal'),
      (1.15, 'Större'),
      (1.3, 'Störst'),
    ]);
    final empty = TransportSettings.fromMap(const {});
    expect(empty.theme, ThemeChoice.system);
    expect(empty.textSize, TextSize.normal);
    final broken = TransportSettings.fromMap(const {
      'theme': 'blå',
      'textSize': '500',
    });
    expect(broken.theme, ThemeChoice.system);
    expect(broken.textSize, TextSize.normal);
  });

  // 0022 (B2), "Hur valet sparas".
  test('the language: as the phone, Swedish or English, as the phone by '
      'default, saved and read back, and an unknown value is as the phone', () {
    expect(const TransportSettings().language, AppLanguage.system);
    expect(TransportSettings.fromMap(const {}).language, AppLanguage.system);
    for (final language in AppLanguage.values) {
      final saved = TransportSettings(language: language).toMap();
      expect(saved['language'], language.name);
      expect(TransportSettings.fromMap(saved).language, language);
    }
    expect(AppLanguage.values.map((l) => l.name), ['system', 'sv', 'en']);
    for (final broken in ['', 'fi', 'SV', 'English', 'sv_SE']) {
      expect(
        TransportSettings.fromMap({'language': broken}).language,
        AppLanguage.system,
        reason: broken,
      );
    }
    // Another setting keeps the language.
    expect(
      const TransportSettings(language: AppLanguage.en)
          .copyWith(theme: ThemeChoice.dark)
          .language,
      AppLanguage.en,
    );
  });

  // F24a, 0015: the user's own profile.
  test('the own profile: none from the start, the next number for each '
      'new name, to every contact again, and the same name changes '
      'nothing', () {
    final at = DateTime.utc(2026, 12, 1, 8, 30, 15, 999);
    const none = TransportSettings();
    expect(none.profile, isNull);
    expect(none.toMap().keys.where((k) => k.startsWith('profile')), isEmpty);

    final first = none.withProfileName('  Sara\n ', at);
    expect(first.profile!.name, 'Sara');
    expect(first.profile!.serial, 1);
    expect(first.profileChangedAt, DateTime.utc(2026, 12, 1, 8, 30, 15));
    final id = 'a' * 64;
    final sent = first.withProfileSentTo(id);
    expect(sent.profileSentTo, {id});
    expect(identical(sent.withProfileName('Sara', at), sent), isTrue);

    final later = at.add(const Duration(days: 1));
    final second = sent.withProfileName('Sara S', later);
    expect(second.profile!.serial, 2);
    expect(second.profileSentTo, isEmpty);
    expect(
      second.profileChangedAt,
      later.subtract(const Duration(milliseconds: 999)),
    );
    // No name is a profile too: the contacts learn that it is gone.
    final gone = second.withProfileName('', later);
    expect(gone.profile!.name, '');
    expect(gone.profile!.serial, 3);
    // Another setting keeps it.
    expect(sent.copyWith(theme: ThemeChoice.dark).profileSentTo, {id});
    expect(sent.copyWith(theme: ThemeChoice.dark).profile!.name, 'Sara');
  });

  test('the own profile is saved and read back, and broken values give '
      'none', () {
    final at = DateTime.utc(2026, 12, 1, 8, 30, 15);
    final id = 'b' * 64;
    final saved = const TransportSettings()
        .withProfileName('Sara', at)
        .withProfileSentTo(id)
        .toMap();
    expect(saved['profileName'], 'Sara');
    expect(saved['profileSerial'], '1');
    expect(saved['profileSentTo'], id);
    expect(saved['profileChangedAt'], '${at.millisecondsSinceEpoch ~/ 1000}');
    final back = TransportSettings.fromMap(saved);
    expect(back.profile!.name, 'Sara');
    expect(back.profile!.serial, 1);
    expect(back.profileSentTo, {id});
    expect(back.profileChangedAt, at);

    for (final serial in ['', 'ett', '0', '-1', '1000000000']) {
      final broken = TransportSettings.fromMap({
        ...saved,
        'profileSerial': serial,
      });
      expect(broken.profile, isNull, reason: serial);
      expect(broken.profileName, '', reason: serial);
      expect(broken.profileSentTo, isEmpty, reason: serial);
      expect(broken.profileChangedAt, isNull, reason: serial);
    }
    final odd = TransportSettings.fromMap({
      ...saved,
      'profileName': ' Sara\t${'x' * 60}',
      'profileSentTo': 'inte-en-kontakt,$id',
      'profileChangedAt': '999999999999999999',
    });
    expect(odd.profileName, 'Sara${'x' * 36}');
    expect(odd.profileSentTo, {id});
    expect(odd.profileChangedAt, isNull);
  });

  test('the chat theme: standard by default, "Svartvitt" per contact, kept '
      'through the saved map, and nothing but contact IDs is read (F18)', () {
    expect(ChatTheme.values.map(sv.chatTheme), ['Standard', 'Svartvitt']);
    final a = 'a1' * 32;
    final b = 'b2' * 32;
    var s = const TransportSettings();
    expect(s.chatTheme(a), ChatTheme.standard);
    s = s.withChatTheme(a, ChatTheme.monochrome);
    s = s.withChatTheme(b, ChatTheme.monochrome);
    expect(s.toMap()['monochromeChats'], '$a,$b');
    final back = TransportSettings.fromMap(s.toMap());
    expect(back.chatTheme(a), ChatTheme.monochrome);
    expect(back.chatTheme(b), ChatTheme.monochrome);
    expect(
      back.withChatTheme(a, ChatTheme.standard).chatTheme(a),
      ChatTheme.standard,
    );
    expect(
      const TransportSettings().toMap().containsKey('monochromeChats'),
      isFalse,
    );
    expect(
      TransportSettings.fromMap({
        'monochromeChats': '$a,,NOT-HEX,${'x' * 10},$b',
      }).monochromeChats,
      {a, b},
    );
  });

  test('the notice for new messages (F36): on, with names and without '
      'vibration from the start, and only a change is saved', () {
    const start = TransportSettings();
    expect(start.notice, isTrue);
    expect(start.noticeNames, isTrue);
    expect(start.noticeVibrate, isFalse);
    expect(start.toMap().keys.where((k) => k.startsWith('notice')), isEmpty);

    final changed = start.copyWith(
      notice: false,
      noticeNames: false,
      noticeVibrate: true,
    );
    expect(changed.toMap(), containsPair('notice', 'false'));
    expect(changed.toMap(), containsPair('noticeNames', 'false'));
    expect(changed.toMap(), containsPair('noticeVibrate', 'true'));
    final back = TransportSettings.fromMap(changed.toMap());
    expect(back.notice, isFalse);
    expect(back.noticeNames, isFalse);
    expect(back.noticeVibrate, isTrue);
    // Another change keeps them.
    final later = back.copyWith(incognitoKeyboard: false);
    expect(later.notice, isFalse);
    expect(later.noticeNames, isFalse);
    expect(later.noticeVibrate, isTrue);

    // A map saved before these were there.
    final old = TransportSettings.fromMap({'incognitoKeyboard': 'true'});
    expect(old.notice, isTrue);
    expect(old.noticeNames, isTrue);
    expect(old.noticeVibrate, isFalse);

    // Anything broken is as from the start.
    final broken = TransportSettings.fromMap({
      'notice': 'nej',
      'noticeNames': '',
      'noticeVibrate': 'ja',
    });
    expect(broken.notice, isTrue);
    expect(broken.noticeNames, isTrue);
    expect(broken.noticeVibrate, isFalse);
  });

  test('read receipts (0031) are off from the start, saved only when on, '
      'and anything but exactly on is off', () {
    const start = TransportSettings();
    expect(start.readReceipts, isFalse);
    expect(start.toMap().containsKey('readReceipts'), isFalse);
    final on = start.copyWith(readReceipts: true);
    expect(on.toMap(), containsPair('readReceipts', 'true'));
    expect(TransportSettings.fromMap(on.toMap()).readReceipts, isTrue);
    // Another change keeps it, and it can be turned off again.
    expect(on.copyWith(notice: false).readReceipts, isTrue);
    final off = on.copyWith(readReceipts: false);
    expect(off.toMap().containsKey('readReceipts'), isFalse);
    for (final saved in ['false', 'ja', '', 'TRUE', '1']) {
      expect(
        TransportSettings.fromMap({'readReceipts': saved}).readReceipts,
        isFalse,
        reason: saved,
      );
    }
    expect(TransportSettings.fromMap(const {}).readReceipts, isFalse);
  });

  test('blocked contacts: kept through the saved map, only contact IDs are '
      'read, and unblocking removes one (F17)', () {
    final a = 'c3' * 32;
    final b = 'd4' * 32;
    final s = const TransportSettings()
        .withBlocked(a, true)
        .withBlocked(b, true)
        .withBlocked(b, false);
    expect(s.isBlocked(a), isTrue);
    expect(s.isBlocked(b), isFalse);
    expect(s.toMap()['blocked'], a);
    expect(TransportSettings.fromMap(s.toMap()).blockedChats, {a});
    expect(
      TransportSettings.fromMap({'blocked': '$a,inte-ett-id,'}).blockedChats,
      {a},
    );
    expect(const TransportSettings().toMap().containsKey('blocked'), isFalse);
  });

  // F24b: the user's own picture.
  test('a new picture gives the next number to every contact again; the '
      'same picture and a refused one change nothing', () {
    final at = DateTime.utc(2026, 12, 1, 8, 30, 15);
    final id = 'b' * 64;
    final picture = testJpeg(padding: 100);
    final named = const TransportSettings()
        .withProfileName('Sara', at)
        .withProfileSentTo(id);
    final pictured = named.withProfileImage(picture, at);
    expect(pictured.profile!.serial, 2);
    expect(pictured.profile!.image, picture);
    expect(pictured.profile!.name, 'Sara');
    expect(pictured.profileSentTo, isEmpty);

    final copy = Uint8List.fromList(picture);
    expect(pictured.withProfileImage(copy, at), same(pictured));
    final withExif = testJpeg(extra: jpegSegment(0xE1, [1, 2, 3]));
    expect(pictured.withProfileImage(withExif, at), same(pictured));
    expect(named.withProfileImage(null, at), same(named));

    // A new name keeps the picture; taking the picture away is sent too.
    final renamed = pictured.withProfileName('Sara S', at);
    expect(renamed.profile!.image, picture);
    expect(renamed.profile!.serial, 3);
    final gone = renamed.withProfileSentTo(id).withProfileImage(null, at);
    expect(gone.profile!.image, isNull);
    expect(gone.profile!.serial, 4);
    expect(gone.profileSentTo, isEmpty);
    // A picture without a name is a profile too.
    final only = const TransportSettings().withProfileImage(picture, at);
    expect(only.profile!.serial, 1);
    expect(only.profile!.name, '');
    // Another setting keeps it.
    expect(pictured.copyWith(theme: ThemeChoice.dark).profileImage, picture);
    // At the highest number nothing changes, as for the name.
    final last = pictured.copyWith(profileSerial: Profile.maxSerial);
    expect(last.withProfileImage(null, at), same(last));
  });

  test('the own picture is saved and read back, and a broken one gives '
      'none', () {
    final at = DateTime.utc(2026, 12, 1, 8, 30, 15);
    final picture = testJpeg(padding: 100);
    final saved = const TransportSettings()
        .withProfileName('Sara', at)
        .withProfileImage(picture, at)
        .toMap();
    final back = TransportSettings.fromMap(saved);
    expect(back.profileImage, picture);
    expect(back.profile!.serial, 2);
    expect(back.toMap(), saved);

    for (final broken in [
      'inte base64 !',
      base64.encode(testJpeg(extra: jpegSegment(0xE1, [1, 2, 3]))),
      base64.encode(utf8.encode('inte en bild')),
    ]) {
      final read = TransportSettings.fromMap({
        ...saved,
        'profileImage': broken,
      });
      expect(read.profileImage, isNull);
      expect(read.profile!.name, 'Sara');
    }
    // Without a profile nothing is saved or read.
    expect(
      const TransportSettings().toMap().containsKey('profileImage'),
      isFalse,
    );
    expect(
      TransportSettings.fromMap({'profileImage': saved['profileImage']!})
          .profileImage,
      isNull,
    );
  });
}
