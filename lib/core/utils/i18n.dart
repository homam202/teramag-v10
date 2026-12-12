import 'package:flutter/widgets.dart';
import 'fr_strings.dart';

/// Bilingual helper: English text is the key, Arabic is passed inline, French comes from [kFr].
/// Depends on the Localizations widget, so any widget using it is rebuilt when the language changes.
String tr(BuildContext c, String en, String ar) {
  switch (Localizations.localeOf(c).languageCode) {
    case 'ar':
      return ar;
    case 'fr':
      return kFr[en] ?? en;
    default:
      return en;
  }
}

/// Same, for texts that contain values (the French text is given inline too).
String trf(BuildContext c, String en, String ar, String fr) {
  switch (Localizations.localeOf(c).languageCode) {
    case 'ar':
      return ar;
    case 'fr':
      return fr;
    default:
      return en;
  }
}
