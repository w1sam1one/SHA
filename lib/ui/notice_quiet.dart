import 'package:flutter/widgets.dart';

/// Around a page that is shown to someone else: "Min QR", the scanner and
/// the meeting over NFC. While one is on the screen the app shows no
/// notice with a contact's name (`NewMessageBanner`, F36), and one that is
/// already shown is taken away.
class NoticeQuiet extends StatefulWidget {
  const NoticeQuiet({super.key, required this.child});

  final Widget child;

  /// How many such pages there are now.
  static final ValueNotifier<int> pages = ValueNotifier(0);

  static bool get active => pages.value > 0;

  @override
  State<NoticeQuiet> createState() => _NoticeQuietState();
}

class _NoticeQuietState extends State<NoticeQuiet> {
  @override
  void initState() {
    super.initState();
    NoticeQuiet.pages.value++;
  }

  @override
  void dispose() {
    NoticeQuiet.pages.value--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
