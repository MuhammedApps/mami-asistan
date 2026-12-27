import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';

const apiKeyUrl = 'https://aistudio.google.com/apikey';

/// Ücretsiz Gemini anahtarı alma sayfasını tarayıcıda açar.
class ApiKeyLink extends StatelessWidget {
  const ApiKeyLink({super.key});

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: () async {
          final app = AppScope.of(context);
          var opened = false;
          try {
            opened = await launchUrl(Uri.parse(apiKeyUrl),
                mode: LaunchMode.externalApplication);
          } catch (_) {}
          if (!opened) app.toast('Tarayıcıda şu adresi açın: $apiKeyUrl');
        },
        icon: const Icon(Icons.key),
        label: const Text('Ücretsiz API anahtarı al'),
      );
}
