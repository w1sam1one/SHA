import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/contacts/contacts_store.dart';

import '../support/two_apps.dart';

/// helhetsgranskningen 2026-11, b-small: right after start the contact list
/// is empty until the saved contacts have been read, so the scanner must
/// wait for them, or a known contact counts as new.
void main() {
  test('byIdWhenReady finds a saved contact right after start', () async {
    final (alice, bob) = await met();
    final id = bob.peer.id;
    bob.container.dispose();
    bob.newContainer();
    final store = bob.container.read(contactsProvider.notifier);
    expect(store.byId(id), isNull, reason: 'not read yet');
    final found = await store.byIdWhenReady(id);
    expect(found?.name, 'Alice');
    expect(alice.contacts.single.name, 'Bob');
  });

  test('byIdWhenReady gives null for a stranger, after reading', () async {
    final (_, bob) = await met();
    bob.container.dispose();
    bob.newContainer();
    final store = bob.container.read(contactsProvider.notifier);
    expect(await store.byIdWhenReady('okänd'), isNull);
    expect(store.byId(bob.peer.id)?.name, 'Alice', reason: 'read meanwhile');
  });
}
