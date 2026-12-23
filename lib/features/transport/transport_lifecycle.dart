import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../background/background_service.dart';
import 'transport.dart';

/// Runs the [Transport] only while the app is in front (0002): it stops
/// when the app goes to the background or the phone is locked, and starts
/// a new round when the app comes back. With the check in the background
/// on (F37, 0030) its saved copy of the mailboxes is brought up to date
/// when the app opens, and written before it leaves the screen.
class TransportLifecycle extends ConsumerStatefulWidget {
  const TransportLifecycle({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TransportLifecycle> createState() => _TransportLifecycleState();
}

class _TransportLifecycleState extends ConsumerState<TransportLifecycle> {
  late final AppLifecycleListener _listener;
  late final Transport _transport;
  late final BackgroundService _background;

  @override
  void initState() {
    super.initState();
    _transport = ref.read(transportProvider);
    _background = ref.read(backgroundServiceProvider);
    _listener = AppLifecycleListener(onStateChange: _changed);
    // After the first frame: providers may not change while building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = WidgetsBinding.instance.lifecycleState;
      if (mounted && (now == null || now == AppLifecycleState.resumed)) {
        _transport.resume();
        _background.opened();
      }
    });
  }

  void _changed(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _transport.resume();
      _background.opened();
    } else {
      _transport.pause();
      _background.closing();
    }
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
