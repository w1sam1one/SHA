// The chat closes while a message is being encrypted (helhetsgranskningen
// 2026-11, b-B1). chatProvider is auto-disposed, so the controller is gone
// when the encryption returns. The message must still reach the chat's
// store and the server: before the fix, send threw UnmountedRefException
// after the await, the message sat in the outbox without being shown, and
// the next round sent it without the chat ever showing it.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/chat_controller.dart';

import '../support/in_memory_vault.dart';
import '../support/two_apps.dart';

/// A vault whose next write of the Olm state waits for [gate].
final class GatedVault extends InMemoryVault {
  Completer<void>? gate;
  final Completer<void> reached = Completer();

  @override
  Future<void> write(String name, Uint8List value) async {
    final g = gate;
    if (g != null && name == 'olm.state.v1') {
      gate = null;
      if (!reached.isCompleted) reached.complete();
      await g.future;
    }
    await super.write(name, value);
  }
}

void main() {
  test('a message sent as the chat closes still reaches the chat and the '
      'server', () async {
    final relay = FakeRelay();
    final vault = GatedVault();
    final alice = await App(relay, vault).start();
    final bob = await App(relay).start();
    await exchange(alice, bob);
    final id = alice.peer.id;
    final sub = alice.container.listen(chatProvider(id), (_, _) {});
    final controller = alice.container.read(chatProvider(id).notifier);
    final gate = Completer<void>();
    vault.gate = gate;
    final sending = controller.send('hej');
    await vault.reached.future; // encrypting, about to save the outbox
    sub.close(); // the user leaves the chat
    await alice.container.pump();
    gate.complete();
    await sending; // must not throw
    await pumpEventQueue();
    expect(alice.texts, ['hej'], reason: 'the chat must show it');
    expect(relay.dropped, hasLength(1), reason: 'sent right away');
    expect(await alice.crypto.olm.outbox(), isEmpty);
  });

  // Kryptogranskningen 2026-12-07, fynd 9. Where the user's spaces at the
  // end go: the chat removes them (and line breaks) at both ends before
  // the text is encrypted. The padding does not (transport_test.dart).
  test('the chat sends the text without spaces and line breaks at the ends; '
      'those inside stay', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bob = await App(relay).start();
    await exchange(alice, bob);
    final id = alice.peer.id;
    final sub = alice.container.listen(chatProvider(id), (_, _) {});
    addTearDown(sub.close);
    final controller = alice.container.read(chatProvider(id).notifier);
    await controller.send('  hej  du \n');
    await controller.send('   \n');
    await pumpEventQueue();
    expect(alice.texts, ['hej  du'], reason: 'nothing sent for only spaces');
    await bob.fetchAll();
    expect(bob.texts, ['hej  du']);
  });
}
