// F17: every text field in the app says whether the keyboard may learn from
// what is typed (`enableIMEPersonalizedLearning`), so a new field cannot
// forget it and learn by default. The chat, the contact's name and the
// search follow the setting (on from the start); the others never learn.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/features/contacts/contacts_screen.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/in_memory_vault.dart';

/// Settings that are read after [read] completes, or fail with [error].
final class _Settings extends TransportSettingsStore {
  _Settings({this.settings = const TransportSettings(), this.read, this.error});

  final TransportSettings settings;
  final Completer<void>? read;
  final Object? error;

  @override
  Future<TransportSettings> build() async {
    await read?.future;
    final e = error;
    if (e != null) throw e;
    return settings;
  }
}

Future<bool> _searchLearns(WidgetTester tester, _Settings settings) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        keyVaultProvider.overrideWithValue(InMemoryVault()),
        transportSettingsProvider.overrideWith(() => settings),
      ],
      retry: (count, error) => null,
      child: const MaterialApp(home: ContactsScreen()),
    ),
  );
  await tester.pump();
  return tester
      .widget<TextField>(find.byType(TextField))
      .enableIMEPersonalizedLearning;
}

/// The arguments of each `TextField(` call in [source], to its closing
/// parenthesis.
List<String> textFieldCalls(String source) {
  final calls = <String>[];
  for (final m in RegExp(r'\bTextField\(').allMatches(source)) {
    var depth = 0;
    for (var i = m.end - 1; i < source.length; i++) {
      final c = source[i];
      if (c == '(') depth++;
      if (c == ')' && --depth == 0) {
        calls.add(source.substring(m.end, i));
        break;
      }
    }
  }
  return calls;
}

void main() {
  test('every TextField in lib/ sets enableIMEPersonalizedLearning', () {
    var count = 0;
    final missing = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      for (final call in textFieldCalls(file.readAsStringSync())) {
        count++;
        if (!call.contains('enableIMEPersonalizedLearning:')) {
          missing.add(file.path);
        }
      }
    }
    expect(count, greaterThanOrEqualTo(5), reason: 'the scan finds the fields');
    expect(missing, isEmpty);
  });

  test('the fields where people write text follow the setting', () {
    final contacts = textFieldCalls(
      File('lib/features/contacts/contacts_screen.dart').readAsStringSync(),
    );
    expect(contacts.single, contains('incognitoKeyboardProvider'));
    // The chat reads the setting in its build and hands it to the page that
    // is built under the chat's theme (F18).
    final chat = File('lib/features/chat/chat_screen.dart').readAsStringSync();
    expect(
      textFieldCalls(chat).single,
      contains('enableIMEPersonalizedLearning: !incognito'),
    );
    expect(
      chat,
      contains('final incognito = ref.watch(incognitoKeyboardProvider);'),
    );
    final sheet = textFieldCalls(
      File('lib/features/qr/add_contact_sheet.dart').readAsStringSync(),
    );
    expect(
      sheet.single,
      contains('enableIMEPersonalizedLearning: !widget.incognitoKeyboard'),
    );
    expect(
      File('lib/features/qr/scan_screen.dart').readAsStringSync(),
      contains('incognitoKeyboard: ref.read(incognitoKeyboardProvider)'),
    );
  });

  test('the scan finds a field without the setting (the test can fail)', () {
    const source = '''
      TextField(controller: c, decoration: InputDecoration(hintText: f(x)));
      TextField(enableIMEPersonalizedLearning: false);
    ''';
    final calls = textFieldCalls(source);
    expect(calls, hasLength(2));
    expect(calls.first.contains('enableIMEPersonalizedLearning:'), isFalse);
    expect(calls.last.contains('enableIMEPersonalizedLearning:'), isTrue);
  });

  testWidgets('the search is incognito while the settings are read, when '
      'they cannot be read, and by default; it learns only when the user '
      'turns it off (review of #87)', (tester) async {
    final read = Completer<void>();
    expect(await _searchLearns(tester, _Settings(read: read)), isFalse);
    read.complete();
    await tester.pumpWidget(const SizedBox());
    expect(
      await _searchLearns(tester, _Settings(error: StateError('trasigt'))),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
    expect(await _searchLearns(tester, _Settings()), isFalse);
    await tester.pumpWidget(const SizedBox());
    expect(
      await _searchLearns(
        tester,
        _Settings(settings: const TransportSettings(incognitoKeyboard: false)),
      ),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
}
