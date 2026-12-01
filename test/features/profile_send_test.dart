// F24a in docs/ROADMAP.md, 0015 (C2) and the owner's answer 6: the user's
// own profile goes to each contact at a random time of its own within an
// hour, only while the app is open, and to a new contact after the
// meeting. Needs the native library (tool/build_native_host.sh).
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/profile/contact_profiles.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/transport/relay_client.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/test_jpeg.dart';
import '../support/two_apps.dart';

extension on App {
  TransportSettings get settings =>
      container.read(transportSettingsProvider).value!;

  Future<void> save(TransportSettings Function(TransportSettings) change) =>
      container.read(transportSettingsProvider.notifier).save(change(settings));

  Future<void> setName(String name) async {
    await save((s) => s.withProfileName(name, now));
    await pumpEventQueue();
  }

  List<FakeTimer> get profileTimers => [
    for (final t in transport.profileTimers)
      if (t.isActive) t as FakeTimer,
  ];

  Future<void> open() async {
    transport.resume();
    await pumpEventQueue();
  }

  /// Fires every profile timer, as if the hour had passed with the app
  /// open, and lets the sending finish.
  Future<void> passTheHour() async {
    while (profileTimers.isNotEmpty) {
      profileTimers.first.fire();
      await pumpEventQueue();
    }
    await transport.sendPending();
  }

  String? nameOf(App other) {
    final profiles = container.read(contactProfilesProvider);
    for (final c in contacts) {
      if (c.identity.hash.hex == other.identity.hash.hex) {
        return profiles[c.id]?.name;
      }
    }
    return null;
  }
}

/// Alice has met [count] people.
Future<(App, List<App>)> metMany(int count) async {
  final relay = FakeRelay();
  final alice = await App(relay).start();
  final others = <App>[];
  for (var i = 0; i < count; i++) {
    final other = await App(relay).start();
    await exchange(alice, other);
    others.add(other);
  }
  return (alice, others);
}

void main() {
  test('without a profile nothing is planned and nothing is sent', () async {
    final (alice, _) = await met();
    await alice.open();
    expect(alice.profileTimers, isEmpty);
    expect(alice.relay.dropped, isEmpty);
    expect(alice.settings.profile, isNull);
  });

  test('a new name goes to every contact, each at its own second within '
      'the hour, and never at once', () async {
    final (alice, others) = await metMany(6);
    await alice.open();
    await alice.setName('Sara');
    expect(alice.relay.dropped, isEmpty, reason: 'nothing at once');
    final times = [for (final t in alice.profileTimers) t.after];
    expect(times, hasLength(6));
    expect(times.toSet(), hasLength(6), reason: 'never two in one second');
    for (final t in times) {
      expect(t.inMicroseconds % Duration.microsecondsPerSecond, 0);
      expect(t, greaterThan(Duration.zero));
      expect(t, lessThanOrEqualTo(Transport.profileWindow));
    }

    await alice.passTheHour();
    expect(alice.relay.dropped, hasLength(6));
    expect(alice.settings.profileSentTo, hasLength(6));
    for (final other in others) {
      await other.fetchAll();
      expect(other.nameOf(alice), 'Sara');
      expect(other.messages, isEmpty);
    }
    // Once each: nothing more is planned, now or when the app opens again.
    expect(alice.profileTimers, isEmpty);
    alice.transport.pause();
    await alice.open();
    expect(alice.profileTimers, isEmpty);
    await alice.restart();
    await alice.open();
    expect(alice.profileTimers, isEmpty);
    expect(alice.relay.dropped, hasLength(6));
  });

  test('one profile at a time: each timer sends to one contact', () async {
    final (alice, _) = await metMany(3);
    await alice.open();
    await alice.setName('Sara');
    alice.profileTimers.first.fire();
    await pumpEventQueue();
    await alice.transport.sendPending();
    expect(alice.relay.dropped, hasLength(1));
    expect(alice.settings.profileSentTo, hasLength(1));
    expect(alice.profileTimers, hasLength(2));
  });

  test('noting that a contact has the profile does not start a new round '
      'of fetches', () async {
    final (alice, _) = await metMany(2);
    await alice.open();
    await alice.setName('Sara');
    final round = [
      for (final t in alice.timers)
        if (t.isActive && !alice.profileTimers.contains(t)) t,
    ];
    expect(round, isNotEmpty);
    alice.profileTimers.first.fire();
    await pumpEventQueue();
    expect(alice.settings.profileSentTo, hasLength(1));
    expect(round.every((t) => t.isActive), isTrue);
  });

  test('the times stay when the plan is made again, and a pause only stops '
      'the timers', () async {
    final (alice, _) = await metMany(4);
    await alice.open();
    await alice.setName('Sara');
    final first = [for (final t in alice.profileTimers) t.after]..sort();

    // Another setting is saved: the same times.
    await alice.save((s) => s.copyWith(theme: ThemeChoice.dark));
    await pumpEventQueue();
    expect([for (final t in alice.profileTimers) t.after]..sort(), first);

    // Ten minutes in the background: the same moments, ten minutes nearer.
    alice.transport.pause();
    expect(alice.profileTimers, isEmpty);
    expect(alice.relay.dropped, isEmpty);
    alice.now = alice.now.add(const Duration(minutes: 10));
    await alice.open();
    final later = [for (final t in alice.profileTimers) t.after];
    expect(later, hasLength(4));
    var late = 0;
    for (final t in first) {
      final left = t - const Duration(minutes: 10);
      if (left > Duration.zero) {
        expect(later.remove(left), isTrue, reason: '$left');
      } else {
        late++;
      }
    }
    // What was due during the ten minutes is sent within the next one.
    expect(later, hasLength(late));
    for (final t in later) {
      expect(t, lessThanOrEqualTo(Transport.profileCatchUp));
    }
  });

  test('what was due while the app was closed is sent when it opens, '
      'spread over a minute and never two in one second', () async {
    final (alice, others) = await metMany(8);
    await alice.open();
    await alice.setName('Sara');
    alice.transport.pause();
    alice.now = alice.now.add(const Duration(hours: 3));
    await alice.restart();
    await alice.open();
    final times = [for (final t in alice.profileTimers) t.after];
    expect(times, hasLength(8));
    expect(times.toSet(), hasLength(8));
    for (final t in times) {
      expect(t, greaterThan(Duration.zero));
      expect(
        t,
        lessThanOrEqualTo(
          Transport.profileCatchUp + const Duration(seconds: 8),
        ),
      );
    }
    expect(alice.relay.dropped, isEmpty, reason: 'not in the same moment');
    await alice.passTheHour();
    for (final other in others) {
      await other.fetchAll();
      expect(other.nameOf(alice), 'Sara');
    }
  });

  test('a new name before the old one has reached everyone: the new one '
      'goes to all, and an old timer sends nothing', () async {
    final (alice, others) = await metMany(3);
    await alice.open();
    await alice.setName('Sara');
    final old = alice.profileTimers;
    old.first.fire();
    await pumpEventQueue();
    expect(alice.settings.profileSentTo, hasLength(1));

    await alice.setName('Sara S');
    expect(alice.settings.profileSerial, 2);
    expect(alice.settings.profileSentTo, isEmpty);
    expect(old.where((t) => t.isActive), isEmpty);
    expect(alice.profileTimers, hasLength(3));
    await alice.passTheHour();
    for (final other in others) {
      await other.fetchAll();
      expect(other.nameOf(alice), 'Sara S');
    }
  });

  test('removing the name is sent too', () async {
    final (alice, bob) = await met();
    await alice.open();
    await alice.setName('Sara');
    await alice.passTheHour();
    await bob.fetchAll();
    expect(bob.nameOf(alice), 'Sara');
    await alice.setName('');
    expect(alice.profileTimers, hasLength(1));
    await alice.passTheHour();
    await bob.fetchAll();
    expect(bob.nameOf(alice), '');
  });

  test('a new contact gets the profile within an hour of the meeting, '
      'and the others get nothing more', () async {
    final (alice, _) = await met();
    await alice.open();
    await alice.setName('Sara');
    await alice.passTheHour();
    expect(alice.relay.dropped, hasLength(1));

    alice.now = alice.now.add(const Duration(days: 2));
    final carol = await App(alice.relay).start();
    carol.now = alice.now;
    await exchange(alice, carol);
    await pumpEventQueue();
    expect(alice.relay.dropped, hasLength(1), reason: 'not at the meeting');
    final timer = alice.profileTimers.single;
    expect(timer.after, greaterThan(Duration.zero));
    expect(timer.after, lessThanOrEqualTo(Transport.profileWindow));
    await alice.passTheHour();
    expect(alice.relay.dropped, hasLength(2));
    await carol.fetchAll();
    expect(carol.nameOf(alice), 'Sara');
    expect(alice.settings.profileSentTo, hasLength(2));
  });

  test('a blocked contact gets nothing until it is unblocked', () async {
    final (alice, bob) = await met();
    await alice.open();
    await alice.save((s) => s.withBlocked(alice.peer.id, true));
    await alice.setName('Sara');
    expect(alice.profileTimers, isEmpty);
    await alice.save((s) => s.withBlocked(alice.peer.id, false));
    await pumpEventQueue();
    expect(alice.profileTimers, hasLength(1));
    await alice.passTheHour();
    await bob.fetchAll();
    expect(bob.nameOf(alice), 'Sara');
  });

  test('nothing is planned or sent while the app is not open', () async {
    final (alice, _) = await met();
    await alice.setName('Sara');
    expect(alice.profileTimers, isEmpty);
    expect(alice.relay.dropped, isEmpty);
    expect(await alice.crypto.olm.outbox(), isEmpty);
  });

  test('the same name again changes nothing', () async {
    final (alice, _) = await met();
    await alice.open();
    await alice.setName('Sara');
    await alice.passTheHour();
    await alice.setName('  Sara ');
    expect(alice.settings.profileSerial, 1);
    expect(alice.profileTimers, isEmpty);
    expect(alice.relay.dropped, hasLength(1));
  });

  test('the contact list is unchanged by a profile', () async {
    final (alice, bob) = await met();
    await alice.open();
    await alice.setName('Sara');
    await alice.passTheHour();
    await bob.fetchAll();
    expect(bob.container.read(contactsProvider).single.name, 'Alice');
  });

  test('while the server does not answer one profile waits in the outbox, '
      'not all of them, and the rest go one at a time afterwards', () async {
    final (alice, others) = await metMany(4);
    await alice.open();
    await alice.setName('Sara');
    alice.relay.failDrop = const RelayUnavailable();
    alice.profileTimers.first.fire();
    await pumpEventQueue();
    expect(alice.status, ServerStatus.unavailable);
    expect(alice.settings.profileSentTo, hasLength(1));

    // The hour passes with the app open and no server.
    for (var i = 0; i < 12; i++) {
      alice.profileTimers.first.fire();
      await pumpEventQueue();
    }
    expect(alice.settings.profileSentTo, hasLength(1));
    expect(await alice.crypto.olm.outbox(), hasLength(1));
    expect(alice.profileTimers, hasLength(3), reason: 'planned again');
    expect(alice.relay.dropped, isEmpty);

    // The server answers again: the one that waited goes, alone.
    await alice.transport.sendPending();
    expect(alice.status, ServerStatus.ok);
    expect(alice.relay.dropped, hasLength(1));
    final times = [for (final t in alice.profileTimers) t.after];
    expect(times.toSet(), hasLength(3));
    await alice.passTheHour();
    expect(alice.relay.dropped, hasLength(4));
    for (final other in others) {
      await other.fetchAll();
      expect(other.nameOf(alice), 'Sara');
    }
  });

  test('a note from the transport does not write over a setting saved at '
      'the same time', () async {
    final (alice, _) = await met();
    await alice.setName('Sara');
    final store = alice.container.read(transportSettingsProvider.notifier);
    final saved = store.save(alice.settings.copyWith(theme: ThemeChoice.dark));
    final noted = store.change((s) => s.withProfileSentTo(alice.peer.id));
    await Future.wait([saved, noted]);
    expect(alice.settings.theme, ThemeChoice.dark);
    expect(alice.settings.profileSentTo, {alice.peer.id});
    await alice.restart();
    expect(alice.settings.theme, ThemeChoice.dark);
    expect(alice.settings.profileSentTo, {alice.peer.id});
  });

  test('"Radera alla chattar" takes a profile that waits in the outbox: the '
      'contact is noted as not having it, and gets it later', () async {
    final (alice, bob) = await met();
    await alice.open();
    await alice.setName('Sara');
    alice.relay.failDrop = const RelayUnavailable();
    alice.profileTimers.first.fire();
    await pumpEventQueue();
    expect(await alice.crypto.olm.outbox(), hasLength(1));
    expect(alice.settings.profileSentTo, hasLength(1));

    await alice.transport.deleteAllChats();
    await pumpEventQueue();
    expect(await alice.crypto.olm.outbox(), isEmpty);
    expect(alice.settings.profileSentTo, isEmpty);
    expect(alice.profileTimers, hasLength(1), reason: 'planned again');

    await alice.fetchAll(); // the server answers again
    expect(alice.status, ServerStatus.ok);
    await alice.passTheHour();
    await bob.fetchAll();
    expect(bob.nameOf(alice), 'Sara');
    expect(alice.settings.profileSentTo, hasLength(1));
  });

  test('"Radera en kontakt" removes what the contact said about itself, '
      'and the note that the contact has the profile', () async {
    final (alice, bob) = await met();
    await alice.open();
    await alice.setName('Sara');
    await alice.passTheHour();
    await bob.fetchAll();
    expect(bob.nameOf(alice), 'Sara');
    expect(alice.settings.profileSentTo, {alice.peer.id});

    // The receiver removes the sender: the kept name goes.
    await bob.transport.deleteContact(bob.peer);
    expect(bob.container.read(contactProfilesProvider), isEmpty);
    expect(await bob.crypto.olm.contactProfiles(), isEmpty);
    await bob.restart();
    await bob.container.read(contactProfilesProvider.notifier).ready;
    expect(bob.container.read(contactProfilesProvider), isEmpty);

    // The sender removes the receiver: the note goes, also on disk.
    await alice.transport.deleteContact(alice.peer);
    expect(alice.settings.profileSentTo, isEmpty);
    expect(alice.profileTimers, isEmpty);
    await alice.restart();
    expect(alice.settings.profileSentTo, isEmpty);
    expect(alice.settings.profileName, 'Sara');
  });

  test(
    'a profile on its way to a contact that is removed at the same time '
    'does not put the contact back in the settings (review of #107)',
    () async {
      final (alice, _) = await met();
      await alice.open();
      await alice.setName('Sara');
      final contact = alice.peer;
      alice.profileTimers.first.fire();
      final removing = alice.transport.deleteContact(contact);
      await removing;
      await pumpEventQueue();
      expect(alice.settings.profileSentTo, isEmpty);
      expect(alice.contacts, isEmpty);
      await alice.restart();
      expect(alice.settings.profileSentTo, isEmpty);
      expect(alice.settings.profileName, 'Sara');
    },
  );

  test('a profile encrypted while "Radera alla chattar" runs is not noted '
      'as sent', () async {
    final (alice, bob) = await met();
    await alice.open();
    await alice.setName('Sara');
    final deleting = alice.transport.deleteAllChats();
    alice.profileTimers.first.fire();
    await deleting;
    await pumpEventQueue();
    // Either it was held back, or it is still in the outbox: never noted
    // as sent and gone.
    final waits = await alice.crypto.olm.outbox();
    if (waits.isEmpty) expect(alice.settings.profileSentTo, isEmpty);
    await alice.passTheHour();
    await bob.fetchAll();
    expect(bob.nameOf(alice), 'Sara');
  });

  // F24b: the picture goes with the profile, in one packet per contact.
  test('a picture reaches the contact with the name, is kept over a '
      'restart, and goes away when it is taken away', () async {
    final (alice, bob) = await met();
    final picture = testJpeg(padding: 3000);
    await alice.open();
    await alice.setName('Sara');
    await alice.save((s) => s.withProfileImage(picture, alice.now));
    await pumpEventQueue();
    expect(alice.settings.profileSerial, 2);
    expect(alice.profileTimers, hasLength(1));
    await alice.passTheHour();
    expect(alice.relay.dropped, hasLength(1), reason: 'one packet');
    // The packet is one of the size 16 384, as a long message.
    expect(alice.relay.dropped.single.length, inInclusiveRange(16384, 16800));

    Profile? got() => bob.container.read(contactProfilesProvider)[bob.peer.id];
    await bob.fetchAll();
    expect(got()!.name, 'Sara');
    expect(got()!.image, picture);
    expect(bob.messages, isEmpty);
    await bob.restart();
    await bob.container.read(contactProfilesProvider.notifier).ready;
    expect(got()!.image, picture);

    await alice.restart();
    await alice.open();
    expect(alice.settings.profileImage, picture);
    await alice.save((s) => s.withProfileImage(null, alice.now));
    await pumpEventQueue();
    await alice.passTheHour();
    await bob.fetchAll();
    expect(got()!.name, 'Sara');
    expect(got()!.image, isNull);
  });
}
