// NFC at the meeting (F31, 0026): the rules the owner set, checked in the
// source, since two phones touching cannot be tried in CI.
//
// - The card service answers only on an unlocked phone
//   (requireDeviceUnlock, which is in the service's XML file and not in the
//   merged manifest that check-manifest.py reads).
// - It is disabled until the meeting page turns NFC on.
// - The AID is the one the Dart frame selects.
// - NFC is off after 60 seconds, and when the app leaves the front.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/qr/nfc_meeting.dart';
import 'package:sha/features/qr/nfc_protocol.dart';

const _xml = 'android/app/src/main/res/xml/nfc_card_service.xml';
const _manifest = 'android/app/src/main/AndroidManifest.xml';
const _channel = 'android/app/src/main/kotlin/se/sha/sha/nfc/NfcChannel.kt';
const _service = 'android/app/src/main/kotlin/se/sha/sha/nfc/NfcCardService.kt';
const _activity = 'android/app/src/main/kotlin/se/sha/sha/MainActivity.kt';

String _read(String path) => File(path).readAsStringSync();

/// The text without XML comments, so that a comment cannot satisfy a check.
String _noXmlComments(String text) =>
    text.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

/// The text without Kotlin comments.
String _noKotlinComments(String text) => text
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .replaceAll(RegExp(r'//[^\n]*'), '');

void main() {
  test('the card answers only on an unlocked phone, in category "other"', () {
    final xml = _noXmlComments(_read(_xml));
    expect(xml, contains('android:requireDeviceUnlock="true"'));
    expect(xml, isNot(contains('requireDeviceScreenOn="false"')));
    expect(xml, contains('android:category="other"'));
    expect(xml, isNot(contains('payment')));
  });

  test('the AID in the XML file is the one the frame selects', () {
    final xml = _noXmlComments(_read(_xml));
    final aids = RegExp(r'<aid-filter android:name="([0-9A-F]+)"')
        .allMatches(xml)
        .map((m) => m.group(1))
        .toList();
    final hex = NfcFrame.aid
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join();
    expect(aids, [hex]);
  });

  test('the service is disabled in the manifest and guarded', () {
    final manifest = _noXmlComments(_read(_manifest));
    final service = RegExp(
      r'<service\s[^>]*se\.sha\.sha\.nfc\.NfcCardService[^>]*>',
    ).firstMatch(manifest)?.group(0);
    expect(service, isNotNull);
    expect(service, contains('android:enabled="false"'));
    expect(service, contains('android.permission.BIND_NFC_SERVICE'));
  });

  test('NFC is off after the same 60 seconds as in the app', () {
    final channel = _noKotlinComments(_read(_channel));
    final ms = RegExp(r'TIMEOUT_MS = ([0-9_]+)L').firstMatch(channel);
    expect(ms, isNotNull);
    expect(
      int.parse(ms!.group(1)!.replaceAll('_', '')),
      nfcTimeout.inMilliseconds,
    );
    expect(nfcTimeout, const Duration(seconds: 60));
    expect(channel, contains('main.postDelayed(timeout, TIMEOUT_MS)'));
  });

  test(
    'NFC is turned off when the app leaves the front and when it starts',
    () {
      final activity = _noKotlinComments(_read(_activity));
      final onPause = RegExp(
        r'override fun onPause\(\) \{(.*?)\n    \}',
        dotAll: true,
      ).firstMatch(activity)?.group(1);
      expect(onPause, contains('nfc?.onPause()'));
      expect(
        activity,
        contains('NfcChannel.disableService(applicationContext)'),
      );
      final channel = _noKotlinComments(_read(_channel));
      expect(channel, contains('fun onPause() = stop("background")'));
    },
  );

  test('the card service answers "not here" with no meeting open', () {
    final service = _noKotlinComments(_read(_service));
    expect(service, contains('val meeting = NfcChannel.active'));
    expect(service, contains('return NOT_ACTIVE'));
    expect(NfcFrame.notActive, [0x6A, 0x82]);
  });

  test('a spent code is never sent again by the Kotlin side (0026)', () {
    final channel = _noKotlinComments(_read(_channel));
    // As a reader: from EXCHANGE on, and nothing is sent with no commands.
    expect(channel, contains('if (sent >= 2) commands = emptyList()'));
    expect(channel, contains('if (list.isEmpty()) return'));
    expect(
      channel.indexOf('if (sent >= 2) commands = emptyList()'),
      lessThan(channel.indexOf('iso.transceive(command)')),
    );
    // As a card: when the app says its code has gone out.
    expect(
      channel,
      contains('if (answer?.get("spent") == true) commands = emptyList()'),
    );
  });

  test('as a card, NFC is off after the answer to DONE has gone out', () {
    final channel = _noKotlinComments(_read(_channel));
    final send = channel.indexOf('service.sendResponseApdu(answer?.get');
    final stop = channel.indexOf('if (answer?.get("done") == true) stop(null)');
    expect(send, greaterThan(0));
    expect(stop, greaterThan(send));
  });

  test('a service left on answers "not here" and turns itself off', () {
    final service = _noKotlinComments(_read(_service));
    expect(service, contains('NfcChannel.disableService(applicationContext)'));
  });

  test('only bytes in the Kotlin side: no cryptography there', () {
    for (final path in [_channel, _service]) {
      final code = _noKotlinComments(_read(path));
      for (final word in [
        'javax.crypto',
        'MessageDigest',
        'SecureRandom',
        'KeyStore',
        'Cipher',
      ]) {
        expect(code, isNot(contains(word)), reason: '$path: $word');
      }
    }
  });
}
