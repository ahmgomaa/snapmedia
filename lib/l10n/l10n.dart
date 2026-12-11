import 'package:material_ui/material_ui.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

/// `context.l10n.urlFieldHint` reads better than
/// `AppLocalizations.of(context).urlFieldHint` at the call site.
extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
