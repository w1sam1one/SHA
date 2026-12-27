import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/delivery.dart';
import 'package:sha/features/chat/message_store.dart';

void main() {
  final taken = DateTime.utc(2026, 12, 1, 12);
  final late = taken.add(serverKeeps);

  ChatMessage sent({bool read = false, bool pending = false}) => ChatMessage(
    id: 'ut',
    outgoing: true,
    sentAt: taken,
    text: 'hej',
    keptAt: pending ? null : taken,
    pending: pending,
    read: read,
  );
  ChatMessage from(DateTime at, {String? text = 'svar'}) =>
      ChatMessage(id: 'in$at', outgoing: false, sentAt: at, text: text);

  test('48 hours without a sign: may be lost', () {
    expect(maybeLost([sent()], late), {'ut'});
    expect(
      maybeLost([sent()], late.subtract(const Duration(minutes: 1))),
      isEmpty,
    );
  });

  test('read, or not yet sent: not lost', () {
    expect(maybeLost([sent(read: true)], late), isEmpty);
    expect(maybeLost([sent(pending: true)], late), isEmpty);
  });

  test('the contact wrote within the 48 hours: the app was open then', () {
    final hour = const Duration(hours: 1);
    expect(maybeLost([sent(), from(taken.add(hour))], late), isEmpty);
    // Before it was sent, or after it was deleted, says nothing.
    expect(
      maybeLost([
        from(taken.subtract(hour)),
        sent(),
        from(late.add(hour)),
      ], late.add(hour * 2)),
      {'ut'},
    );
    // Nor does what could not be read: its time is not known.
    expect(maybeLost([sent(), from(taken.add(hour), text: null)], late), {
      'ut',
    });
  });

  test('messages at the same time keep their order, one by one or at once', () {
    // More than Dart's sort keeps in order by itself.
    final many = [
      for (var i = 0; i < 60; i++)
        ChatMessage(
          id: '$i',
          outgoing: false,
          sentAt: taken.subtract(Duration(minutes: i)),
          placedAt: taken,
          text: '$i',
        ),
    ];
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final store = container.read(messageStoreProvider.notifier)
      ..addAll('a', many);
    for (final m in many) {
      store.add('b', m);
    }
    for (final chat in ['a', 'b']) {
      expect(
        [for (final m in store.forContact(chat)) m.id],
        [for (final m in many) m.id],
      );
    }
  });
}
