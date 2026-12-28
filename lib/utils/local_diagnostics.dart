import 'package:flutter/foundation.dart';
import '../models/anime_provider.dart';

const appReleaseVersion = '1.24.0+35';
const issueCategories = [
  'Koneksi / API',
  'Pemutaran',
  'Unduhan',
  'Tampilan',
  'Lainnya',
];

/// Output is allowlisted: never include raw errors, task metadata, URLs or titles.
String localDiagnosticReport({
  required String provider,
  required String category,
  required int requests,
  required int cacheEntries,
  required int failures,
}) {
  return [
    'AnimeTube $appReleaseVersion',
    'Platform: ${kIsWeb ? 'web' : defaultTargetPlatform.name}',
    'Provider: ${AnimeProviders.isSelectable(provider) ? provider : 'tidak diketahui'}',
    'Kategori: ${issueCategories.contains(category) ? category : 'Lainnya'}',
    'Request jendela lokal: ${requests.clamp(0, 45)}/45',
    'Entri cache: ${cacheEntries.clamp(0, 100000)}',
    'Kegagalan provider tercatat: ${failures.clamp(0, 100000)}',
    'Tanpa URL video, token, isi respons, atau identitas pengguna.',
  ].join('\n');
}
