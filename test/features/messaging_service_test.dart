// The conversation keys the messaging service holds in memory, with a
// crypto service that only counts them.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/messaging_service.dart';
import 'package:sha/features/contacts/contacts_store.dart';

final class _Keys implements ConversationKeys {
  _Keys(this.peer);

  @override
  final IdentityHash peer;
}

final class _Crypto implements CryptoService {
  final List<ConversationKeys> made = [];
  final List<ConversationKeys> forgotten = [];

  @override
  Future<ConversationKeys> conversationKeys(PublicIdentity peer) async {
    final keys = _Keys(peer.hash);
    made.add(keys);
    return keys;
  }

  @override
  void forget(ConversationKeys keys) => forgotten.add(keys);

  @override
  Future<Uint8List> mailboxId(
    ConversationKeys keys,
    MessageDirection direction,
    int epoch,
  ) async => Uint8List(16);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Contact _contact(int seed) => Contact(
  identity: PublicIdentity(List.generate(32, (i) => i + seed)),
  name: 'K$seed',
  verifiedAt: DateTime(2026, 12, 1),
);

void main() {
  test('a removed contact\'s conversation keys are destroyed at once, and no '
      'one else\'s (kodgranskningen 2026-12-07)', () async {
    final crypto = _Crypto();
    final messaging = MessagingService(crypto);
    final (a, b) = (_contact(1), _contact(2));
    await messaging.outgoingMailbox(a);
    await messaging.outgoingMailbox(b);
    await messaging.outgoingMailbox(a);
    expect(crypto.made, hasLength(2), reason: 'kept between messages');

    messaging.forgetContact(a.id);
    messaging.forgetContact('okänd');
    await pumpEventQueue();
    expect(crypto.forgotten, [crypto.made.first]);

    messaging.dispose();
    await pumpEventQueue();
    expect(crypto.forgotten, crypto.made);
  });
}
