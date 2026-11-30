import 'relay_client.dart';

/// How often the app fetches while it is open (0002): 1, 5, 15 or 60
/// minutes.
enum FetchInterval {
  one(Duration(minutes: 1), 'Varje minut'),
  five(Duration(minutes: 5), 'Var 5:e minut'),
  fifteen(Duration(minutes: 15), 'Var 15:e minut'),
  sixty(Duration(minutes: 60), 'Varje timme');

  const FetchInterval(this.duration, this.label);

  final Duration duration;
  final String label;
}

/// How long the history is kept (0010 (B), F3): the owner's choices, with
/// 30 days as the default. With [none] nothing is kept after it is shown or
/// sent, as before F3. With [forever] nothing is removed by time: only by
/// the user (the owner's decision 2026-11-30, 0010).
enum HistoryLength {
  none(Duration.zero, 'Spara inte'),
  week(Duration(days: 7), '7 dagar'),
  month(Duration(days: 30), '30 dagar'),
  year(Duration(days: 365), '1 år'),
  forever(null, 'För alltid');

  const HistoryLength(this.duration, this.label);

  /// Null for [forever].
  final Duration? duration;
  final String label;

  bool get keeps => this != none;

  /// What is kept from before this is removed; null when time removes
  /// nothing ([forever]). With [none] it is [now]: nothing is kept.
  DateTime? oldestKept(DateTime now) {
    final d = duration;
    return d == null ? null : now.subtract(d);
  }

  /// How it is saved: the days, as before F17, or `forever`.
  String get stored {
    final d = duration;
    return d == null ? 'forever' : '${d.inDays}';
  }
}

/// How long the app may be in the background before it locks again (0011,
/// the owner's decision 2026-11-30): at once, or after 1, 5 or 15 minutes,
/// with 5 minutes as before by default.
enum LockAfter {
  now(Duration.zero, 'Direkt'),
  one(Duration(minutes: 1), 'Efter 1 minut'),
  five(Duration(minutes: 5), 'Efter 5 minuter'),
  fifteen(Duration(minutes: 15), 'Efter 15 minuter');

  const LockAfter(this.duration, this.label);

  final Duration duration;
  final String label;
}

/// The app's theme (F17): as the phone, light or dark, as the phone from
/// the start.
enum ThemeChoice {
  system('Som telefonen'),
  light('Ljust'),
  dark('Mörkt');

  const ThemeChoice(this.label);

  final String label;
}

/// The size of the text (F17), on top of the phone's own text size.
enum TextSize {
  smaller(0.9, 'Mindre'),
  normal(1.0, 'Normal'),
  larger(1.15, 'Större'),
  largest(1.3, 'Störst');

  const TextSize(this.factor, this.label);

  final double factor;
  final String label;

  /// How it is saved: the factor in percent.
  String get stored => '${(factor * 100).round()}';
}

/// The theme of one chat (F18): the app's, or darker in black and white.
enum ChatTheme {
  standard('Standard'),
  monochrome('Svartvitt');

  const ChatTheme(this.label);

  final String label;
}

/// Thrown by [TransportSettings.parseServer]. [message] is shown as is.
final class ServerAddressException implements Exception {
  const ServerAddressException(this.message);

  final String message;
}

/// The app's settings, saved in the Olm state entry (0005, item 9) as one
/// map, so all of them are here: the server address, the fetch interval,
/// how long the history is kept, when the app locks again, whether the
/// keyboard is asked not to learn, the theme and the text size.
final class TransportSettings {
  const TransportSettings({
    this.server,
    this.interval = defaultInterval,
    this.history = defaultHistory,
    this.lockAfter = defaultLockAfter,
    this.incognitoKeyboard = true,
    this.theme = ThemeChoice.system,
    this.textSize = TextSize.normal,
    this.monochromeChats = const {},
    this.blockedChats = const {},
  });

  static const FetchInterval defaultInterval = FetchInterval.five;
  static const HistoryLength defaultHistory = HistoryLength.month;
  static const LockAfter defaultLockAfter = LockAfter.five;

  /// Null until the user has set one: then nothing is sent or fetched.
  final Uri? server;
  final FetchInterval interval;
  final HistoryLength history;
  final LockAfter lockAfter;

  /// On from the start: every text field asks the keyboard not to learn
  /// from what is typed (`enableIMEPersonalizedLearning: false`, Android's
  /// `IME_FLAG_NO_PERSONALIZED_LEARNING`). The keyboard decides whether it
  /// listens.
  final bool incognitoKeyboard;

  final ThemeChoice theme;
  final TextSize textSize;

  /// The contacts (by [Contact.id]) whose chat is "Svartvitt" (F18).
  final Set<String> monochromeChats;

  /// The contacts (by [Contact.id]) that are blocked (F17): their
  /// mailboxes are not fetched and nothing is sent to them.
  final Set<String> blockedChats;

  bool isBlocked(String contactId) => blockedChats.contains(contactId);

  TransportSettings withBlocked(String contactId, bool blocked) => copyWith(
    blockedChats: {
      for (final id in blockedChats)
        if (id != contactId) id,
      if (blocked) contactId,
    },
  );

  ChatTheme chatTheme(String contactId) => monochromeChats.contains(contactId)
      ? ChatTheme.monochrome
      : ChatTheme.standard;

  TransportSettings withChatTheme(String contactId, ChatTheme theme) =>
      copyWith(
        monochromeChats: {
          for (final id in monochromeChats)
            if (id != contactId) id,
          if (theme == ChatTheme.monochrome) contactId,
        },
      );

  TransportSettings copyWith({
    Uri? server,
    FetchInterval? interval,
    HistoryLength? history,
    LockAfter? lockAfter,
    bool? incognitoKeyboard,
    ThemeChoice? theme,
    TextSize? textSize,
    Set<String>? monochromeChats,
    Set<String>? blockedChats,
  }) => TransportSettings(
    server: server ?? this.server,
    interval: interval ?? this.interval,
    history: history ?? this.history,
    lockAfter: lockAfter ?? this.lockAfter,
    incognitoKeyboard: incognitoKeyboard ?? this.incognitoKeyboard,
    theme: theme ?? this.theme,
    textSize: textSize ?? this.textSize,
    monochromeChats: monochromeChats ?? this.monochromeChats,
    blockedChats: blockedChats ?? this.blockedChats,
  );

  Map<String, String> toMap() => {
    if (server != null) 'server': server.toString(),
    'interval': '${interval.duration.inMinutes}',
    'history': history.stored,
    'lock': '${lockAfter.duration.inMinutes}',
    'incognitoKeyboard': '$incognitoKeyboard',
    'theme': theme.name,
    'textSize': textSize.stored,
    if (monochromeChats.isNotEmpty)
      'monochromeChats': (monochromeChats.toList()..sort()).join(','),
    if (blockedChats.isNotEmpty)
      'blocked': (blockedChats.toList()..sort()).join(','),
  };

  /// Anything unknown or broken falls back to the default. The keyboard
  /// stays incognito unless `false` was saved.
  factory TransportSettings.fromMap(Map<String, String> map) {
    final raw = map['server'];
    final server = raw == null ? null : Uri.tryParse(raw);
    final minutes = int.tryParse(map['interval'] ?? '');
    final lockMinutes = int.tryParse(map['lock'] ?? '');
    return TransportSettings(
      server: server != null && HttpRelayClient.isAllowedServer(server)
          ? server
          : null,
      interval: FetchInterval.values.firstWhere(
        (i) => i.duration.inMinutes == minutes,
        orElse: () => defaultInterval,
      ),
      history: HistoryLength.values.firstWhere(
        (h) => h.stored == map['history'],
        orElse: () => defaultHistory,
      ),
      lockAfter: LockAfter.values.firstWhere(
        (l) => l.duration.inMinutes == lockMinutes,
        orElse: () => defaultLockAfter,
      ),
      incognitoKeyboard: map['incognitoKeyboard'] != 'false',
      theme: ThemeChoice.values.firstWhere(
        (t) => t.name == map['theme'],
        orElse: () => ThemeChoice.system,
      ),
      textSize: TextSize.values.firstWhere(
        (t) => t.stored == map['textSize'],
        orElse: () => TextSize.normal,
      ),
      monochromeChats: {
        for (final id in (map['monochromeChats'] ?? '').split(','))
          if (_contactId.hasMatch(id)) id,
      },
      blockedChats: {
        for (final id in (map['blocked'] ?? '').split(','))
          if (_contactId.hasMatch(id)) id,
      },
    );
  }

  /// A contact's ID: the hex of its identity hash.
  static final RegExp _contactId = RegExp(r'^[0-9a-f]{1,128}$');

  /// The address as typed. `https://` is added when there is no scheme.
  static Uri parseServer(String text) {
    final trimmed = text.trim();
    final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    if (trimmed.isEmpty ||
        uri == null ||
        !HttpRelayClient.isAllowedServer(uri)) {
      throw const ServerAddressException(
        'Skriv serverns adress, till exempel https://server.example.se. '
        'Adressen måste börja med https://.',
      );
    }
    return uri.replace(path: '');
  }
}
