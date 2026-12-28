import 'package:anime_viewer/utils/player_navigation_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlayerNavigationGuard', () {
    final initial = Uri.parse('https://embed.video.test/player/123');

    test('memblokir domain iklan pada initial load', () {
      expect(
        PlayerNavigationGuard.shouldAllowMainFrame(
          initialUri: initial,
          requestedUri: Uri.parse('https://ads.doubleclick.net/click'),
          initialLoadFinished: false,
        ),
        isFalse,
      );
    });

    test('memblokir jaringan iklan tambahan pada browser in-app', () {
      expect(PlayerNavigationGuard.isBlockedHost('ads.exoclick.com'), isTrue);
      expect(
        PlayerNavigationGuard.isBlockedHost('cdn.trafficjunky.net'),
        isTrue,
      );
      expect(PlayerNavigationGuard.isBlockedHost('video.example.com'), isFalse);
    });

    test('memblokir ekstensi file berbahaya yang berisiko malware', () {
      expect(
        PlayerNavigationGuard.isDangerousDownload(
          Uri.parse('https://evil.example.test/installer.apk'),
        ),
        isTrue,
      );
      expect(
        PlayerNavigationGuard.isDangerousDownload(
          Uri.parse('https://evil.example.test/setup.exe'),
        ),
        isTrue,
      );
      expect(
        PlayerNavigationGuard.isDownloadCandidate(
          Uri.parse('https://evil.example.test/installer.apk'),
        ),
        isFalse,
      );
      expect(
        PlayerNavigationGuard.isDangerousDownload(
          Uri.parse('https://files.example.test/anime-batch.zip'),
        ),
        isFalse,
      );
    });

    test('mengizinkan redirect awal non-iklan', () {
      expect(
        PlayerNavigationGuard.shouldAllowMainFrame(
          initialUri: initial,
          requestedUri: Uri.parse('https://player-cdn.test/embed/123'),
          initialLoadFinished: false,
        ),
        isTrue,
      );
    });

    test('memblokir pop-up lintas domain setelah player selesai dimuat', () {
      expect(
        PlayerNavigationGuard.shouldAllowMainFrame(
          initialUri: initial,
          requestedUri: Uri.parse('https://random-popup.test/offer'),
          initialLoadFinished: true,
        ),
        isFalse,
      );
    });

    test('tetap mengizinkan navigasi pada host player yang sama', () {
      expect(
        PlayerNavigationGuard.shouldAllowMainFrame(
          initialUri: initial,
          requestedUri: Uri.parse('https://embed.video.test/player/next'),
          initialLoadFinished: true,
        ),
        isTrue,
      );
    });

    test('mendeteksi URL file dan konfirmasi Google Drive', () {
      expect(
        PlayerNavigationGuard.isDownloadCandidate(
          Uri.parse('https://files.example.test/anime-01.mkv'),
        ),
        isTrue,
      );
      expect(
        PlayerNavigationGuard.isDownloadCandidate(
          Uri.parse('https://drive.google.com/uc?id=abc&confirm=t'),
        ),
        isTrue,
      );
      expect(
        PlayerNavigationGuard.isDownloadCandidate(
          Uri.parse('https://files.example.test/landing'),
        ),
        isFalse,
      );
    });

    test('mengubah halaman Pixeldrain menjadi endpoint file langsung', () {
      expect(
        PlayerNavigationGuard.directDownloadForPage(
          Uri.parse('https://pixeldrain.com/u/AbC_123'),
        ).toString(),
        'https://pixeldrain.com/api/file/AbC_123?download',
      );
      expect(
        PlayerNavigationGuard.isDownloadCandidate(
          Uri.parse('https://pixeldrain.com/api/file/AbC_123?download'),
        ),
        isTrue,
      );
      expect(
        PlayerNavigationGuard.directDownloadForPage(
          Uri.parse('https://files.example.test/u/AbC_123'),
        ),
        isNull,
      );
    });

    test('browser download memakai channel tanpa mematikan window.open', () {
      final script = PlayerNavigationGuard.browserHardeningScript;
      expect(script, contains('AdmDownloadChannel'));
      expect(script, contains('AdmNavigationChannel'));
      expect(script, contains('#uc-download-link'));
      expect(script, contains('pixeldrainDirectUrl'));
      expect(
        script,
        contains('Boolean(absoluteUrl(url)) && downloadUrl.test(url)'),
      );
      expect(script, contains('if (!event.isTrusted) return'));
      expect(script, contains('hasRecentUserAction() && isCandidate(full)'));
      expect(script, contains("anchor.target = '_self'"));
      expect(script, isNot(contains('window.open = () => null')));
    });

    test('bridge fullscreen melaporkan masuk dan keluar player WebView', () {
      final script = PlayerNavigationGuard.fullscreenBridgeScript;
      expect(script, contains('AnimeTubeFullscreen.postMessage'));
      expect(script, contains("'fullscreenchange'"));
      expect(script, contains("'webkitbeginfullscreen'"));
      expect(script, contains("'webkitendfullscreen'"));
      expect(script, contains("send('enter')"));
      expect(script, contains("send('exit')"));
    });

    test('bridge playback mendeteksi video WebView yang selesai', () {
      final script = PlayerNavigationGuard.playbackBridgeScript;
      expect(script, contains("AnimeTubePlayback.postMessage('ended')"));
      expect(script, contains("addEventListener('ended'"));
      expect(script, contains("addEventListener('timeupdate'"));
      expect(script, contains("type: 'progress'"));
      expect(script, contains("addEventListener('pagehide'"));
      expect(script, contains('MutationObserver'));
      expect(script, contains("querySelectorAll('video')"));
    });
  });
}
