import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'nfc_protocol.dart';

/// Whether this phone can do NFC at the meeting (0026).
enum NfcState {
  /// No NFC, or no card emulation (HCE): only QR.
  unsupported,

  /// NFC is turned off in the phone's settings.
  off,
  on,
}

/// Why NFC was turned off without an exchange.
enum NfcStop {
  /// 60 seconds without an exchange (0026).
  timeout,

  /// The app left the front, or the screen was turned off.
  background,

  /// A new code could not be made.
  failed,
}

/// What the Kotlin side tells the app (`NfcChannel.kt`).
abstract interface class NfcListener {
  /// A command to this phone as a card. The answer goes straight back.
  Future<NfcCardAnswer> onCommand(Uint8List apdu);

  /// The link to the reader was lost.
  void onCardLost();

  /// This phone read the other: [sent] commands went out, and [responses]
  /// came back, stopping at the first that was not ok.
  void onRead(int sent, List<Uint8List> responses);

  void onStopped(NfcStop reason);
}

/// NFC at the meeting on Android: HCE and reader mode, only while asked
/// for (0026). Only bytes go through it; no key and no cryptography.
abstract interface class NfcPlatform {
  Future<NfcState> state();

  /// Turns NFC on: the card service and, turn about, reader mode, with
  /// [commands] for when this phone reads. Off after [NfcPlatform.timeout]
  /// on the Kotlin side, whatever happens here.
  Future<void> start(List<Uint8List> commands, NfcListener listener);

  /// New commands for the next attempt, with the same deadline.
  Future<void> update(List<Uint8List> commands);

  /// Turns everything off, if [owner] is the meeting that has it on. Safe to
  /// call when already off.
  Future<void> stop(NfcListener owner);

  /// Opens the phone's NFC settings.
  Future<void> openSettings();
}

/// How long NFC stays on without an exchange (0026). The same number is in
/// `NfcChannel.kt`.
const nfcTimeout = Duration(seconds: 60);

/// [NfcPlatform] on Android (`android/.../nfc/NfcChannel.kt`).
final class MethodChannelNfc implements NfcPlatform {
  MethodChannelNfc() {
    _channel.setMethodCallHandler(_handle);
  }

  static const MethodChannel _channel = MethodChannel('se.sha.sha/nfc');

  NfcListener? _listener;

  @override
  Future<NfcState> state() async =>
      switch (await _channel.invokeMethod<String>('state')) {
        'on' => NfcState.on,
        'off' => NfcState.off,
        _ => NfcState.unsupported,
      };

  @override
  Future<void> start(List<Uint8List> commands, NfcListener listener) async {
    _listener = listener;
    await _channel.invokeMethod<void>('start', {'commands': commands});
  }

  @override
  Future<void> update(List<Uint8List> commands) =>
      _channel.invokeMethod<void>('update', {'commands': commands});

  @override
  Future<void> stop(NfcListener owner) async {
    // An older meeting does not turn off a newer one.
    if (_listener != owner) return;
    _listener = null;
    await _channel.invokeMethod<void>('stop');
  }

  @override
  Future<void> openSettings() => _channel.invokeMethod<void>('settings');

  Future<Object?> _handle(MethodCall call) async {
    final listener = _listener;
    if (listener == null) {
      // Nothing is asked for: the card says "not here".
      return call.method == 'command'
          ? {'response': Uint8List.fromList(NfcFrame.notActive), 'done': false}
          : null;
    }
    switch (call.method) {
      case 'command':
        final answer = await listener.onCommand(call.arguments as Uint8List);
        // The Kotlin side turns NFC off itself after this answer.
        if (answer.finished) _listener = null;
        return {
          'response': answer.response,
          'done': answer.finished,
          'spent': answer.spent,
        };
      case 'cardLost':
        listener.onCardLost();
      case 'read':
        final args = call.arguments as Map<Object?, Object?>;
        listener.onRead(args['sent'] as int, [
          for (final r in args['responses'] as List<Object?>) r as Uint8List,
        ]);
      case 'stopped':
        _listener = null;
        listener.onStopped(
          call.arguments == 'timeout' ? NfcStop.timeout : NfcStop.background,
        );
    }
    return null;
  }
}

final nfcPlatformProvider = Provider<NfcPlatform>((ref) => MethodChannelNfc());

/// What a meeting over NFC ended with.
sealed class NfcOutcome {
  const NfcOutcome();
}

/// The exchange went all the way: the other phone's code, to be read and
/// checked like a scanned one (same sheet, same check code).
final class NfcExchanged extends NfcOutcome {
  const NfcExchanged(this.code, {this.sent});
  final String code;

  /// The code this phone sent in the same exchange (0029, rule 5).
  final String? sent;
}

final class NfcStopped extends NfcOutcome {
  const NfcStopped(this.reason);
  final NfcStop reason;
}

/// One meeting over NFC: on until an exchange has gone all the way, or until
/// the Kotlin side stops it (60 s, background).
///
/// OGRANSKAT (0026): a new code (a new one-time key and a new secret,
/// 0029) for each attempt. Once
/// this phone's code has gone out in an attempt that did not finish, it is
/// never sent again, so that an attempt a relay broke off does not help it
/// choose its own keys (0026, "Reläattacker").
final class NfcMeeting implements NfcListener {
  NfcMeeting({required this.platform, required this.newCode, this.onBroken});

  final NfcPlatform platform;

  /// Makes a new code: a new one-time key and a new secret, saved before
  /// it is sent (0029, rule 1), as for a new QR display.
  final Future<String> Function() newCode;

  /// An attempt broke off after this phone's code went out: the page says
  /// "Bytet blev inte klart".
  final void Function()? onBroken;

  final _done = Completer<NfcOutcome>();

  NfcCard? _card;

  /// A new code is being made; the card says "not here" meanwhile.
  Future<void>? _renewing;

  /// Codes made, for the tests: one per attempt.
  int get codesMade => _codesMade;
  int _codesMade = 0;

  bool get ended => _done.isCompleted;

  /// Turns NFC on and waits for the outcome. NFC is off when it returns.
  Future<NfcOutcome> run() async {
    final code = await _make();
    // Closed while the code was made: NFC is never turned on.
    if (ended) return _done.future;
    _card = NfcCard(code);
    await platform.start(NfcFrame.readerCommands(code), this);
    return _done.future;
  }

  /// Ends the meeting from the app (the page closes).
  Future<void> cancel() async {
    if (!_done.isCompleted) {
      _done.complete(const NfcStopped(NfcStop.background));
    }
    await platform.stop(this);
  }

  /// The code this phone sends in the attempt that is on.
  String? _sent;

  Future<String> _make() async {
    _codesMade++;
    return _sent = await newCode();
  }

  @override
  Future<NfcCardAnswer> onCommand(Uint8List apdu) async {
    final card = _card;
    if (ended || card == null || _renewing != null) {
      return NfcCardAnswer(Uint8List.fromList(NfcFrame.notActive));
    }
    final answer = card.respond(apdu);
    final peer = answer.peerCode;
    // The Kotlin side sends this answer and then turns NFC off itself
    // ("done"), so that the reader gets its ok first.
    if (peer != null && !_done.isCompleted) {
      _done.complete(NfcExchanged(peer, sent: _sent));
    }
    return answer;
  }

  @override
  void onCardLost() {
    if (ended) return;
    final card = _card;
    if (card != null && card.spent && !card.finished) unawaited(_renew());
  }

  @override
  void onRead(int sent, List<Uint8List> responses) {
    if (ended) return;
    final peer = NfcFrame.readerResult(responses);
    if (peer != null) {
      unawaited(_finish(peer));
      return;
    }
    // The EXCHANGE command carries this phone's code.
    if (sent >= 2) unawaited(_renew());
  }

  @override
  void onStopped(NfcStop reason) {
    if (!_done.isCompleted) _done.complete(NfcStopped(reason));
  }

  Future<void> _finish(String peer) async {
    if (_done.isCompleted) return;
    _done.complete(NfcExchanged(peer, sent: _sent));
    await platform.stop(this);
  }

  /// A new code for both roles, after this phone's code went out in an
  /// attempt that did not finish.
  Future<void> _renew() {
    if (_renewing == null && !ended) onBroken?.call();
    return _renewing ??= () async {
      try {
        _card = null;
        final code = await _make();
        if (ended) return;
        _card = NfcCard(code);
        await platform.update(NfcFrame.readerCommands(code));
      } catch (_) {
        // No new code: the old one must not go out again, so NFC is off.
        if (!_done.isCompleted) {
          _done.complete(const NfcStopped(NfcStop.failed));
        }
        await platform.stop(this);
      } finally {
        _renewing = null;
      }
    }();
  }
}
