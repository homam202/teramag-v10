import 'package:flutter/material.dart';
import '../core/utils/i18n.dart';
import '../services/app_state.dart';

/// Language selector: English / العربية / Français.
class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key});
  @override
  Widget build(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    return PopupMenuButton<String>(
      tooltip: tr(context, 'Language', 'اللغة'),
      onSelected: (v) => AppState.I.setLocale(Locale(v)),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'en', child: Text('English')),
        PopupMenuItem(value: 'ar', child: Text('العربية')),
        PopupMenuItem(value: 'fr', child: Text('Français')),
      ],
      child: Chip(
        avatar: const Icon(Icons.translate, size: 18),
        label: Text(code.toUpperCase()),
      ),
    );
  }
}
