// F37 (0030): the check in the background as the app sets it up. The
// phone's part is a fake; the contacts, their mailboxes, the settings and
// the relay are the same as in the other tests. Needs the native library
// (tool/build_native_host.sh).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/background/background_check.dart';
import 'package:sha/features/background/background_platform.dart';
import 'package:sha/features/background/background_service.dart';
import 'package:sha/features/background/background_state.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/two_apps.dart';

final class FakePlatform implements BackgroundPlatform {
  bool allowed = true;
  BackgroundStatus now = BackgroundStatus.off;
  String? language;
  String? state;
  final List<String> calls = [];

  @override
  Future<BackgroundStatus> status() async => now;

  @override
  Future<void> enable(int minutes, String language, String state) async {
    calls.add('enable $minutes');
    this.language = language;
    this.state = state;
    now = BackgroundStatus(on: true, minutes: minutes);
  }

  bool failSave = false;

  @override
  Future<void> saveState(String state, String language) async {
    calls.add('save');
    if (failSave) throw StateError('the phone said no');
    if (now.on) this.language = language;
    if (now.on) this.state = state;
  }

  @override
  Future<void> disable() async {
    calls.add('disable');
    now = BackgroundStatus.off;
    state = null;
  }

  @override
  Future<bool> canNotify() async => allowed;

  @override
  Future<bool> askPermission() async {
    calls.add('ask');
    return allowed;
  }

  @override
  Future<void> clearNotice() async => calls.add('clear');
}

class Background {
  Background(this.app) {
    container = ProviderContainer(
      parent: app.container,
      overrides: [
        backgroundPlatformProvider.overrideWithValue(platform),
        backgroundServiceProvider.overrideWith(BackgroundService.new),
      ],
    );
    addTearDown(container.dispose);
  }

  final App app;
  final platform = FakePlatform();
  late final ProviderContainer container;

  BackgroundService get service => container.read(backgroundServiceProvider);

  BackgroundState get saved => BackgroundState.decode(platform.state)!;

  /// One check as Android would run it, on the saved state, against the
  /// same relay. What it hands back is saved as the phone would.
  Future<BackgroundOutcome> check() async {
    final r = await runBackgroundCheck(
      saved,
      now: DateTime.now,
      client: (_, _) => app.relay,
      sleep: (_) async {},
    );
    platform.state = r.state.encode();
    return r.outcome;
  }
}

/// The app's crypto answers in real time: waits until [done], at most a
/// few seconds.
Future<void> until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

void main() {
  test('turned on: the phone is asked for the permission, and gets the '
      'server and every contact\'s mailboxes for the days fetched now and 3 '
      'days ahead', () async {
    final (alice, bob) = await met();
    final bg = Background(bob);
    expect(await bg.service.enable(30, 'sv'), isNull);
    expect(bg.platform.calls, ['ask', 'enable 30']);
    expect(bg.platform.language, 'sv');
    final saved = bg.saved;
    expect(saved.server, bob.server);
    expect(saved.torPort, isNull);
    // Today's and the two before, and three ahead.
    expect(saved.boxes, hasLength(6));
    final today = await bob.messaging.inboxMailboxes(bob.peer);
    final now = DateTime.now();
    final open = {
      for (final b in saved.boxes)
        if (b.isOpenAt(now)) b.id,
    };
    expect(open, {for (final m in today) hex(m)});
    // And today's is the one Alice sends to.
    final out = await alice.messaging.outgoingMailbox(alice.peer);
    expect(open, contains(hex(out)));
    for (final b in saved.boxes) {
      expect(b.until.difference(b.from), const Duration(days: 3));
    }
  });

  test('the notice gets the new language when it is changed', () async {
    final (_, bob) = await met();
    final bg = Background(bob);
    expect(await bg.service.enable(30, 'sv'), isNull);
    await bg.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.copyWith(language: AppLanguage.en));
    await until(() => bg.platform.language == 'en');
    expect(bg.platform.language, 'en');
    await bg.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.copyWith(language: AppLanguage.sv));
    await until(() => bg.platform.language == 'sv');
    expect(bg.platform.language, 'sv');
  });

  test('contacts met with the meeting\'s key (0029) are there too', () async {
    final (alice, bob) = await twoOnAppClock();
    alice.now = bob.now = DateTime.now().toUtc();
    await meet(alice, bob);
    final bg = Background(bob);
    expect(await bg.service.enable(15, 'sv'), isNull);
    final now = bob.now;
    final open = {
      for (final b in bg.saved.boxes)
        if (b.isOpenAt(now)) b.id,
    };
    expect(open, {
      for (final m in await bob.messaging.meetingInbox(bob.peer))
        hex(m.mailbox),
    });
    expect(open, isNotEmpty);
    // Days ahead as well: more than the ones open now.
    expect(bg.saved.boxes.length, greaterThan(open.length));
  });

  test('no server, a time under 15 minutes, or no permission: not turned '
      'on', () async {
    final (_, bob) = await met();
    final bg = Background(bob);
    expect(await bg.service.enable(14, 'sv'), BackgroundProblem.unavailable);
    bg.platform.allowed = false;
    expect(await bg.service.enable(15, 'sv'), BackgroundProblem.noPermission);
    expect(bg.platform.state, isNull);
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(const TransportSettings());
    bg.platform.allowed = true;
    expect(await bg.service.enable(15, 'sv'), BackgroundProblem.noServer);
    expect(bg.platform.now.on, isFalse);
  });

  test('a blocked contact\'s mailboxes are never saved', () async {
    final relay = FakeRelay();
    final bob = await App(relay).start();
    final alice = await App(relay).start();
    final carl = await App(relay).start();
    await exchange(alice, bob);
    await exchange(carl, bob);
    final aliceId = bob.contacts.firstWhere((c) => c.name == 'Alice').id;
    final aliceBoxes = {
      for (final m in await bob.messaging.backgroundMailboxes(
        bob.contacts.firstWhere((c) => c.id == aliceId),
      ))
        hex(m.mailbox),
    };
    await bob.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.withBlocked(aliceId, true));
    final bg = Background(bob);
    expect(await bg.service.enable(15, 'en'), isNull);
    final saved = {for (final b in bg.saved.boxes) b.id};
    expect(saved, hasLength(6));
    expect(saved.intersection(aliceBoxes), isEmpty);
  });

  test('a contact blocked, or Tor chosen, while the check is on is written '
      'at once, without waiting', () async {
    final relay = FakeRelay();
    final bob = await App(relay).start();
    final alice = await App(relay).start();
    final carl = await App(relay).start();
    await exchange(alice, bob);
    await exchange(carl, bob);
    final bg = Background(bob);
    expect(await bg.service.enable(15, 'sv'), isNull);
    expect(bg.saved.boxes, hasLength(12));
    final aliceId = bob.contacts.firstWhere((c) => c.name == 'Alice').id;
    final settings = bob.container.read(transportSettingsProvider.notifier);
    await settings.change((s) => s.withBlocked(aliceId, true));
    await until(() => bg.saved.boxes.length == 6);
    expect(bg.saved.boxes, hasLength(6));
    expect(bg.saved.torPort, isNull);
    await settings.change((s) => s.copyWith(tor: true));
    await until(() => bg.saved.torPort != null);
    expect(bg.saved.torPort, isNotNull);
    // No server any more: the check goes off and the state goes.
    await settings.save(const TransportSettings());
    await until(() => !bg.platform.now.on);
    expect(bg.platform.now.on, isFalse);
    expect(bg.platform.state, isNull);
  });

  test('if a change cannot be written, the check is turned off rather '
      'than left with the old list', () async {
    final (_, bob) = await met();
    final bg = Background(bob);
    expect(await bg.service.enable(15, 'sv'), isNull);
    bg.platform.failSave = true;
    await bob.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.copyWith(tor: true));
    await until(() => !bg.platform.now.on);
    expect(bg.platform.calls.last, 'disable');
    expect(bg.platform.state, isNull);
  });

  test('with Tor chosen, Orbot\'s port is saved with the server', () async {
    final (_, bob) = await met();
    await bob.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.copyWith(tor: true, torPort: 9050));
    final bg = Background(bob);
    expect(await bg.service.enable(15, 'sv'), isNull);
    expect(bg.saved.torPort, 9050);
  });

  test('a message gives a notice from the check, and is still received '
      'when the app is opened: the background\'s marker is its own', () async {
    final (alice, bob) = await met();
    final bg = Background(bob);
    expect(await bg.service.enable(15, 'sv'), isNull);
    expect(await bg.check(), BackgroundOutcome.nothing);

    await alice.send('hej');
    expect(await bg.check(), BackgroundOutcome.somethingNew);
    // Seen once: no second notice for the same packet.
    expect(await bg.check(), BackgroundOutcome.nothing);
    final marked = bg.saved.boxes.where((b) => b.cursor != null);
    expect(marked, hasLength(1));

    // The app's own fetching has not moved: it gets the message.
    expect(await bob.transport.savedCursors(), isEmpty);
    await bob.fetchAll();
    expect(bob.texts, ['hej']);
  });

  test('what the app has received gives no notice: its markers are copied '
      'out when the app writes the state again', () async {
    final (alice, bob) = await met();
    final bg = Background(bob);
    expect(await bg.service.enable(15, 'sv'), isNull);
    await alice.send('hej');
    await bob.fetchAll();
    expect(bob.texts, ['hej']);
    await bg.service.sync();
    expect(bg.platform.calls.last, 'save');
    expect(await bg.check(), BackgroundOutcome.nothing);

    await alice.send('igen');
    expect(await bg.check(), BackgroundOutcome.somethingNew);
  });

  test('off: nothing is worked out or saved, and turning off takes the '
      'state away', () async {
    final (_, bob) = await met();
    final bg = Background(bob);
    await bg.service.sync();
    bg.service.syncSoon();
    expect(bg.platform.calls, isEmpty);
    expect(await bg.service.enable(15, 'sv'), isNull);
    await bg.service.disable();
    expect(bg.platform.state, isNull);
    await bg.service.sync();
    expect(bg.platform.calls.last, 'disable');
  });

  test('when the app opens the notice goes and the state is written with '
      'the days as they are; with the check off nothing happens', () async {
    final (_, bob) = await met();
    final bg = Background(bob);
    bg.service.opened();
    await pumpEventQueue();
    expect(bg.platform.calls, isEmpty);
    expect(await bg.service.enable(15, 'sv'), isNull);
    bg.platform.calls.clear();
    bg.service.opened();
    await pumpEventQueue(times: 50);
    expect(bg.platform.calls, ['clear', 'save']);
  });
}
