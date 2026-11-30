import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/transport/transport_settings.dart';

void main() {
  test('the four intervals of 0002, 5 minutes by default', () {
    expect(FetchInterval.values.map((i) => i.duration.inMinutes), [
      1,
      5,
      15,
      60,
    ]);
    expect(const TransportSettings().interval, FetchInterval.five);
    expect(const TransportSettings().server, isNull);
  });

  test('round-trips through the saved map', () {
    final s = TransportSettings(
      server: Uri.parse('https://server.example.se'),
      interval: FetchInterval.sixty,
      history: HistoryLength.year,
    );
    expect(s.toMap(), {
      'server': 'https://server.example.se',
      'interval': '60',
      'history': '365',
      'lock': '5',
      'incognitoKeyboard': 'true',
      'theme': 'system',
      'textSize': '100',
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
    expect(HistoryLength.values.map((h) => h.label), [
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
    expect(LockAfter.values.map((l) => (l.duration.inMinutes, l.label)), [
      (0, 'Direkt'),
      (1, 'Efter 1 minut'),
      (5, 'Efter 5 minuter'),
      (15, 'Efter 15 minuter'),
    ]);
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
        throwsA(
          isA<ServerAddressException>().having(
            (e) => e.message,
            'message',
            'Skriv serverns adress, till exempel https://server.example.se. '
                'Adressen måste börja med https://.',
          ),
        ),
        reason: bad,
      );
    }
  });

  test('the theme: as the phone, light or dark, as the phone by default; '
      'the text size: four steps, normal by default (F17)', () {
    expect(ThemeChoice.values.map((t) => t.label), [
      'Som telefonen',
      'Ljust',
      'Mörkt',
    ]);
    expect(TextSize.values.map((t) => (t.factor, t.label)), [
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

  test('the chat theme: standard by default, "Svartvitt" per contact, kept '
      'through the saved map, and nothing but contact IDs is read (F18)', () {
    expect(ChatTheme.values.map((t) => t.label), ['Standard', 'Svartvitt']);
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
}
