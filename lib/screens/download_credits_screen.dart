import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class DownloadCreditsScreen extends StatelessWidget {
  const DownloadCreditsScreen({super.key});
  static final _license = rootBundle.loadString(
    'third_party/ab_download_manager/LICENSE',
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kredit Download Manager')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'AB Download Manager',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        const Text(
          'Core unduhan Android diadaptasi dari AB Download Manager oleh '
          'amir1376 dan para kontributor. Integrasi Flutter, antrean Android, '
          'dan penyesuaian AnimeTube dikembangkan terpisah. '
          'AnimeTube bukan aplikasi resmi atau produk yang didukung oleh pembuat AB.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.open_in_new),
          label: const Text('GitHub · amir1376/ab-download-manager'),
          onPressed: () async {
            final opened = await launchUrl(
              Uri.parse('https://github.com/amir1376/ab-download-manager'),
              mode: LaunchMode.externalApplication,
            );
            if (!opened && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Tidak dapat membuka browser.')),
              );
            }
          },
        ),
        const SizedBox(height: 20),
        const Text(
          'Apache License 2.0',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        FutureBuilder<String>(
          future: _license,
          builder: (context, snapshot) => snapshot.hasData
              ? SelectableText(
                  snapshot.data!,
                  style: const TextStyle(fontSize: 12),
                )
              : Text(
                  snapshot.hasError
                      ? 'Lisensi belum dapat dimuat.'
                      : 'Memuat lisensi…',
                ),
        ),
      ],
    ),
  );
}
