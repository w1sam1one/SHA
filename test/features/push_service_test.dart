// F35 (0024): notifications when the app is closed. The phone's part and
// the relay are fakes; the contacts, their mailboxes and the settings are
// the app's own. Needs the native library (tool/build_native_host.sh).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/push/push_platform.dart';
import 'package:sha/features/push/push_service.dart';
import 'package:sha/features/transport/relay_client.dart';
import 'package:sha/features/transport/transport.dart';

import '../support/two_apps.dart';

const endpoint = 'https://push.example/upAbCdEf012345?up=1';

final class FakePushPlatform implements PushPlatform {
  List<String> apps = [PushService.ntfy];
  bool allowed = true;
  bool answers = true;
  String? failWith;
  PushStatus now = PushStatus.off;
  final List<String> calls = [];
  String? language;

  @override
  Future<List<String>> distributors() async => apps;

  @override
  Future<PushStatus> status() async => now;

  @override
  Future<void> register(String distributor, String language) async {
    calls.add('register $distributor');
    this.language = language;
    now = PushStatus(
      on: failWith == null,
      distributor: distributor,
      endpoint: answers && failWith == null ? endpoint : null,
      failed: failWith,
    );
  }

  @override
  Future<void> unregister() async {
    calls.add('unregister');
    now = PushStatus.off;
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

final class FakePushRelay implements PushRelay {
  final List<(String, List<PushBox>)> registered = [];
  final List<String> unregistered = [];
  RelayException? fail;

  @override
  Future<int> registerPush(String endpoint, List<PushBox> boxes) async {
    final e = fail;
    if (e != null) throw e;
    registered.add((endpoint, boxes));
    return 0;
  }

  @override
  Future<void> unregisterPush(String endpoint) async {
    final e = fail;
    if (e != null) throw e;
    unregistered.add(endpoint);
  }
}

class Push {
  Push(this.app) {
    container = ProviderContainer(
      parent: app.container,
      overrides: [
        pushPlatformProvider.overrideWithValue(platform),
        pushRelayFactoryProvider.overrideWithValue((server, torPort) {
          servers.add((server, torPort));
          return relay;
        }),
        pushClockProvider.overrideWithValue(() => app.now),
        pushEndpointWaitProvider.overrideWithValue(Duration.zero),
        pushServiceProvider.overrideWith(PushService.new),
      ],
    );
    addTearDown(container.dispose);
  }

  final App app;
  final platform = FakePushPlatform();
  final relay = FakePushRelay();
  final List<(Uri, int?)> servers = [];
  late final ProviderContainer container;

  PushService get service => container.read(pushServiceProvider);

  /// Every mailbox sent to the relay, as hex.
  Set<String> get sent => {
    for (final (_, boxes) in relay.registered)
      for (final b in boxes) hex(b.mailbox),
  };
}

void main() {
  test('turned on: ntfy is asked, and the relay gets every contact\'s '
      'mailboxes for today and 3 days ahead, with the push address', () async {
    final (alice, bob) = await met();
    final push = Push(bob);
    expect(await push.service.enable('sv'), isNull);
    expect(push.platform.calls, ['ask', 'register ${PushService.ntfy}']);
    expect(push.platform.language, 'sv');
    expect(push.servers.single, (bob.server, null));
    final (sentTo, boxes) = push.relay.registered.single;
    expect(sentTo, endpoint);
    final alice0 = bob.contacts.single;
    expect([for (final b in boxes) b.days], [0, 1, 2, 3]);
    // Today's is the one the app fetches today.
    final today = await bob.messaging.inboxMailboxes(alice0);
    expect(hex(boxes.first.mailbox), hex(today.first));
    // And they are the mailboxes Alice sends to on those days.
    final out = await alice.messaging.outgoingMailbox(alice.contacts.single);
    expect(hex(boxes.first.mailbox), hex(out));
    expect({for (final b in boxes) hex(b.mailbox)}, hasLength(4));
  });

  test('a blocked contact\'s mailboxes are never sent', () async {
    final relay = FakeRelay();
    final bob = await App(relay).start();
    final alice = await App(relay).start();
    final carl = await App(relay).start();
    await exchange(alice, bob);
    await exchange(carl, bob);
    final aliceId = bob.contacts.firstWhere((c) => c.name == 'Alice').id;
    await bob.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.withBlocked(aliceId, true));
    final push = Push(bob);
    expect(await push.service.enable('en'), isNull);
    final aliceBoxes = await bob.messaging.pushMailboxes(
      bob.contacts.firstWhere((c) => c.id == aliceId),
    );
    final carlBoxes = await bob.messaging.pushMailboxes(
      bob.contacts.firstWhere((c) => c.id != aliceId),
    );
    expect(push.sent, {for (final b in carlBoxes) hex(b.mailbox)});
    expect(
      push.sent.intersection({for (final b in aliceBoxes) hex(b.mailbox)}),
      isEmpty,
    );
  });

  test('the mailboxes of a meeting (0029): each day\'s is the one the app '
      'fetches as today\'s on that day', () async {
    final (a, b) = await twoOnAppClock();
    await meet(a, b);
    final contact = b.contacts.single;
    final boxes = await b.messaging.pushMailboxes(contact);
    expect(boxes.where((x) => x.days > 3), isEmpty);
    for (var days = 0; days <= 3; days++) {
      final mine = {
        for (final x in boxes.where((x) => x.days == days)) hex(x.mailbox),
      };
      final fetched = await b.crypto.olm.meetingMailboxes(
        contact.olm!.identityKey,
        now: b.now.add(Duration(days: days)),
      );
      expect(mine, {
        for (final m in fetched.where((m) => m.age == 0)) hex(m.mailbox),
      }, reason: 'day $days');
      expect(mine, isNotEmpty);
    }
  });

  test('with Tor chosen the registration goes through Orbot', () async {
    final (_, bob) = await met();
    await bob.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.copyWith(tor: true, torPort: 9050));
    final push = Push(bob);
    expect(await push.service.enable('sv'), isNull);
    expect(push.servers.single, (bob.server, 9050));
  });

  test('each problem leaves notifications off', () async {
    final (_, bob) = await met();

    var push = Push(bob)..platform.apps = [];
    expect(await push.service.enable('sv'), PushProblem.noDistributor);
    expect(push.platform.calls, isEmpty);

    push = Push(bob)..platform.allowed = false;
    expect(await push.service.enable('sv'), PushProblem.noPermission);
    expect(push.platform.calls, ['ask']);

    push = Push(bob)..platform.answers = false;
    expect(await push.service.enable('sv'), PushProblem.noEndpoint);
    expect(push.platform.now.on, isFalse);

    push = Push(bob)..platform.failWith = 'ACTION_REQUIRED';
    expect(await push.service.enable('sv'), PushProblem.noEndpoint);

    for (final (fail, problem) in [
      (const RelayPushWrongServer(), PushProblem.wrongServer),
      (const RelayPushOff(), PushProblem.serverOff),
      (const RelayUnavailable(), PushProblem.unavailable),
    ]) {
      push = Push(bob)..relay.fail = fail;
      expect(await push.service.enable('sv'), problem);
      expect(push.platform.calls.last, 'unregister', reason: '$problem');
      expect(push.platform.now.on, isFalse);
    }
  });

  test('without a server nothing is asked', () async {
    final app = App(FakeRelay());
    app.identity = await app.crypto.createIdentity();
    final push = Push(app);
    expect(await push.service.enable('sv'), PushProblem.noServer);
    expect(push.platform.calls, isEmpty);
  });

  test('the app opening registers again, not more often than every 30 '
      'minutes, and takes the notice away', () async {
    final (_, bob) = await met();
    final push = Push(bob);
    await push.service.refresh();
    expect(push.relay.registered, isEmpty, reason: 'off: nothing is sent');
    expect(await push.service.enable('sv'), isNull);
    bob.now = bob.now.add(const Duration(minutes: 10));
    await push.service.refresh();
    expect(push.relay.registered, hasLength(1));
    bob.now = bob.now.add(PushService.refreshEvery);
    await push.service.refresh();
    expect(push.relay.registered, hasLength(2));
    // The notice goes away, and ntfy is asked again with the same token,
    // so a lost address comes back (AND_3).
    final calls = push.platform.calls;
    expect(calls.sublist(calls.length - 2), [
      'clear',
      'register io.heckel.ntfy',
    ]);
    await push.service.refresh(force: true);
    expect(push.relay.registered, hasLength(3));
  });

  test('a new contact or a blocking is sent at once, not at the next '
      'opening', () async {
    final relay = FakeRelay();
    final bob = await App(relay).start();
    final alice = await App(relay).start();
    await exchange(alice, bob);
    final push = Push(bob);
    expect(await push.service.enable('sv'), isNull);
    expect(push.relay.registered, hasLength(1));

    final before = {for (final c in bob.contacts) c.id};
    final carl = await App(relay).start();
    await exchange(carl, bob);
    await pumpEventQueue();
    expect(push.relay.registered, hasLength(2), reason: 'a new contact');
    final carlId = bob.contacts.firstWhere((c) => !before.contains(c.id)).id;
    final carlBoxes = await bob.messaging.pushMailboxes(
      bob.contacts.firstWhere((c) => c.id == carlId),
    );
    final last = {
      for (final b in push.relay.registered.last.$2) hex(b.mailbox),
    };
    expect(
      last.containsAll({for (final b in carlBoxes) hex(b.mailbox)}),
      isTrue,
    );

    await bob.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.withBlocked(carlId, true));
    await pumpEventQueue();
    expect(push.relay.registered, hasLength(3), reason: 'a blocking');
    final after = {
      for (final b in push.relay.registered.last.$2) hex(b.mailbox),
    };
    expect(
      after.intersection({for (final b in carlBoxes) hex(b.mailbox)}),
      isEmpty,
    );
  });

  test('turned off: ntfy and the relay are told', () async {
    final (_, bob) = await met();
    final push = Push(bob);
    expect(await push.service.enable('sv'), isNull);
    await push.service.disable();
    expect(push.relay.unregistered, [endpoint]);
    expect(push.platform.calls.last, 'unregister');
    expect(push.platform.now.on, isFalse);
    // The relay not answering does not keep them on.
    expect(await push.service.enable('sv'), isNull);
    push.relay.fail = const RelayUnavailable();
    await push.service.disable();
    expect(push.platform.now.on, isFalse);
  });
}
