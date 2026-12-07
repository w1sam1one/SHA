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

/// A code from the meeting, scanned (QR) or exchanged over NFC (0026): read
/// and checked the same way, and the same sheet with the check code before
/// anything is saved. Returns the new contact, or null if the code was
/// refused, the sheet was cancelled or the screen is gone. What went wrong
/// is told through [showError].
Future<Contact?> addMetContact(
  BuildContext context,
  WidgetRef ref,
  String raw, {
  required void Function(String message) showError,
}) async {
  // Read before the first wait: the screen may be gone after it.
  final t = AppTexts.of(context);
  final crypto = ref.read(cryptoServiceProvider);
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
  return contact;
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
