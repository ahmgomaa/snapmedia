import '../models/failure_cause.dart';
import 'app_localizations.dart';

/// The one sentence the UI shows for a failure, chosen by cause.
///
/// Every cause has its own key, so nothing here falls back to a single generic
/// line. The copy names the cause and one action; it never claims the site
/// changed, never offers an update, and never suggests getting around a
/// restriction, because the app knows none of those.
String failureMessage(AppLocalizations l10n, FailureCause cause) {
  switch (cause) {
    case FailureCause.unknownLink:
      return l10n.failureUnknownLink;
    case FailureCause.extractorFailed:
      return l10n.failureExtractorFailed;
    case FailureCause.linkExpired:
      return l10n.failureLinkExpired;
    case FailureCause.network:
      return l10n.failureNetwork;
    case FailureCause.noSpace:
      return l10n.failureNoSpace;
    case FailureCause.permission:
      return l10n.failurePermission;
    case FailureCause.unknown:
      return l10n.failureUnknown;
  }
}
