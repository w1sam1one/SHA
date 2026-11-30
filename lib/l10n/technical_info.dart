/// One heading in "Teknisk information" and the points under it.
final class TechnicalSection {
  const TechnicalSection({required this.title, required this.lines});

  final String title;
  final List<String> lines;
}

/// The texts of "Teknisk information" in one language (0022 (B2)). They are
/// kept apart from the other texts because this is the only place that
/// names algorithms (test/security/ui_jargon_test.dart). Every statement
/// must match the code or the docs; the list is in
/// `lib/ui/technical_info_sheet.dart`.
final class TechnicalInfo {
  const TechnicalInfo({
    required this.before,
    required this.after,
    required this.signatureTitle,
    required this.signatureIntro,
    required this.signatureNotProof,
    required this.signatureDebug,
    required this.signatureUnreadable,
    required this.signatureReading,
  });

  /// The sections above the app's signature, and those below it.
  final List<TechnicalSection> before;
  final List<TechnicalSection> after;

  final String signatureTitle;

  /// What is shown, not what it proves: a re-signed copy runs the same
  /// code and would say the same (review of #56).
  final String signatureIntro;
  final String signatureNotProof;
  final String signatureDebug;
  final String signatureUnreadable;
  final String signatureReading;
}
