import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/qr/nfc_meeting.dart';
import 'package:sha/features/qr/nfc_protocol.dart';

/// The NFC frame and one meeting (0026), with the Kotlin side faked: two
/// [NfcMeeting]s are linked the way two phones would be, one reading and
/// one answering as a card.
void main() {
  String code(int n) => 'shaid:2:${'A' * 127}$n';

  group('NfcFrame', () {
    test('the answer says when the card\'s code has gone out', () {
      final card = NfcCard(code(1));
      expect(card.respond(NfcFrame.select()).spent, isFalse);
      expect(card.respond(NfcFrame.exchange(code(2))).spent, isTrue);
      expect(card.respond(NfcFrame.done()).spent, isTrue);
      // Refused commands after that still say so.
      expect(card.respond(NfcFrame.select()).spent, isTrue);
    });

    test('SELECT must be exact: P2 and length', () {
      final card = NfcCard(code(1));
      final p2 = NfcFrame.select()..[3] = 0x0C;
      expect(card.respond(p2).response, NfcFrame.unknownCommand);
      final longer = Uint8List.fromList([...NfcFrame.select(), 0x00]);
      expect(card.respond(longer).response, NfcFrame.unknownCommand);
      expect(card.respond(NfcFrame.select()).response, [1, 0x90, 0x00]);
    });

    test('a whole exchange gives each side the other\'s code', () {
      final card = NfcCard(code(1));
      final commands = NfcFrame.readerCommands(code(2));
      final answers = [for (final c in commands) card.respond(c)];
      expect(
        NfcFrame.readerResult([for (final a in answers) a.response]),
        code(1),
      );
      expect(answers.last.peerCode, code(2));
      expect(answers.take(2).any((a) => a.finished), isFalse);
      expect(card.finished, isTrue);
    });

    test(
      'the card answers SELECT with the version and nothing of its code',
      () {
        final card = NfcCard(code(1));
        expect(card.respond(NfcFrame.select()).response, [1, 0x90, 0x00]);
        expect(card.spent, isFalse);
      },
    );

    test('a wrong AID, a wrong order or an unknown command is refused', () {
      final card = NfcCard(code(1));
      final wrongAid = NfcFrame.select()..[9] = 0x02;
      expect(card.respond(wrongAid).response, NfcFrame.unknownCommand);
      expect(
        card.respond(NfcFrame.exchange(code(2))).response,
        NfcFrame.wrongOrder,
      );
      expect(card.respond(NfcFrame.done()).response, NfcFrame.wrongOrder);
      card.respond(NfcFrame.select());
      expect(card.respond(NfcFrame.done()).response, NfcFrame.wrongOrder);
      expect(
        card.respond(Uint8List.fromList([0x80, 0x55, 0, 0])).response,
        NfcFrame.unknownCommand,
      );
      expect(card.spent, isFalse);
    });

    test('once its code is sent, the card never sends it again', () {
      final card = NfcCard(code(1));
      card.respond(NfcFrame.select());
      card.respond(NfcFrame.exchange(code(2)));
      expect(card.spent, isTrue);
      // A new link starts with SELECT: refused.
      expect(card.respond(NfcFrame.select()).response, NfcFrame.wrongOrder);
      expect(
        card.respond(NfcFrame.exchange(code(3))).response,
        NfcFrame.wrongOrder,
      );
    });

    test(
      'a body that is not printable ASCII, empty or too long is refused',
      () {
        for (final body in [
          <int>[],
          [0x41, 0x00, 0x42],
          [0xC3, 0xA5],
          List.filled(NfcFrame.maxCode + 1, 0x41),
        ]) {
          final card = NfcCard(code(1))..respond(NfcFrame.select());
          final apdu = Uint8List.fromList([
            0x80,
            0x10,
            0,
            0,
            body.length & 0xFF,
            ...body,
            0,
          ]);
          expect(
            card.respond(apdu).response,
            NfcFrame.wrongLength,
            reason: '$body',
          );
          expect(card.spent, isFalse);
        }
        expect(() => NfcFrame.exchange('å'), throwsArgumentError);
        expect(() => NfcFrame.exchange('A' * 251), throwsArgumentError);
      },
    );

    test('the reader takes the code only after all three answers are ok', () {
      final ok = Uint8List.fromList(NfcFrame.ok);
      final version = Uint8List.fromList([1, 0x90, 0x00]);
      final body = Uint8List.fromList([...code(1).codeUnits, 0x90, 0x00]);
      expect(NfcFrame.readerResult([version, body, ok]), code(1));
      expect(NfcFrame.readerResult([version, body]), isNull);
      expect(
        NfcFrame.readerResult([
          version,
          body,
          Uint8List.fromList(NfcFrame.wrongOrder),
        ]),
        isNull,
      );
      expect(
        NfcFrame.readerResult([
          Uint8List.fromList([2, 0x90, 0]),
          body,
          ok,
        ]),
        isNull,
      );
      expect(
        NfcFrame.readerResult([
          version,
          Uint8List.fromList([...code(1).codeUnits, 0x6A, 0x82]),
          ok,
        ]),
        isNull,
      );
    });
  });

  group('NfcMeeting', () {
    test('if no new code can be made, NFC is turned off', () async {
      var calls = 0;
      final platform = _FakeNfc();
      final meeting = NfcMeeting(
        platform: platform,
        newCode: () async {
          if (calls++ > 0) throw StateError('no account');
          return 'shaid:2:${'A' * 128}';
        },
      );
      final r = meeting.run();
      await pumpEventQueue();
      await meeting.onCommand(NfcFrame.select());
      await meeting.onCommand(NfcFrame.exchange(code(9)));
      meeting.onCardLost();
      expect(((await r) as NfcStopped).reason, NfcStop.failed);
      expect(platform.stops, 1);
    });

    test('a late "card lost" after the end makes no new code', () async {
      final b = _Phone('B');
      final r = b.meeting.run();
      await pumpEventQueue();
      await b.meeting.onCommand(NfcFrame.select());
      await b.meeting.onCommand(NfcFrame.exchange(code(9)));
      b.meeting.onStopped(NfcStop.timeout);
      await r;
      b.meeting.onCardLost();
      await pumpEventQueue();
      expect(b.meeting.codesMade, 1);
    });

    test('closed while the first code is made: NFC never turns on', () async {
      final made = Completer<String>();
      final platform = _FakeNfc();
      final meeting = NfcMeeting(
        platform: platform,
        newCode: () => made.future,
      );
      final r = meeting.run();
      await meeting.cancel();
      made.complete('shaid:2:${'A' * 128}');
      expect(((await r) as NfcStopped).reason, NfcStop.background);
      expect(platform.starts, 0);
    });

    test(
      'an exchange ends the meeting on both phones with the other\'s code',
      () async {
        final a = _Phone('A');
        final b = _Phone('B');
        final ra = a.meeting.run();
        final rb = b.meeting.run();
        await pumpEventQueue();
        await a.readsFrom(b);
        final outA = await ra;
        final outB = await rb;
        expect((outA as NfcExchanged).code, b.codes.single);
        expect((outB as NfcExchanged).code, a.codes.single);
        // Each also says which of its own codes went out in the exchange
        // (0029, rule 5).
        expect(outA.sent, a.codes.single);
        expect(outB.sent, b.codes.single);
        // The reader turns NFC off itself; the card's Kotlin side does it
        // after sending the answer to DONE.
        expect(a.platform.stops, 1);
        expect(b.lastDone, isTrue);
      },
    );

    test(
      'a broken attempt gives the card a new code, never the old one again',
      () async {
        final a = _Phone('A');
        final b = _Phone('B');
        unawaited(a.meeting.run());
        unawaited(b.meeting.run());
        await pumpEventQueue();
        // The link breaks after the card sent its code.
        await a.readsFrom(b, upTo: 2);
        b.meeting.onCardLost();
        a.meeting.onRead(2, a.lastResponses);
        await pumpEventQueue();
        expect(b.meeting.codesMade, 2);
        expect(a.meeting.codesMade, 2);
        // The next try carries the new codes.
        expect(a.platform.commands[1], NfcFrame.exchange(a.codes[1]));
        final second = await a.readsFrom(b);
        expect(second, b.codes[1]);
        expect(b.codes[1], isNot(b.codes[0]));
      },
    );

    test('a broken attempt before any code went out keeps the code', () async {
      final a = _Phone('A');
      final b = _Phone('B');
      unawaited(a.meeting.run());
      unawaited(b.meeting.run());
      await pumpEventQueue();
      await a.readsFrom(b, upTo: 1);
      b.meeting.onCardLost();
      a.meeting.onRead(1, a.lastResponses);
      await pumpEventQueue();
      expect(a.meeting.codesMade, 1);
      expect(b.meeting.codesMade, 1);
    });

    test(
      'a stranger\'s read spends the code, and the next one is new',
      () async {
        final b = _Phone('B');
        unawaited(b.meeting.run());
        await pumpEventQueue();
        await b.meeting.onCommand(NfcFrame.select());
        await b.meeting.onCommand(NfcFrame.exchange(code(9)));
        b.meeting.onCardLost();
        await pumpEventQueue();
        expect(b.meeting.codesMade, 2);
        expect(b.meeting.ended, isFalse);
      },
    );

    test('60 seconds or the background end it without a code', () async {
      final a = _Phone('A');
      final r = a.meeting.run();
      await pumpEventQueue();
      a.meeting.onStopped(NfcStop.timeout);
      expect(((await r) as NfcStopped).reason, NfcStop.timeout);
    });

    test('after the end, the card answers "not here"', () async {
      final a = _Phone('A');
      final r = a.meeting.run();
      await pumpEventQueue();
      await a.meeting.cancel();
      await r;
      expect(
        (await a.meeting.onCommand(NfcFrame.select())).response,
        NfcFrame.notActive,
      );
    });
  });
}

class _FakeNfc implements NfcPlatform {
  List<Uint8List> commands = [];
  NfcListener? listener;
  int stops = 0;
  int starts = 0;

  @override
  Future<NfcState> state() async => NfcState.on;

  @override
  Future<void> start(List<Uint8List> commands, NfcListener listener) async {
    starts++;
    this.commands = commands;
    this.listener = listener;
  }

  @override
  Future<void> update(List<Uint8List> commands) async =>
      this.commands = commands;

  @override
  Future<void> stop(NfcListener owner) async => stops++;

  @override
  Future<void> openSettings() async {}
}

class _Phone {
  _Phone(this.name) {
    meeting = NfcMeeting(
      platform: platform,
      newCode: () async {
        final c = 'shaid:2:$name${'x' * 120}${codes.length}';
        codes.add(c);
        return c;
      },
    );
  }

  final String name;
  final platform = _FakeNfc();
  final codes = <String>[];
  late final NfcMeeting meeting;
  List<Uint8List> lastResponses = [];
  bool lastDone = false;

  /// This phone reads [other], sending its first [upTo] commands. Returns
  /// the other's code if the read went all the way; reports it as the
  /// Kotlin side would only when all three were sent.
  Future<String?> readsFrom(_Phone other, {int upTo = 3}) async {
    lastResponses = [];
    for (final c in platform.commands.take(upTo)) {
      final answer = await other.meeting.onCommand(c);
      other.lastDone = answer.finished;
      lastResponses.add(answer.response);
    }
    if (upTo < 3) return null;
    meeting.onRead(3, lastResponses);
    await pumpEventQueue();
    return NfcFrame.readerResult(lastResponses);
  }
}
