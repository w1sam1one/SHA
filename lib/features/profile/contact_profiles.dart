import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../crypto/crypto.dart';
import '../contacts/contacts_store.dart';
import 'profile.dart';

/// What each contact has sent about itself (0015), by `Contact.id`. Read
/// from the vault entries the Olm layer keeps them in (item 6), and shown
/// only in the contact view: the name the user gave is the one used
/// everywhere else (item 8).
class ContactProfiles extends Notifier<Map<String, Profile>> {
  Future<void>? _ready;

  /// Completes when the kept profiles have been read. If the read failed
  /// (for example on a locked phone), the next call tries again.
  Future<void> get ready => _ready ??= Future(_load).catchError((Object e) {
    _ready = null;
    throw e;
  });

  @override
  Map<String, Profile> build() {
    ready.ignore();
    return const {};
  }

  Future<void> _load() async {
    if (!ref.mounted) return;
    final crypto = ref.read(cryptoServiceProvider);
    final read = <String, Profile>{};
    for (final kept in await crypto.olm.contactProfiles()) {
      final profile = Profile.decode(kept.profile);
      if (profile == null) continue;
      read[await _idOf(crypto, kept.peer)] = profile;
    }
    if (!ref.mounted) return;
    // Not a contact removed while this was read (F17).
    final contacts = ref.read(contactsProvider.notifier);
    read.removeWhere((id, _) => contacts.isRemoved(id));
    if (read.isEmpty) return;
    // What came while this was read is newer than what was kept before.
    state = {...read, ...state};
  }

  /// Keeps [profile] from the contact with the Olm identity key [peer], if
  /// its number is higher than the one kept. Saved before it is shown.
  Future<void> keep(List<int> peer, Profile profile) async {
    final crypto = ref.read(cryptoServiceProvider);
    final kept = await crypto.olm.keepContactProfile(
      peer,
      serial: profile.serial,
      profile: profile.encode(),
    );
    if (!kept || !ref.mounted) return;
    final id = await _idOf(crypto, peer);
    if (!ref.mounted || ref.read(contactsProvider.notifier).isRemoved(id)) {
      return;
    }
    state = {...state, id: profile};
  }

  /// Forgets what the contact with [contactId] said about itself, when
  /// the contact is removed (F17). The Olm layer removes the kept entry.
  void forget(String contactId) {
    if (!state.containsKey(contactId)) return;
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (key != contactId) key: value,
    };
  }

  static Future<String> _idOf(CryptoService crypto, List<int> peer) async => [
    for (final b in await crypto.sha256(peer))
      b.toRadixString(16).padLeft(2, '0'),
  ].join();
}

final contactProfilesProvider =
    NotifierProvider<ContactProfiles, Map<String, Profile>>(
      ContactProfiles.new,
    );
