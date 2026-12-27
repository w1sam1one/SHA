import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../crypto/crypto.dart';
import '../../l10n/app_texts.dart';
import '../contacts/contacts_store.dart';
import '../onboarding/identity_controller.dart';
import '../transport/transport.dart';
import 'add_contact_sheet.dart';
import 'contact_code.dart';

/// Whether the old code without a secret (`shaid:2`) is read: only in the
/// debug build (0029, "Debug-bygget"). A contact added so has no outer
/// lock.
final oldCodesProvider = Provider<bool>((ref) => kDebugMode);

/// The contact from a meeting, and whether it is new or one that was
/// already saved and is met again.
typedef MetContact = ({Contact contact, bool isNew});

/// A code from the meeting, scanned (QR) or exchanged over NFC (0026): read
/// and checked the same way, and the same sheet with the check code before
/// anything is saved. Returns the contact, or null if the code was
/// refused, the sheet was cancelled or the screen is gone. What went wrong
/// is told through [showError]. [sentText] is the code this phone sent in
/// the same NFC exchange (0029, rule 5).
Future<MetContact?> addMetContact(
  BuildContext context,
  WidgetRef ref,
  String raw, {
  required void Function(String message) showError,
  String? sentText,
}) async {
  // Read before the first wait: the screen may be gone after it.
  final t = AppTexts.of(context);
  final crypto = ref.read(cryptoServiceProvider);
  if (raw.trim().startsWith(ContactCode.meetingPrefix)) {
    return _addMeeting(context, ref, raw, showError, sentText);
  }
  // The old code without a secret is read only in the debug build.
  final old = ref.read(oldCodesProvider);
  if (!old && raw.trim().startsWith('${ContactCode.scheme}:2:')) {
    showError(t.contactCodeProblem(ContactCodeProblem.olderVersion));
    return null;
  }
  final ScannedCode scanned;
  try {
    scanned = ContactCode.parse(raw);
  } on ContactCodeException catch (e) {
    showError(t.contactCodeProblem(e.problem));
    return null;
  }
  final Uint8List ownOlmKey;
  final Contact? existing;
  try {
    ownOlmKey = await crypto.olm.ensureAccount();
    if (_sameKey(scanned.bundle.identityKey, ownOlmKey) ||
        scanned.addressingKey == ref.read(ownIdentityProvider)) {
      showError(t.scanOwnCode);
      return null;
    }
    existing = await ref
        .read(contactsProvider.notifier)
        .byIdWhenReady(_hex(await crypto.sha256(scanned.bundle.identityKey)));
    if (existing != null) {
      // The addressing key must be the saved one, as in addContact:
      // otherwise the code is not this contact's.
      if (existing.identity != scanned.addressingKey) {
        showError(t.scanMismatch(existing.name));
        return null;
      }
      // A new scan starts a new session, which is sent on at once
      // (0006 (b)). The same QR display gives none (0004 §2).
      await crypto.olm.startSession(scanned.bundle);
      showError(t.scanAlreadyContact(existing.name));
      return null;
    }
    // Another contact's addressing key gives that contact's mailboxes: the
    // Olm layer refuses it too, but the user is told who has it
    // (kodgranskningen 2026-12-07, fynd 1).
    for (final other in ref.read(contactsProvider)) {
      if (other.identity == scanned.addressingKey) {
        showError(t.scanAddressTaken(other.name));
        return null;
      }
    }
    // Derive once to reject invalid (e.g. low-order) addressing keys
    // before the user is asked to trust them; destroyed straight away.
    crypto.forget(await crypto.conversationKeys(scanned.addressingKey));
  } on CryptoException catch (e) {
    showError(
      e.kind == CryptoErrorKind.invalidInput
          ? t.scanInvalidKey
          : t.describeError(e),
    );
    return null;
  } catch (e) {
    // Anything else, e.g. a saved contact that cannot be read: the user
    // is told, not left with nothing (review of #85).
    showError(t.describeError(e));
    return null;
  }
  final code = await crypto.olm.verificationCode(scanned.bundle.identityKey);
  if (!context.mounted) return null;
  final accepted = await showAddContactSheet(
    context,
    peer: scanned.addressingKey,
    verificationCode: code,
    incognitoKeyboard: ref.read(incognitoKeyboardProvider),
    server: ref.read(transportSettingsProvider).value?.server,
  );
  if (accepted == null || !context.mounted) return null;
  final Contact contact;
  try {
    contact = await ref
        .read(contactsProvider.notifier)
        .addScanned(
          bundle: scanned.bundle,
          addressingKey: scanned.addressingKey,
          name: accepted.name,
          metAt: accepted.verifiedAt,
        );
  } on CryptoException catch (e) {
    showError(t.describeError(e));
    return null;
  }
  return (contact: contact, isNew: true);
}

/// A meeting with `shaid:3` (0029): the code is paired with one of the
/// phone's own, the check code over both whole codes is shown, and the
/// contact and the meeting's key are saved when it is accepted. Whenever it
/// is not accepted, the pairing is dropped. OGRANSKAT (0029).
Future<MetContact?> _addMeeting(
  BuildContext context,
  WidgetRef ref,
  String raw,
  void Function(String message) showError,
  String? sentText,
) async {
  final t = AppTexts.of(context);
  final crypto = ref.read(cryptoServiceProvider);
  final contacts = ref.read(contactsProvider.notifier);
  final incognito = ref.read(incognitoKeyboardProvider);
  final OlmPendingMeeting pending;
  try {
    await crypto.olm.ensureAccount();
    pending = await crypto.olm.scanMeetingCode(raw, sentText: sentText);
  } on OlmMeetingException catch (e) {
    showError(switch (e.problem) {
      OlmMeetingProblem.damaged => t.contactCodeProblem(
        ContactCodeProblem.damaged,
      ),
      OlmMeetingProblem.ownCode => t.scanOwnCode,
      OlmMeetingProblem.notThisMeeting => t.scanNotThisMeeting,
    });
    return null;
  } catch (e) {
    showError(t.describeError(e));
    return null;
  }
  var accepted = false;
  String? met;
  try {
    final id = _hex(await crypto.sha256(pending.identityKey));
    final existing = await contacts.byIdWhenReady(id);
    if (!context.mounted) return null;
    final answer = await showAddContactSheet(
      context,
      peer: PublicIdentity(pending.identityKey),
      verificationCode: pending.verificationCode,
      incognitoKeyboard: incognito,
      knownName: existing?.name,
      askToScan: !pending.peerHasOurCode,
      showFingerprint: false,
      server: ref.read(transportSettingsProvider).value?.server,
    );
    if (answer == null) return null;
    met = id;
    await crypto.olm.acceptMeeting(
      pending,
      name: existing == null ? answer.name : null,
      metAt: answer.verifiedAt,
    );
    accepted = true;
    await contacts.reload(metAgain: id);
    final contact = contacts.byId(id);
    if (contact == null) return null;
    return (contact: contact, isNew: existing == null);
  } on OlmMeetingException catch (e) {
    showError(
      e.problem == OlmMeetingProblem.notThisMeeting
          ? t.scanNotThisMeeting
          : t.describeError(e),
    );
    return null;
  } catch (e) {
    // The call may have saved although it threw: what is saved is listed.
    try {
      await contacts.reload(metAgain: met);
    } catch (_) {}
    showError(t.describeError(e));
    return null;
  } finally {
    // Closed without a yes: nothing of the pairing is kept (0029).
    if (!accepted) {
      try {
        await crypto.olm.cancelMeeting(pending);
      } catch (_) {}
    }
  }
}

bool _sameKey(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
