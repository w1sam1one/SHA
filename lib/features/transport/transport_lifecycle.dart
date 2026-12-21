import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../push/push_service.dart';
import 'transport.dart';

/// Runs the [Transport] only while the app is in front (0002): it stops
/// when the app goes to the background or the phone is locked, and starts
/// a new round when the app comes back. With notifications on (F35, 0024)
/// the relay is also told the mailboxes for the days as they are then.
class TransportLifecycle extends ConsumerStatefulWidget {
  const TransportLifecycle({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TransportLifecycle> createState() => _TransportLifecycleState();
}

class _TransportLifecycleState extends ConsumerState<TransportLifecycle> {
  late final AppLifecycleListener _listener;
  late final Transport _transport;

  @override
  void initState() {
    super.initState();
    _transport = ref.read(transportProvider);
    _listener = AppLifecycleListener(onStateChange: _changed);
    // After the first frame: providers may not change while building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = WidgetsBinding.instance.lifecycleState;
      if (mounted && (now == null || now == AppLifecycleState.resumed)) {
        _transport.resume();
        _refreshPush();
      }
    });
  }

  void _changed(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _transport.resume();
      _refreshPush();
    } else {
      _transport.pause();
    }
  }

  /// Errors are dropped: the next opening tries again.
  void _refreshPush() {
    unawaited(ref.read(pushServiceProvider).refresh().catchError((_) {}));
  }

  @override
  void dispose() {
    _listener.dispose();
    _transport.pause();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
