// 0031: the read receipt's format, and the `q` that asks for one.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/confirmation_payload.dart';
import 'package:sha/features/chat/message_payload.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/chat/receipt_payload.dart';
import 'package:sha/features/profile/profile.dart';

String id(int n) => n.toRadixString(16).padLeft(32, '0');

void main() {
  final at = DateTime.utc(2026, 12, 23, 10);

  test('a receipt names texts and files, and reads back the same', () {
    final r = ReceiptPayload(
      id: id(1),
      sentAt: at,
      texts: [id(2), id(3)],
      files: [id(4)],
    );
    final back = ReceiptPayload.decode(r.encode())!;
    expect(back.id, id(1));
    expect(back.sentAt, at);
    expect(back.texts, [id(2), id(3)]);
    expect(back.files, [id(4)]);
    // The padding's spaces after the JSON are allowed.
    expect(ReceiptPayload.decode('${r.encode()}   '), isNotNull);
  });

  test('a receipt is nothing else, and nothing else is a receipt', () {
    final r = ReceiptPayload(id: id(1), sentAt: at, texts: [id(2)]).encode();
    expect(MessagePayload.decode(r), isNull);
    expect(ProfilePayload.decode(r), isNull);
    expect(ConfirmationPayload.decode(r), isNull);
    expect(PiecePayload.decode(r), isNull);
    expect(PiecePayload.brokenWhole(r), isNull);

    final message = MessagePayload(id: id(1), sentAt: at, text: 'hej');
    expect(ReceiptPayload.decode(message.encode()), isNull);
    expect(
      ReceiptPayload.decode(
        ConfirmationPayload(id: id(1), sentAt: at).encode(),
      ),
      isNull,
    );
    // One payload has one meaning: a receipt with a text is a message.
    final both = jsonEncode({
      'v': 3,
      'id': id(1),
      't': 0,
      'm': 'hej',
      'r': [id(2)],
    });
    expect(ReceiptPayload.decode(both), isNull);
    expect(MessagePayload.decode(both), isNotNull);
  });

  test('a contact is not trusted to follow the format', () {
    Map<String, Object?> base() => {'v': 3, 'id': id(1), 't': 0};
    String? bad(Map<String, Object?> more) =>
        ReceiptPayload.decode(jsonEncode({...base(), ...more}))?.id;
    expect(bad({}), isNull, reason: 'names nothing');
    expect(bad({'r': <String>[]}), isNull);
    expect(bad({'r': 'x'}), isNull);
    expect(
      bad({
        'r': [1],
      }),
      isNull,
    );
    expect(
      bad({
        'r': [''],
      }),
      isNull,
    );
    expect(
      bad({
        'r': ['x' * 65],
      }),
      isNull,
    );
    expect(
      bad({
        'r': ['x' * 64],
      }),
      id(1),
    );
    expect(bad({'r': List.generate(ReceiptPayload.maxIds + 1, id)}), isNull);
    expect(
      bad({
        'r': List.generate(ReceiptPayload.maxIds, id),
        'f': [id(99)],
      }),
      isNull,
      reason: 'too many together',
    );
    expect(bad({'r': List.generate(ReceiptPayload.maxIds, id)}), id(1));
    expect(
      bad({
        'f': [id(2)],
        'c': 1,
      }),
      isNull,
    );
    expect(ReceiptPayload.decode('inte json'), isNull);
    expect(
      ReceiptPayload.decode(
        jsonEncode({
          ...base(),
          'v': 2,
          'r': [id(2)],
        }),
      ),
      isNull,
    );
  });

  test('up to five IDs fit the smallest packet, and the most allowed fit '
      'the second smallest', () {
    String of(int n) => ReceiptPayload(
      id: id(0),
      sentAt: at,
      texts: List.generate(n, id),
    ).encode();
    final sizes = OlmPadding.buckets;
    expect(OlmPadding.pad(of(ReceiptPayload.smallIds)).length, sizes[0] - 1);
    expect(OlmPadding.pad(of(ReceiptPayload.maxIds)).length, sizes[1] - 1);
    expect(
      () => ReceiptPayload(
        id: id(0),
        sentAt: at,
        texts: List.generate(ReceiptPayload.maxIds + 1, id),
      ).encode(),
      throwsStateError,
    );
    expect(
      () => ReceiptPayload(id: id(0), sentAt: at).encode(),
      throwsStateError,
    );
  });

  test('a message asks for a receipt only with "q":1, and an app from '
      'before 0031 reads the message as before', () {
    final plain = MessagePayload(id: id(1), sentAt: at, text: 'hej');
    expect(plain.encode(), isNot(contains('"q"')));
    expect(MessagePayload.decode(plain.encode())!.asksReceipt, isFalse);

    final asking = MessagePayload(
      id: id(1),
      sentAt: at,
      text: 'hej',
      asksReceipt: true,
    );
    final back = MessagePayload.decode(asking.encode())!;
    expect(back.asksReceipt, isTrue);
    expect(back.text, 'hej');
    for (final q in [0, 2, true, '1', null]) {
      final other = jsonEncode({
        'v': 3,
        'id': id(1),
        't': 0,
        'm': 'hej',
        'q': q,
      });
      expect(MessagePayload.decode(other)!.asksReceipt, isFalse, reason: '$q');
    }
  });
}
