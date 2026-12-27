import 'dart:typed_data';

import 'olm_padding.dart';
import 'types.dart';

/// Bytes in a Curve25519 public key.
const int olmKeyLength = 32;

/// What one person shows in the QR code (0004 §1): the Olm Curve25519
/// identity key followed by one unused one-time key. 64 bytes, all public.
final class OlmContactBundle {
  OlmContactBundle({
    required List<int> identityKey,
    required List<int> oneTimeKey,
  }) : identityKey = _key(identityKey),
       oneTimeKey = _key(oneTimeKey);

  /// Parses the 64 bytes made by [toBytes].
  factory OlmContactBundle.fromBytes(List<int> bytes) {
    if (bytes.length != 2 * olmKeyLength) {
      throw const CryptoException('Contact bundle must be 64 bytes');
    }
    return OlmContactBundle(
      identityKey: bytes.sublist(0, olmKeyLength),
      oneTimeKey: bytes.sublist(olmKeyLength),
    );
  }

  final Uint8List identityKey;
  final Uint8List oneTimeKey;

  Uint8List toBytes() => Uint8List.fromList([...identityKey, ...oneTimeKey]);

  static Uint8List _key(List<int> key) {
    if (key.length != olmKeyLength) {
      throw const CryptoException('Olm keys must be 32 bytes');
    }
    return Uint8List.fromList(key).asUnmodifiableView();
  }
}

/// A contact met in person (0001, D1), as saved in the state (0005, item 3).
/// Everything here is public, except that the name is private to the user.
final class OlmContact {
  OlmContact({
    required this.id,
    required this.identityKey,
    required this.addressingKey,
    required this.name,
    required this.metAt,
    this.meeting = OlmMeetingState.none,
    this.receivesV3 = true,
    this.awaitsConfirmation = false,
    this.peerHasScanned = false,
    this.confirmationDue = false,
  });

  /// SHA-256 (hex) of the Olm identity key (0004 §1).
  final String id;

  /// The contact's Olm identity key (Curve25519).
  final Uint8List identityKey;

  /// The contact's static X25519 key for mailbox IDs (0004 §3 (A)). Null
  /// for a contact met with `shaid:3` (0029): its mailboxes come from the
  /// meeting's key.
  final Uint8List? addressingKey;
  final String name;

  /// When the two people met and compared the verification code (UTC).
  final DateTime metAt;

  /// Whether the contact has a key from a meeting (0029).
  final OlmMeetingState meeting;

  /// True while packets of version 3, in the mailboxes from the addressing
  /// key, are still fetched and read for the contact (0029, "Befintliga
  /// kontakter").
  final bool receivesV3;

  /// True while the newest meeting with the contact is not confirmed: no
  /// packet from the contact has opened with its key yet.
  final bool awaitsConfirmation;

  /// While [awaitsConfirmation]: true when the contact already had this
  /// phone's code when the meeting was accepted (a reply code, or NFC),
  /// so both have scanned and only the confirmation is waited for.
  final bool peerHasScanned;

  /// True when a confirmation packet should be sent to the contact (0029,
  /// "Bekräftelsen"): once after every accepted meeting, once a day while
  /// the meeting is unconfirmed, and when the contact still sends with
  /// what it had before or asks for it.
  final bool confirmationDue;
}

/// A packet of version 4 that the outer lock opened (0029).
final class OlmOpened {
  OlmOpened({required this.olmPacket, required this.newest});

  /// `[Olm type] || Olm message`, for [OlmService.receive].
  final Uint8List olmPacket;

  /// True when the key was the contact's newest confirmed meeting's.
  final bool newest;
}

/// The key from the meeting for one contact (0029, "Bekräftelsen").
enum OlmMeetingState {
  /// A contact from before the meeting's key (`shaid:2`).
  none,

  /// A meeting is saved, but no packet has opened with its key yet, and
  /// there is no older confirmed meeting.
  unconfirmed,

  /// A packet from the contact has opened with a meeting's key.
  confirmed,
}

/// The code to show at a meeting (0029, "Mötets kod på telefonen").
final class OlmShownMeetingCode {
  OlmShownMeetingCode({
    required this.text,
    required this.isReply,
    this.verificationCode,
  });

  /// `shaid:3:…`. Holds the meeting's secret: never logged.
  final String text;

  /// True when this is the answer to the code that was just scanned (rule
  /// 1): the screen says so, shows [verificationCode] and offers a new code.
  final bool isReply;

  /// The 20 digits of that meeting, when [isReply].
  final String? verificationCode;
}

/// A scanned code that has been paired with one of the phone's own, and
/// waits for the user to accept the verification code. Nothing is saved
/// for it until [OlmService.acceptMeeting].
final class OlmPendingMeeting {
  OlmPendingMeeting({
    required this.id,
    required this.identityKey,
    required this.verificationCode,
    required this.peerHasOurCode,
    required this.knownContact,
  });

  final String id;

  /// The other person's Olm identity key.
  final Uint8List identityKey;

  /// The 20 digits over both whole codes ((P2), 0028).
  final String verificationCode;

  /// True when the other phone already has this phone's code: the scanned
  /// code carried a reply mark, or the codes were exchanged over NFC.
  final bool peerHasOurCode;

  /// True when the identity key belongs to a saved contact.
  final bool knownContact;
}

/// Why a scanned meeting code was refused.
enum OlmMeetingProblem {
  /// Not a readable `shaid:3` code.
  damaged,

  /// The phone's own code.
  ownCode,

  /// The code answers a code this phone does not have (any more): another
  /// meeting, or the own code became too old (rule 3).
  notThisMeeting,
}

final class OlmMeetingException implements Exception {
  const OlmMeetingException(this.problem);

  final OlmMeetingProblem problem;

  @override
  String toString() => 'OlmMeetingException(${problem.name})';
}

/// A message that is saved in the outbox and waits for the relay. It stays
/// until [OlmService.markSent] (0004 §6, 0005 (i)). Resending must use the
/// same [packet], never a new encryption.
final class OlmOutgoing {
  OlmOutgoing({
    required this.id,
    required this.peer,
    required this.packet,
    required this.text,
    this.file,
    this.refused = false,
  });

  final String id;

  /// The contact's Olm identity key.
  final Uint8List peer;
  final Uint8List packet;

  /// The relay refused it for good ([OlmService.markRefused]).
  final bool refused;

  /// Empty for a message from [OlmService.encryptAll].
  final String text;

  /// The ID of the file this message is a piece of ([OlmNewFile.id]), if
  /// [OlmService.encryptAll] was given one.
  final String? file;
}

/// A file to keep together with the pieces it is sent as
/// ([OlmService.encryptAll]), 0017.
final class OlmNewFile {
  OlmNewFile({
    required this.id,
    required this.kind,
    required this.sentAt,
    required this.bytes,
  });

  final String id;

  /// What the file is, in the app's own word (0017, `k`).
  final String kind;
  final DateTime sentAt;
  final Uint8List bytes;
}

/// A file kept on the phone (0017): one that was sent or received in
/// pieces. Its bytes are read with [OlmService.fileBytes].
final class OlmFile {
  OlmFile({
    required this.id,
    required this.peer,
    required this.outgoing,
    required this.kind,
    required this.sentAt,
    required this.keptAt,
    this.read = false,
    this.asksReceipt = false,
  });

  /// The file's ID (0017, `b`). Chosen by the one who sent it: the same ID
  /// may be both a sent and a received file.
  final String id;

  /// The contact's Olm identity key.
  final Uint8List peer;
  final bool outgoing;
  final String kind;

  /// By the sender's clock (UTC).
  final DateTime sentAt;

  /// When the file was kept as history, on this phone's clock (UTC): when
  /// its last piece was taken by the server (sent) or when it was shown
  /// (received). Null while it waits for that.
  final DateTime? keptAt;

  /// A sent file: the contact has said that it was shown
  /// ([OlmService.markRead], 0031).
  final bool read;

  /// A received file: the contact asked to be told when it is shown
  /// ([OlmService.keepFile], 0031).
  final bool asksReceipt;
}

/// A message that was read and saved. It stays until [OlmService.markShown]
/// (0005 (i)).
final class OlmIncoming {
  OlmIncoming({
    required this.id,
    required this.peer,
    required this.text,
    required this.receivedAt,
  });

  final String id;

  /// The contact's Olm identity key.
  final Uint8List peer;
  final String text;

  /// When this phone read it, by its own clock (UTC).
  final DateTime receivedAt;
}

/// A message kept in the history (0010 (B), F3): its text as it was in the
/// inbox or the outbox.
final class OlmHistoryItem {
  OlmHistoryItem({
    required this.id,
    required this.peer,
    required this.text,
    required this.outgoing,
    required this.at,
    this.read = false,
  });

  /// The id it had in the inbox or the outbox.
  final String id;

  /// The contact's Olm identity key.
  final Uint8List peer;
  final String text;
  final bool outgoing;

  /// When it was kept, on this phone's clock (UTC). The history is pruned by
  /// this time.
  final DateTime at;

  /// A sent message: the contact has said that it was shown
  /// ([OlmService.markRead], 0031).
  final bool read;
}

/// Why a packet gave no message (0004 §10). A fixed type: the library's own
/// error text can contain keys and is never kept, shown or logged.
enum OlmReceiveFailure {
  /// The packet was already handled (0004 §6, step 1). Nothing to show.
  duplicate,

  /// Not a packet at all: wrong type byte or too short.
  malformed,

  /// No session could read it, and for a first message (type 0) no new
  /// session could be made from it: changed, wrong session, a cleaned-up
  /// one-time key or a chain that was pushed out.
  unreadable,

  /// A normal message (type 1) that came too late to be read.
  tooLate,

  /// More than 2000 messages are missing before it.
  gapTooBig,
}

/// The result of [OlmService.receive]: a saved message, or why there is none.
final class OlmReceiveResult {
  const OlmReceiveResult.message(OlmIncoming this.message) : failure = null;
  const OlmReceiveResult.failed(OlmReceiveFailure this.failure)
    : message = null;

  final OlmIncoming? message;
  final OlmReceiveFailure? failure;
}

/// How many packets from one contact gave no message, per kind (0004 §10).
/// Saved in the same write as each packet's hash (0005, item 8).
final class OlmFailureCounts {
  const OlmFailureCounts({
    this.unreadable = 0,
    this.tooLate = 0,
    this.gapTooBig = 0,
    this.malformed = 0,
  });

  final int unreadable;
  final int tooLate;
  final int gapTooBig;
  final int malformed;
}

/// What a contact has sent about itself (0015), as kept by
/// [OlmService.keepContactProfile].
final class OlmContactProfile {
  OlmContactProfile({
    required this.peer,
    required this.serial,
    required this.profile,
  });

  /// The contact's Olm identity key.
  final Uint8List peer;

  /// The contact's own running number: the highest one is the one kept.
  final int serial;

  /// As the app gave it. Opaque here.
  final String profile;
}

/// Olm (vodozemac) behind the crypto module: the account, the sessions per
/// contact and the order of saving in 0004 §6. The whole state is one vault
/// entry (0005 (A)); messages are kept there only until shown or sent (0005
/// (i)), and in the history, in vault entries of their own, if the app asks
/// (0010 (B)).
///
/// OGRANSKAT (0004 §6): the order on crashes, the pickles and the pickle
/// key, that a type 0 message is tried on saved sessions first, and that
/// every attempt starts from the saved pickle. To be reviewed by a
/// cryptography expert before the app is given to anyone.
///
/// A contact is its Olm identity key until contacts are built (P4).
///
/// - **One instance per vault.** Each instance keeps the last saved state
///   in memory and runs its calls one at a time. Two live instances on the
///   same vault could write back an older state, which 0004 §6 forbids. The
///   app has one [CryptoService] for the whole process.
/// - **Old sessions are removed** by rule (iv) in 0009, with 24 hours for
///   clocks: only once the contact has written on another session long
///   enough after our last packet on the old one, so that no message is
///   lost. OGRANSKAT (0009).
/// - **A call that throws may still have saved.** A failed vault write can
///   leave the new state on disk (`KeyVault.write`). After an exception from
///   [encrypt] or [receive], read [outbox] and [inbox] again rather than
///   assume nothing was saved.
abstract interface class OlmService {
  /// This device's Olm identity key, or null if there is no account yet.
  Future<Uint8List?> identityKey();

  /// Makes a new account and saves it. Throws if one already exists.
  Future<Uint8List> createAccount();

  /// This device's Olm identity key, making and saving the account first if
  /// there is none (the first time a QR code is shown or scanned).
  Future<Uint8List> ensureAccount();

  /// A new one-time key for the QR code. The account is saved before this
  /// returns, so the key is never shown unsaved (0004 §6).
  Future<OlmContactBundle> publishBundle();

  /// Starts a session from a scanned [peer] bundle and saves it. A one-time
  /// key that already gave a session with the contact gives no second one
  /// (0006): the same QR display scanned twice starts nothing.
  Future<void> startSession(OlmContactBundle peer);

  /// Adds the contact from a scanned code, with the session, in one write
  /// (P4). [addressingKey] is the contact's X25519 key from the code (0004
  /// §3 (A)). Throws if a known contact's code has a different addressing
  /// key.
  Future<OlmContact> addContact({
    required OlmContactBundle bundle,
    required List<int> addressingKey,
    required String name,
    required DateTime metAt,
  });

  /// The code to show at a meeting (0029, rule 1): normally a new code
  /// with a new one-time key and a new secret, saved before this returns.
  /// If the phone scanned a first code less than 10 minutes ago and that
  /// meeting is not confirmed, the code it was paired with is given again,
  /// as a reply. [fresh] asks for a new code anyway ("Ny kod").
  /// OGRANSKAT (0029).
  Future<OlmShownMeetingCode> showMeetingCode({bool fresh = false});

  /// Pairs the scanned `shaid:3` [text] with one of the phone's own codes
  /// (0029, rules 2 to 4) and gives the verification code. [sentText] is
  /// the code this phone sent in the same NFC exchange (rule 5). Throws
  /// [OlmMeetingException]. Saves at most a new one-time key.
  /// OGRANSKAT (0029).
  Future<OlmPendingMeeting> scanMeetingCode(String text, {String? sentText});

  /// The user accepted the verification code: saves the contact (with
  /// [name] and [metAt] if it is new), the Olm session, the binding of the
  /// own code and the meeting's key as unconfirmed, in one write.
  /// OGRANSKAT (0029).
  Future<OlmContact> acceptMeeting(
    OlmPendingMeeting meeting, {
    String? name,
    required DateTime metAt,
  });

  /// The user closed the sheet: nothing is saved for [meeting].
  Future<void> cancelMeeting(OlmPendingMeeting meeting);

  /// Saved contacts, by name.
  Future<List<OlmContact>> contacts();

  /// Removes the contact [peer] and everything saved for it: its sessions,
  /// what the meeting gave, its failure counters, what waits to be sent to
  /// it, what is read from it but not shown, its history, and what it has
  /// said about itself ([keepContactProfile]). With
  /// [settings], the app's settings are replaced in the same write, so that
  /// nothing about the contact stays in them. Does nothing but that for a
  /// contact that is not saved. No new cryptography: saved data is taken
  /// away, nothing else changes. OGRANSKAT (G15).
  Future<void> removeContact(List<int> peer, {Map<String, String>? settings});

  /// Checks that what is saved can still be used: the state decodes, the
  /// pickle key is there, and the account and every session open with it.
  /// Does nothing when
  /// there is no account yet. Throws [CryptoException] with
  /// [CryptoErrorKind.corrupt] or [CryptoErrorKind.keyInvalidated], so the
  /// app can offer to start over instead of running with an empty contact
  /// list and rounds that fail quietly (helhetsgranskningen 2026-11, a-4).
  Future<void> checkSaved();

  /// The 20-digit code both people compare (0004 §1), from the two Olm
  /// identity keys. OGRANSKAT (0004 §1).
  Future<String> verificationCode(List<int> peerIdentityKey);

  /// Encrypts [text] for [peer] and saves the session and the packet in the
  /// outbox before returning (0004 §6). Send [OlmOutgoing.packet] only after
  /// this returns.
  ///
  /// The text is padded with spaces to a fixed size first (0004 §4 (A),
  /// [OlmPadding]), and [receive] removes spaces at the end again. So
  /// [text] must be JSON, where spaces after the value mean nothing: a bare
  /// text that ends with spaces would come back without them. Throws
  /// [CryptoException] for more than [OlmPadding.maxBytes] bytes of UTF-8.
  ///
  /// [confirmation] marks the packet as the one that confirms a meeting
  /// (0029, "Bekräftelsen"): it goes with the new meeting's key although
  /// the meeting is not confirmed yet.
  Future<OlmOutgoing> encrypt(
    List<int> peer,
    String text, {
    bool confirmation = false,
  });

  /// The outer lock for [out] as it leaves the phone now (0029, "Paketet,
  /// version 4"): today's mailbox ID and a new nonce around the same Olm
  /// packet. Null when the contact is still sent to with version 3.
  /// OGRANSKAT (0029).
  Future<Uint8List?> sealForRelay(OlmOutgoing out, {required DateTime now});

  /// The mailboxes to fetch for [peer]'s packets of version 4: today's,
  /// yesterday's and the day before's, for every meeting key the contact
  /// still has. `age` is 0 for today's.
  Future<List<({Uint8List mailbox, int age})>> meetingMailboxes(
    List<int> peer, {
    required DateTime now,
  });

  /// Opens the outer lock of a version 4 [packet] fetched from the mailbox
  /// [fetchedFrom], with the contact's meeting keys. The first packet that
  /// opens with an unconfirmed meeting's key confirms the meeting, saved
  /// before this returns. Null if no key opens it. OGRANSKAT (0029).
  Future<OlmOpened?> openFromRelay(
    List<int> peer,
    Uint8List fetchedFrom,
    Uint8List packet,
  );

  /// An ordinary message (not a profile, not an empty confirmation) came
  /// in a packet that [openFromRelay] opened as newest: the contact has
  /// switched to the new key, and what it had before can be closed 48
  /// hours from now ([closeOldLocks]).
  Future<void> contactHasSwitched(List<int> peer);

  /// A packet came with what the contact had before (version 3, or an
  /// older meeting's key) although a newer meeting is confirmed here, or
  /// the contact's confirmation packet says it has not seen ours: the
  /// confirmation packet is due again (at most once a day).
  Future<void> contactUsedOldLock(List<int> peer);

  /// Erases what the contact had before the newest confirmed meeting, if
  /// [contactHasSwitched] was at least 48 hours before [fetchedAt]: the
  /// time of a completed fetch of all the contact's mailboxes. True if
  /// anything was erased. OGRANSKAT (0029).
  Future<bool> closeOldLocks(List<int> peer, {required DateTime fetchedAt});

  /// Encrypts [texts] in order, as [encrypt] does each, but saves every
  /// packet in a vault entry of its own and the state once (0017): for the
  /// pieces of a file, which together are too large for the state. At most
  /// 20 at once. Either all are in the outbox afterwards or none. The text
  /// is not kept: [OlmOutgoing.text] is empty.
  ///
  /// With [file], the whole file is kept too, in an entry of its own and
  /// in the same write of the state: either the pieces and the file are
  /// saved or none of them. It waits ([OlmFile.keptAt] is null) until its
  /// last piece is marked sent, and is then history or removed
  /// ([markSent]). Throws [CryptoException] if a sent file with that ID
  /// to [peer] is already kept, or for a file [keepFile] would refuse.
  Future<List<OlmOutgoing>> encryptAll(
    List<int> peer,
    List<String> texts, {
    OlmNewFile? file,
  });

  /// Messages saved but not yet accepted by the relay.
  Future<List<OlmOutgoing>> outbox();

  /// The relay accepted the packet: remove it from the outbox, and note the
  /// time on the session it was encrypted on (0009 (iv), condition 3). With
  /// [keep] the message is kept in the history first (0010 (B)).
  ///
  /// For the last waiting piece of a file ([OlmOutgoing.file]), in the same
  /// write: with [keep] the file is history from now, otherwise it is
  /// removed.
  Future<void> markSent(String id, {bool keep = false});

  /// The relay refused the packet [id] for good: it stays in the outbox,
  /// with every piece of the same file, as [OlmOutgoing.refused], until it
  /// is removed. It must not be sent later: what was written after it goes
  /// past it, and the contact's Olm keeps only 40 skipped keys, so it could
  /// be unreadable there although the relay took it.
  Future<void> markRefused(String id);

  /// Removes everything that waits to be sent, to every contact, and
  /// returns the IDs removed. The packets were already encrypted, so each
  /// session has moved past them: the contact sees a gap in the chain, as
  /// for a packet the relay lost. The files that waited for their pieces
  /// to be sent are removed too. OGRANSKAT (G15).
  Future<List<String>> clearOutbox();

  /// Removes one thing that waits to be sent, as [clearOutbox] does with
  /// all of it: the entry [id], and if it is a piece of a file, every piece
  /// of that file and the file itself. Returns the IDs removed; none if
  /// [id] has already left the outbox. OGRANSKAT (G15).
  Future<List<String>> removeFromOutbox(String id);

  /// Handles one packet from [peer] in the order of 0004 §6 and saves the
  /// result before returning. Show the message only after this returns.
  ///
  /// [writtenAt] reads, from a message's text, when the contact wrote it by
  /// the contact's own clock (the payload's `t`), or gives null. It is what
  /// lets an old session be removed (0009 (iv), condition 4): without it no
  /// session is ever made old. It gets the text before it is saved, so it
  /// must only parse it: never show, keep or log it (0004 §6).
  ///
  /// With [onlySaved] a [peer] that is no saved contact throws, and nothing
  /// is saved: a contact that was removed while its packet was on its way
  /// must not come back (F17, G15).
  Future<OlmReceiveResult> receive(
    List<int> peer,
    Uint8List packet, {
    DateTime? Function(String text)? writtenAt,
    bool onlySaved = false,
  });

  /// Removes the sessions that rule (iv) in 0009 allows, and returns how
  /// many. Every save removes old sessions too; this is for the times when
  /// nothing else is saved. A contact that is silent keeps all its
  /// sessions. Then forgets the shown one-time keys nobody used in time
  /// (0004 §8 (a)), as showing the QR code does. OGRANSKAT (0009).
  Future<int> removeOldSessions();

  /// Messages read and saved but not yet shown.
  Future<List<OlmIncoming>> inbox();

  /// The app has shown the message: remove it. With [keep] it is kept in
  /// the history first (0010 (B)).
  Future<void> markShown(String id, {bool keep = false});

  /// Every message kept in the history, per contact in the order kept. An
  /// entry that cannot be read is left out.
  Future<List<OlmHistoryItem>> history();

  /// The contact [peer] has said that it has shown these (0031): the sent
  /// messages in the history with the IDs in [messages]
  /// ([OlmHistoryItem.id]) and the sent files with the IDs in [files] are
  /// marked as read. Only that they were read is saved, never when. An ID
  /// that is not kept, or is not a sent one to [peer], changes nothing.
  Future<void> markRead(
    List<int> peer, {
    List<String> messages = const [],
    List<String> files = const [],
  });

  /// Removes from the history every message kept before [olderThan].
  Future<void> pruneHistory(DateTime olderThan);

  /// Removes the whole history.
  Future<void> clearHistory();

  /// What the app last saved with [saveClockNote], or null.
  Future<String?> clockNote();

  /// Saves [note], how the phone's clock stood against the time since the
  /// phone started. The app reads it before it removes old history, so that
  /// a clock that is wrong removes nothing. Nothing secret, and not read
  /// here.
  Future<void> saveClockNote(String note);

  /// Keeps a file received from [peer] (0017, "Mottagaren" 5) in a vault
  /// entry of its own, as one that waits to be shown. False, and nothing
  /// is written, if a received file with this [id] from [peer] is already
  /// kept or [peer] is no contact.
  ///
  /// Throws [CryptoException] for an empty [id] or [kind], or for [bytes]
  /// that are empty or more than [maxFileBytes].
  ///
  /// A kept file follows the history: [pruneHistory] and [clearHistory]
  /// remove it once it has a time ([OlmFile.keptAt]), and [removeContact]
  /// always. [asksReceipt] is kept with it ([OlmFile.asksReceipt], 0031).
  /// OGRANSKAT (0017).
  Future<bool> keepFile(
    List<int> peer, {
    required String id,
    required String kind,
    required DateTime sentAt,
    required Uint8List bytes,
    bool asksReceipt = false,
  });

  /// The largest file [keepFile] and [encryptAll] keep.
  static const int maxFileBytes = 1 << 20;

  /// Every kept file, without its bytes.
  Future<List<OlmFile>> files();

  /// The bytes of a kept file. Null if it is not kept, or its entry is
  /// gone or cannot be read.
  Future<Uint8List?> fileBytes(
    List<int> peer,
    String id, {
    required bool outgoing,
  });

  /// A received file that waited has been shown: with [keep] it is history
  /// from now, otherwise it is removed. Nothing happens for a file that is
  /// not kept or does not wait.
  Future<void> markFileShown(List<int> peer, String id, {bool keep = false});

  /// Packets from [peer] that gave no message.
  Future<OlmFailureCounts> failureCounts(List<int> peer);

  /// The app has shown [shown] for [peer] (0004 §10): takes them off the
  /// saved counters. Failures counted after [shown] was read stay.
  Future<void> clearFailureCounts(List<int> peer, OlmFailureCounts shown);

  /// Keeps [profile], what the contact [peer] has sent about itself (0015,
  /// item 6), if [serial] is higher than the one kept, and says whether it
  /// was kept. It is saved in a vault entry of its own with a random name,
  /// as the history is, not in the state entry. The text is opaque here.
  /// False for someone who is not a contact.
  Future<bool> keepContactProfile(
    List<int> peer, {
    required int serial,
    required String profile,
  });

  /// What each contact has sent about itself. A contact whose entry cannot
  /// be read is left out.
  Future<List<OlmContactProfile>> contactProfiles();

  /// The app's settings (0005, item 9): the server address and the fetch
  /// interval, as text. They are kept in the same vault entry as everything
  /// else (0005 (A)). Empty if none are saved or there is no account.
  Future<Map<String, String>> appSettings();

  /// Saves [settings] in place of the old ones. Throws if there is no
  /// account: call [ensureAccount] first.
  Future<void> saveAppSettings(Map<String, String> settings);

  /// The relay's marker per mailbox (0016, F25a): mailbox ID (hex) ->
  /// where the next fetch starts, as the app gave it. Opaque here. Empty if
  /// none are saved or there is no account.
  Future<Map<String, String>> relayCursors();

  /// Saves [cursor] for [mailbox] (hex) in the state entry. Markers saved
  /// longer ago than the packets' hashes are kept are removed on every
  /// save, since the relay's packets are gone by then too. Throws if there
  /// is no account.
  Future<void> saveRelayCursor(String mailbox, String cursor);
}
