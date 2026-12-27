import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../crypto/crypto.dart';

class Contact {
  const Contact({
    required this.identity,
    required this.name,
    required this.verifiedAt,
    this.olm,
  });

  /// From the contact's saved Olm state (P4).
  factory Contact.fromOlm(OlmContact c) => Contact(
    // A contact met with `shaid:3` has no addressing key (0029). Nothing in
    // the app makes one yet; its mailboxes come from the meeting's key in
    // the next step of F33, before the app can scan such a code.
    identity: PublicIdentity(c.addressingKey ?? c.identityKey),
    name: c.name,
    verifiedAt: c.metAt,
    olm: c,
  );

  /// The contact's addressing key (0004 §3 (A)): mailbox IDs only.
  final PublicIdentity identity;
  final String name;

  /// When the two people met and confirmed matching verification codes.
  final DateTime verifiedAt;

  /// The contact as saved with Olm. Null only in older tests.
  final OlmContact? olm;

  /// SHA-256 of the Olm identity key (0004 §1); before Olm, of the X25519
  /// key.
  String get id => olm?.id ?? identity.hash.hex;
}

/// The contact list. Saved contacts are read from the Olm state, which is
/// the vault's single state entry (0005 (A)).
class ContactsStore extends Notifier<List<Contact>> {
  Future<void>? _ready;

  /// Completes when the saved contacts have been read. If the read failed
  /// (for example on a locked phone), the next call tries again.
  Future<void> get ready => _ready ??= Future(_load).catchError((Object e) {
    _ready = null;
    throw e;
  });

  @override
  List<Contact> build() {
    ready.ignore();
    return const [];
  }

  Future<void> _load() async {
    if (!ref.mounted) return; // rebuilt or disposed before the load ran
    final saved = await ref.read(cryptoServiceProvider).olm.contacts();
    if (!ref.mounted || saved.isEmpty) return;
    for (final c in saved) {
      _put(Contact.fromOlm(c));
    }
  }

  Contact? byId(String id) {
    for (final contact in state) {
      if (contact.id == id) return contact;
    }
    return null;
  }

  /// [byId] once the saved contacts have been read: right after start the
  /// list is still empty, and a known contact would otherwise count as new
  /// (helhetsgranskningen 2026-11, b-small). Throws if they cannot be read.
  Future<Contact?> byIdWhenReady(String id) async {
    await ready;
    return byId(id);
  }

  /// Keeps [contact] in the list only (tests and older code).
  void add(Contact contact) => _put(contact);

  /// Saves a contact from a scanned code with its Olm session, then lists it.
  Future<Contact> addScanned({
    required OlmContactBundle bundle,
    required PublicIdentity addressingKey,
    required String name,
    required DateTime metAt,
  }) async {
    final olm = ref.read(cryptoServiceProvider).olm;
    final OlmContact saved;
    try {
      saved = await olm.addContact(
        bundle: bundle,
        addressingKey: addressingKey.publicKey,
        name: name,
        metAt: metAt,
      );
    } catch (_) {
      // The call may have saved although it threw (olm_service.dart): the
      // saved contacts are read again, so a saved one is listed now, not at
      // the next start (helhetsgranskningen 2026-11, a-5, review of #78).
      // The original error is the one kept.
      try {
        for (final c in await olm.contacts()) {
          _put(Contact.fromOlm(c));
        }
      } catch (_) {}
      rethrow;
    }
    final contact = Contact.fromOlm(saved);
    _put(contact);
    return contact;
  }

  /// Takes the contact off the list, before it is removed from what is
  /// saved (F17, [Transport.deleteContact]). From now on [isRemoved] says
  /// so, until the contact is met again or [keepAfterAll].
  void remove(String id) {
    _removed.add(id);
    state = [
      for (final c in state)
        if (c.id != id) c,
    ];
  }

  /// The removal of the contact failed: [reload] may list it again.
  void keepAfterAll(String id) => _removed.remove(id);

  /// Whether [remove] took the contact off the list and it has not come
  /// back since: nothing more is read from it or sent to it.
  bool isRemoved(String id) => _removed.contains(id);

  final Set<String> _removed = {};

  /// Lists the saved contacts again. Not one that [remove] took off the
  /// list: they may have been read just before it was removed, and it would
  /// come back (granskningen 2026-12-27). Except [metAgain], the contact
  /// that has just been met and saved.
  Future<void> reload({String? metAgain}) async {
    for (final c in await ref.read(cryptoServiceProvider).olm.contacts()) {
      if (c.id == metAgain || !isRemoved(c.id)) _put(Contact.fromOlm(c));
    }
  }

  void _put(Contact contact) {
    _removed.remove(contact.id);
    state = [
      for (final c in state)
        if (c.id != contact.id) c,
      contact,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }
}

final contactsProvider = NotifierProvider<ContactsStore, List<Contact>>(
  ContactsStore.new,
);
