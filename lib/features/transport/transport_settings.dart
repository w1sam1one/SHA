import 'dart:convert';
import 'dart:typed_data';

import '../profile/profile.dart';
import '../profile/profile_image.dart';
import 'fetch_plan.dart';
import 'relay_client.dart';

/// How often the app fetches while it is open: at once (the fast mode,
/// 0016 (B4): one call that waits at the server), every 1, 5, 15 or 60
/// minutes, or a value of its own of at least a minute (the owner's
/// decision 2026-11-30, 0016 question 2 and G17; before: 5, 10 and 30
/// seconds, F19).
enum FetchInterval {
  /// "Direkt (medan appen är öppen)". Its [duration] is zero: there is no
  /// interval.
  direct(Duration.zero),
  one(Duration(minutes: 1)),
  five(Duration(minutes: 5)),
  fifteen(Duration(minutes: 15)),
  sixty(Duration(minutes: 60)),

  /// [TransportSettings.customInterval].
  custom(null);

  const FetchInterval(this.duration);

  /// Null for [custom].
  final Duration? duration;

  /// The shortest a value of its own may be (0016, question 2). Anything
  /// shorter is the fast mode.
  static const Duration shortest = Duration(minutes: 1);

  /// How 5, 10 and 30 seconds were saved before F25c. They are read as
  /// [direct], which is how they behaved.
  static const Set<String> oldFast = {'s5', 's10', 's30'};

  /// The longest value of its own: a day.
  static const Duration longest = Duration(days: 1);
}

/// When the interval is too short for the number of [mailboxes] a round
/// asks for (F19): the app keeps to [fetchesPerMinute] calls a minute (the server takes 120 from one IP
/// address, `relay/limits.go`), so it makes the round longer. Gives the
/// round's real length then, or null when the interval holds.
///
/// In the fast mode (an interval under a minute) all the mailboxes go in
/// one call, so nothing is stretched, up to the
/// [HttpRelayClient.maxFetchMailboxes] one call takes. Above that the app
/// fetches each mailbox by itself, as with the longer intervals.
Duration? stretchedRound(int mailboxes, Duration every) {
  final calls = mailboxes;
  if (calls == 0) return null;
  if (every < FetchInterval.shortest &&
      calls <= HttpRelayClient.maxFetchMailboxes) {
    return null;
  }
  final needed = Duration(
    microseconds: (calls * Duration.microsecondsPerMinute / fetchesPerMinute)
        .ceil(),
  );
  return needed > every ? needed : null;
}

/// Today's, yesterday's and the day before's mailbox per contact
/// (`MessagingService.inboxMailboxes`).
const int mailboxesPerContact = 3;

/// How long the history is kept (0010 (B), F3): the owner's choices, with
/// 30 days as the default. With [none] nothing is kept after it is shown or
/// sent, as before F3. With [forever] nothing is removed by time: only by
/// the user (the owner's decision 2026-11-30, 0010).
enum HistoryLength {
  none(Duration.zero),
  week(Duration(days: 7)),
  month(Duration(days: 30)),
  year(Duration(days: 365)),
  forever(null);

  const HistoryLength(this.duration);

  /// Null for [forever].
  final Duration? duration;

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
  now(Duration.zero),
  one(Duration(minutes: 1)),
  five(Duration(minutes: 5)),
  fifteen(Duration(minutes: 15));

  const LockAfter(this.duration);

  final Duration duration;
}

/// The app's theme (F17): as the phone, light or dark, as the phone from
/// the start. What each choice is called is in `lib/l10n` (0022 (B2)), as
/// for the other choices here.
enum ThemeChoice { system, light, dark }

/// The app's language (0022 (B2)): as the phone, Swedish or English, as
/// the phone from the start. Saved by name. On a phone in a third language
/// "as the phone" is English (the owner's decision 2026-11-30).
enum AppLanguage { system, sv, en }

/// The size of the text (F17), on top of the phone's own text size.
enum TextSize {
  smaller(0.9),
  normal(1.0),
  larger(1.15),
  largest(1.3);

  const TextSize(this.factor);

  final double factor;

  /// How it is saved: the factor in percent.
  String get stored => '${(factor * 100).round()}';
}

/// The theme of one chat (F18): the app's, or darker in black and white.
enum ChatTheme { standard, monochrome }

/// Thrown by [TransportSettings.parseServer]. What the user is told is
/// `serverAddressError` in `lib/l10n`.
final class ServerAddressException implements Exception {
  const ServerAddressException();
}

/// The app's settings, saved in the Olm state entry (0005, item 9) as one
/// map, so all of them are here: the server address, the fetch interval
/// (and a value of its own), how long the history is kept, when the app
/// locks again, whether the keyboard is asked not to learn, the notice for
/// new messages, the theme, the text size and the language.
final class TransportSettings {
  const TransportSettings({
    this.server,
    this.interval = defaultInterval,
    this.customInterval = defaultCustomInterval,
    this.history = defaultHistory,
    this.lockAfter = defaultLockAfter,
    this.incognitoKeyboard = true,
    this.notice = true,
    this.noticeNames = true,
    this.noticeVibrate = false,
    this.readReceipts = false,
    this.tor = false,
    this.torPort = TorProxy.defaultPort,
    this.theme = ThemeChoice.system,
    this.textSize = TextSize.normal,
    this.language = AppLanguage.system,
    this.monochromeChats = const {},
    this.blockedChats = const {},
    this.profileName = '',
    this.profileImage,
    this.profileSerial = 0,
    this.profileSentTo = const {},
    this.profileChangedAt,
  });

  static const FetchInterval defaultInterval = FetchInterval.five;
  static const Duration defaultCustomInterval = Duration(minutes: 2);
  static const HistoryLength defaultHistory = HistoryLength.month;
  static const LockAfter defaultLockAfter = LockAfter.five;

  /// Null until the user has set one: then nothing is sent or fetched.
  final Uri? server;
  final FetchInterval interval;

  /// Used when [interval] is [FetchInterval.custom]: from
  /// [FetchInterval.shortest] to [FetchInterval.longest].
  final Duration customInterval;

  /// How often the app fetches.
  Duration get fetchEvery => interval.duration ?? customInterval;

  final HistoryLength history;
  final LockAfter lockAfter;

  /// On from the start: every text field asks the keyboard not to learn
  /// from what is typed (`enableIMEPersonalizedLearning: false`, Android's
  /// `IME_FLAG_NO_PERSONALIZED_LEARNING`). The keyboard decides whether it
  /// listens.
  final bool incognitoKeyboard;

  /// The notice inside the app when a message comes to a chat that is not
  /// open (F36, `NewMessageBanner`): on from the start. The dot and the
  /// count in the list of chats are always there.
  final bool notice;

  /// Whether the notice says who wrote. Off: only "Nytt meddelande".
  final bool noticeNames;

  /// Whether the phone vibrates shortly with the notice. Off from the
  /// start. The phone's own settings decide whether it is felt.
  final bool noticeVibrate;

  /// "Läskvitton" (0031): off from the start. On: the messages this phone
  /// sends ask to be told when they are shown, a receipt is sent for a
  /// message from a contact that asked, and the receipts that come are
  /// shown. Off: none of the three.
  final bool readReceipts;

  /// "Använd Tor (kräver Orbot)" (0019 (T2)): off from the start. When it
  /// is on, everything to the server goes through the proxy on this phone
  /// at [torPort], and never another way.
  final bool tor;

  /// Orbot's port for HTTP CONNECT: 8118 unless the user has changed it
  /// ([TorProxy.isAllowedPort]).
  final int torPort;

  final ThemeChoice theme;
  final TextSize textSize;
  final AppLanguage language;

  /// The contacts (by [Contact.id]) whose chat is "Svartvitt" (F18).
  final Set<String> monochromeChats;

  /// The contacts (by [Contact.id]) that are blocked (F17): their
  /// mailboxes are not fetched and nothing is sent to them.
  final Set<String> blockedChats;

  bool isBlocked(String contactId) => blockedChats.contains(contactId);

  /// The name the user has chosen for itself (0015), cleaned
  /// ([Profile.cleanName]). Empty when none is chosen.
  final String profileName;

  /// The user's own picture (F24b), as [ProfileImage.check] accepts it;
  /// null when none is chosen. Never changed in place.
  final Uint8List? profileImage;

  /// Counts up each time the user changes the profile; 0 until the first
  /// time, and then nothing is sent.
  final int profileSerial;

  /// The contacts (by [Contact.id]) that the profile with [profileSerial]
  /// has been encrypted for and put in the outbox.
  final Set<String> profileSentTo;

  /// When the user last changed the profile, to the second (UTC). The
  /// hour it is spread over starts here (0015 (C2)).
  final DateTime? profileChangedAt;

  /// The user's own profile; null until one has been chosen.
  Profile? get profile => profileSerial == 0
      ? null
      : Profile(serial: profileSerial, name: profileName, image: profileImage);

  /// A new name of the user's own: the next number, to every contact
  /// again. An empty name is sent too, so the contacts learn that it is
  /// gone. The same name as before changes nothing.
  TransportSettings withProfileName(String name, DateTime now) {
    final cleaned = Profile.cleanName(name);
    if (cleaned == profileName) return this;
    if (profileSerial >= Profile.maxSerial) return this;
    return copyWith(
      profileName: cleaned,
      profileSerial: profileSerial + 1,
      profileSentTo: const {},
      profileChangedAt: _toSecond(now),
    );
  }

  /// A new picture of the user's own, or none ([image] null): the next
  /// number, to every contact again, so that they learn that it is gone
  /// too. A picture that [ProfileImage.check] refuses changes nothing, and
  /// neither does the same picture as before.
  TransportSettings withProfileImage(Uint8List? image, DateTime now) {
    final checked = image == null ? null : ProfileImage.check(image);
    if (image != null && checked == null) return this;
    if (_sameBytes(checked, profileImage)) return this;
    if (profileSerial >= Profile.maxSerial) return this;
    return copyWith(
      profileImage: () => checked,
      profileSerial: profileSerial + 1,
      profileSentTo: const {},
      profileChangedAt: _toSecond(now),
    );
  }

  static bool _sameBytes(Uint8List? a, Uint8List? b) {
    if (a == null || b == null) return a == null && b == null;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static DateTime _toSecond(DateTime t) => DateTime.fromMillisecondsSinceEpoch(
    t.millisecondsSinceEpoch ~/ 1000 * 1000,
    isUtc: true,
  );

  /// The profile is in the outbox for [contactId].
  TransportSettings withProfileSentTo(String contactId) =>
      copyWith(profileSentTo: {...profileSentTo, contactId});

  TransportSettings withBlocked(String contactId, bool blocked) => copyWith(
    blockedChats: {
      for (final id in blockedChats)
        if (id != contactId) id,
      if (blocked) contactId,
    },
  );

  /// Without anything about the contact (F17, a removed contact): the
  /// settings keep contacts by ID, which is a hash of the contact's key.
  TransportSettings withoutContact(String contactId) => copyWith(
    monochromeChats: {
      for (final id in monochromeChats)
        if (id != contactId) id,
    },
    blockedChats: {
      for (final id in blockedChats)
        if (id != contactId) id,
    },
    profileSentTo: {
      for (final id in profileSentTo)
        if (id != contactId) id,
    },
  );

  /// The contacts with [contactIds] have not got the profile after all:
  /// it waited in the outbox when the outbox was emptied.
  TransportSettings withProfileNotSentTo(Set<String> contactIds) =>
      contactIds.any(profileSentTo.contains)
      ? copyWith(profileSentTo: profileSentTo.difference(contactIds))
      : this;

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
    Duration? customInterval,
    HistoryLength? history,
    LockAfter? lockAfter,
    bool? incognitoKeyboard,
    bool? notice,
    bool? noticeNames,
    bool? noticeVibrate,
    bool? readReceipts,
    bool? tor,
    int? torPort,
    ThemeChoice? theme,
    TextSize? textSize,
    AppLanguage? language,
    Set<String>? monochromeChats,
    Set<String>? blockedChats,
    String? profileName,

    /// No server any more, whatever [server] says.
    bool noServer = false,

    /// A function, so that the picture can be set to none.
    Uint8List? Function()? profileImage,
    int? profileSerial,
    Set<String>? profileSentTo,
    DateTime? profileChangedAt,
  }) => TransportSettings(
    server: noServer ? null : server ?? this.server,
    interval: interval ?? this.interval,
    customInterval: customInterval ?? this.customInterval,
    history: history ?? this.history,
    lockAfter: lockAfter ?? this.lockAfter,
    incognitoKeyboard: incognitoKeyboard ?? this.incognitoKeyboard,
    notice: notice ?? this.notice,
    noticeNames: noticeNames ?? this.noticeNames,
    noticeVibrate: noticeVibrate ?? this.noticeVibrate,
    readReceipts: readReceipts ?? this.readReceipts,
    tor: tor ?? this.tor,
    torPort: torPort ?? this.torPort,
    theme: theme ?? this.theme,
    textSize: textSize ?? this.textSize,
    language: language ?? this.language,
    monochromeChats: monochromeChats ?? this.monochromeChats,
    blockedChats: blockedChats ?? this.blockedChats,
    profileName: profileName ?? this.profileName,
    profileImage: profileImage == null ? this.profileImage : profileImage(),
    profileSerial: profileSerial ?? this.profileSerial,
    profileSentTo: profileSentTo ?? this.profileSentTo,
    profileChangedAt: profileChangedAt ?? this.profileChangedAt,
  );

  Map<String, String> toMap() => {
    if (server != null) 'server': server.toString(),
    'fetch': interval.name,
    'fetchSeconds': '${customInterval.inSeconds}',
    'history': history.stored,
    'lock': '${lockAfter.duration.inMinutes}',
    'incognitoKeyboard': '$incognitoKeyboard',
    if (!notice) 'notice': 'false',
    if (!noticeNames) 'noticeNames': 'false',
    if (noticeVibrate) 'noticeVibrate': 'true',
    if (readReceipts) 'readReceipts': 'true',
    if (tor) 'tor': 'true',
    if (torPort != TorProxy.defaultPort) 'torPort': '$torPort',
    'theme': theme.name,
    'textSize': textSize.stored,
    'language': language.name,
    if (monochromeChats.isNotEmpty)
      'monochromeChats': (monochromeChats.toList()..sort()).join(','),
    if (blockedChats.isNotEmpty)
      'blocked': (blockedChats.toList()..sort()).join(','),
    if (profileSerial > 0) ...{
      'profileName': profileName,
      if (profileImage != null) 'profileImage': base64.encode(profileImage!),
      'profileSerial': '$profileSerial',
      if (profileChangedAt != null)
        'profileChangedAt':
            '${profileChangedAt!.millisecondsSinceEpoch ~/ 1000}',
      if (profileSentTo.isNotEmpty)
        'profileSentTo': (profileSentTo.toList()..sort()).join(','),
    },
  };

  /// Anything unknown or broken falls back to the default. The keyboard
  /// stays incognito unless `false` was saved.
  factory TransportSettings.fromMap(Map<String, String> map) {
    final raw = map['server'];
    final server = raw == null ? null : Uri.tryParse(raw);
    // Before F19 the interval was saved as minutes under `interval`.
    final minutes = int.tryParse(map['interval'] ?? '');
    final customSeconds = int.tryParse(map['fetchSeconds'] ?? '');
    final custom = customSeconds == null
        ? null
        : Duration(seconds: customSeconds);
    final lockMinutes = int.tryParse(map['lock'] ?? '');
    // The user's own profile (0015): a broken number means none is chosen.
    final savedSerial = int.tryParse(map['profileSerial'] ?? '') ?? 0;
    final serial = savedSerial > 0 && savedSerial <= Profile.maxSerial
        ? savedSerial
        : 0;
    final changedSeconds = int.tryParse(map['profileChangedAt'] ?? '');
    final torPort = int.tryParse(map['torPort'] ?? '');
    return TransportSettings(
      server: server != null && HttpRelayClient.isAllowedServer(server)
          ? server
          : null,
      interval: map.containsKey('fetch')
          ? FetchInterval.oldFast.contains(map['fetch']) ||
                    (map['fetch'] == FetchInterval.custom.name &&
                        _wasFastCustom(custom))
                ? FetchInterval.direct
                : FetchInterval.values.firstWhere(
                    (i) =>
                        i.name == map['fetch'] &&
                        (i != FetchInterval.custom || isAllowedCustom(custom)),
                    orElse: () => defaultInterval,
                  )
          : FetchInterval.values.firstWhere(
              (i) =>
                  i.duration != null &&
                  i != FetchInterval.direct &&
                  minutes != null &&
                  i.duration!.inSeconds == minutes * 60,
              orElse: () => defaultInterval,
            ),
      customInterval: isAllowedCustom(custom) ? custom! : defaultCustomInterval,
      history: HistoryLength.values.firstWhere(
        (h) => h.stored == map['history'],
        orElse: () => defaultHistory,
      ),
      lockAfter: LockAfter.values.firstWhere(
        (l) => l.duration.inMinutes == lockMinutes,
        orElse: () => defaultLockAfter,
      ),
      incognitoKeyboard: map['incognitoKeyboard'] != 'false',
      // On, with names and no vibration, unless exactly the other was saved.
      notice: map['notice'] != 'false',
      noticeNames: map['noticeNames'] != 'false',
      noticeVibrate: map['noticeVibrate'] == 'true',
      // Off unless exactly on was saved: a broken value sends no receipts.
      readReceipts: map['readReceipts'] == 'true',
      // Tor stays on unless what was saved is exactly off or nothing: a
      // broken value must not make the app go directly.
      tor: map.containsKey('tor') && map['tor'] != 'false',
      torPort: torPort != null && TorProxy.isAllowedPort(torPort)
          ? torPort
          : TorProxy.defaultPort,
      theme: ThemeChoice.values.firstWhere(
        (t) => t.name == map['theme'],
        orElse: () => ThemeChoice.system,
      ),
      textSize: TextSize.values.firstWhere(
        (t) => t.stored == map['textSize'],
        orElse: () => TextSize.normal,
      ),
      language: AppLanguage.values.firstWhere(
        (l) => l.name == map['language'],
        orElse: () => AppLanguage.system,
      ),
      monochromeChats: {
        for (final id in (map['monochromeChats'] ?? '').split(','))
          if (_contactId.hasMatch(id)) id,
      },
      blockedChats: {
        for (final id in (map['blocked'] ?? '').split(','))
          if (_contactId.hasMatch(id)) id,
      },
      profileName: serial == 0
          ? ''
          : Profile.cleanName(map['profileName'] ?? ''),
      profileImage: serial == 0 ? null : _savedImage(map['profileImage']),
      profileSerial: serial,
      profileChangedAt:
          serial == 0 ||
              changedSeconds == null ||
              changedSeconds.abs() > _maxSeconds
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              changedSeconds * 1000,
              isUtc: true,
            ),
      profileSentTo: {
        if (serial > 0)
          for (final id in (map['profileSentTo'] ?? '').split(','))
            if (_contactId.hasMatch(id)) id,
      },
    );
  }

  /// A saved picture that is broken, or not one the app would send, is
  /// read as none.
  static Uint8List? _savedImage(String? saved) {
    if (saved == null) return null;
    try {
      return ProfileImage.check(base64.decode(saved));
    } on FormatException {
      return null;
    }
  }

  /// A value of its own saved before F25c, from 5 seconds to under a
  /// minute: read as [FetchInterval.direct], which is how it behaved.
  static bool _wasFastCustom(Duration? every) =>
      every != null &&
      every >= const Duration(seconds: 5) &&
      every < FetchInterval.shortest;

  /// A value of its own from [FetchInterval.shortest] to
  /// [FetchInterval.longest].
  static bool isAllowedCustom(Duration? every) =>
      every != null &&
      every >= FetchInterval.shortest &&
      every <= FetchInterval.longest;

  /// A contact's ID: the hex of its identity hash.
  static final RegExp _contactId = RegExp(r'^[0-9a-f]{64}$');

  /// Well inside what DateTime can hold: about the year 5138.
  static const int _maxSeconds = 100000000000;

  /// The address as typed. `https://` is added when there is no scheme.
  static Uri parseServer(String text) {
    final trimmed = text.trim();
    final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    if (trimmed.isEmpty ||
        uri == null ||
        !HttpRelayClient.isAllowedServer(uri)) {
      throw const ServerAddressException();
    }
    return uri.replace(path: '');
  }
}
