import 'dart:convert';
import 'dart:typed_data';

/// The thin frame around the contact code over NFC (0026, "Så skulle det
/// fungera"). OGRANSKAT (0026, 0029): what is sent is the same text as the
/// QR code, `shaid:3` with the meeting's secret, and the check code is
/// compared as for QR.
///
/// One phone reads (reader mode), the other answers as a card (HCE). Three
/// commands (ISO 7816-4 APDUs), in this order:
///
/// 1. `SELECT` SHA's AID. The card answers its frame version.
/// 2. `EXCHANGE` with the reader's code. The card answers with its own.
/// 3. `DONE`. The card answers ok, and only then do both show the sheet.
///
/// No cryptography: the bytes are the code text in ASCII, read like a
/// scanned code (`addMetContact`). The Kotlin side only carries
/// bytes (`android/.../nfc/`).
abstract final class NfcFrame {
  /// A proprietary AID (first nibble F, ISO 7816-5): "SHA", version 1.
  static const List<int> aid = [0xF0, 0x53, 0x48, 0x41, 0x01];

  static const int version = 1;

  /// The longest code: a short APDU carries at most 255 bytes. Today's code
  /// is `shaid:3`, 147 characters (0029).
  static const int maxCode = 250;

  static const int _claIso = 0x00;
  static const int _claOwn = 0x80;
  static const int _insSelect = 0xA4;
  static const int _insExchange = 0x10;
  static const int _insDone = 0x12;

  /// Status words (ISO 7816-4).
  static const List<int> ok = [0x90, 0x00];
  static const List<int> notActive = [0x6A, 0x82];
  static const List<int> wrongOrder = [0x69, 0x85];
  static const List<int> wrongLength = [0x67, 0x00];
  static const List<int> unknownCommand = [0x6D, 0x00];

  static Uint8List select() => Uint8List.fromList([
    _claIso, _insSelect, 0x04, 0x00, aid.length, ...aid, 0x00, //
  ]);

  static Uint8List exchange(String code) {
    final bytes = _ascii(code);
    if (bytes == null || bytes.isEmpty || bytes.length > maxCode) {
      throw ArgumentError('Not a code that fits a frame');
    }
    return Uint8List.fromList([
      _claOwn, _insExchange, 0x00, 0x00, bytes.length, ...bytes, 0x00, //
    ]);
  }

  static Uint8List done() =>
      Uint8List.fromList([_claOwn, _insDone, 0x00, 0x00]);

  /// The reader's three commands for [code].
  static List<Uint8List> readerCommands(String code) => [
    select(),
    exchange(code),
    done(),
  ];

  /// The other phone's code from the reader's answers, or null if the
  /// exchange did not go all the way. [responses] are the answers in order;
  /// the Kotlin side stops at the first one that is not ok.
  static String? readerResult(List<Uint8List> responses) {
    if (responses.length != 3) return null;
    if (!_equal(responses[0], [version, ...ok])) return null;
    final code = _body(responses[1]);
    if (code == null) return null;
    if (!_equal(responses[2], ok)) return null;
    return code;
  }

  static String? _body(Uint8List response) {
    if (response.length < 3 || response.length > maxCode + 2) return null;
    if (!_endsOk(response)) return null;
    return _text(response.sublist(0, response.length - 2));
  }

  static bool _endsOk(Uint8List r) =>
      r.length >= 2 && r[r.length - 2] == ok[0] && r[r.length - 1] == ok[1];

  static Uint8List? _ascii(String text) {
    final units = text.codeUnits;
    if (units.any((u) => u < 0x21 || u > 0x7E)) return null;
    return Uint8List.fromList(units);
  }

  /// Printable ASCII only, as in a contact code.
  static String? _text(List<int> bytes) {
    if (bytes.isEmpty || bytes.any((b) => b < 0x21 || b > 0x7E)) return null;
    return ascii.decode(bytes);
  }

  static bool _equal(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// The card's answer to one command.
final class NfcCardAnswer {
  const NfcCardAnswer(this.response, {this.peerCode, this.spent = false});

  final Uint8List response;

  /// The reader's code, set only on the answer to `DONE`: the exchange went
  /// all the way, and NFC is turned off after this answer.
  final String? peerCode;

  /// The card's code has gone out with this answer or before it: the
  /// Kotlin side then stops sending it as a reader too.
  final bool spent;

  bool get finished => peerCode != null;
}

/// The card side of one attempt (HCE). A new [NfcCard], with a new code,
/// for each attempt: see [spent].
final class NfcCard {
  NfcCard(this.code) {
    // Checks the code once, so that answering cannot throw.
    NfcFrame.exchange(code);
  }

  final String code;

  _CardStep _step = _CardStep.idle;
  String? _peer;

  /// This card's code has been sent. If the exchange then does not finish,
  /// the code must not be used again (0026: a new code for each attempt).
  bool get spent => _step.index >= _CardStep.exchanged.index;

  bool get finished => _step == _CardStep.finished;

  NfcCardAnswer respond(Uint8List apdu) {
    if (finished) return _answer(NfcFrame.wrongOrder);
    if (_isSelect(apdu)) {
      // A new SELECT after the code was sent is a new link: refused, so
      // that the same code is never sent twice.
      if (spent) return _answer(NfcFrame.wrongOrder);
      _step = _CardStep.selected;
      return _answer([NfcFrame.version, ...NfcFrame.ok]);
    }
    if (apdu.length < 4 || apdu[0] != 0x80) {
      return _answer(NfcFrame.unknownCommand);
    }
    switch (apdu[1]) {
      case NfcFrame._insExchange:
        if (_step != _CardStep.selected) return _answer(NfcFrame.wrongOrder);
        final peer = _exchangeBody(apdu);
        if (peer == null) return _answer(NfcFrame.wrongLength);
        _peer = peer;
        _step = _CardStep.exchanged;
        return _answer([...NfcFrame._ascii(code)!, ...NfcFrame.ok]);
      case NfcFrame._insDone:
        if (_step != _CardStep.exchanged || apdu.length != 4) {
          return _answer(NfcFrame.wrongOrder);
        }
        _step = _CardStep.finished;
        return NfcCardAnswer(
          Uint8List.fromList(NfcFrame.ok),
          peerCode: _peer,
          spent: true,
        );
      default:
        return _answer(NfcFrame.unknownCommand);
    }
  }

  NfcCardAnswer _answer(List<int> bytes) =>
      NfcCardAnswer(Uint8List.fromList(bytes), spent: spent);

  /// `00 A4 04 00 Lc <AID> [Le]`, with exactly SHA's AID.
  static bool _isSelect(Uint8List apdu) {
    final n = NfcFrame.aid.length;
    if (apdu.length != 5 + n && apdu.length != 6 + n) return false;
    return apdu[0] == 0x00 &&
        apdu[1] == NfcFrame._insSelect &&
        apdu[2] == 0x04 &&
        apdu[3] == 0x00 &&
        apdu[4] == n &&
        NfcFrame._equal(apdu.sublist(5, 5 + n), NfcFrame.aid);
  }

  /// `80 10 00 00 Lc <Lc bytes> [Le]`.
  static String? _exchangeBody(Uint8List apdu) {
    if (apdu.length < 6) return null;
    final lc = apdu[4];
    if (lc == 0 || lc > NfcFrame.maxCode) return null;
    final rest = apdu.length - 5 - lc;
    if (rest != 0 && rest != 1) return null;
    return NfcFrame._text(apdu.sublist(5, 5 + lc));
  }
}

enum _CardStep { idle, selected, exchanged, finished }
