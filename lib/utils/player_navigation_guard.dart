abstract final class PlayerNavigationGuard {
  static const String playbackBridgeScript = r'''
(() => {
  if (window.__animeTubePlaybackBridgeInstalled) return;
  window.__animeTubePlaybackBridgeInstalled = true;
  const observed = new WeakSet();
  const lastReported = new WeakMap();
  const reportProgress = (video, force = false) => {
    const position = Number(video.currentTime);
    const duration = Number(video.duration);
    if (!Number.isFinite(position) || !Number.isFinite(duration) || duration <= 0) return;
    const now = Date.now();
    const previous = lastReported.get(video) || 0;
    if (!force && now - previous < 5000) return;
    lastReported.set(video, now);
    try {
      AnimeTubePlayback.postMessage(JSON.stringify({
        type: 'progress',
        position: Math.max(0, Math.floor(position)),
        duration: Math.max(0, Math.floor(duration))
      }));
    } catch (_) {}
  };
  const reportEnded = () => {
    try { AnimeTubePlayback.postMessage('ended'); } catch (_) {}
  };
  const observe = (root = document) => {
    const videos = [];
    if (root instanceof HTMLVideoElement) videos.push(root);
    if (root.querySelectorAll) videos.push(...root.querySelectorAll('video'));
    for (const video of videos) {
      if (observed.has(video)) continue;
      observed.add(video);
      video.addEventListener('timeupdate', () => reportProgress(video));
      video.addEventListener('pause', () => reportProgress(video, true));
      video.addEventListener('ended', () => reportProgress(video, true));
      video.addEventListener('ended', reportEnded, { once: true });
    }
  };
  document.addEventListener('ended', (event) => {
    if (event.target instanceof HTMLVideoElement) reportEnded();
  }, true);
  window.addEventListener('pagehide', () => {
    for (const video of document.querySelectorAll('video')) reportProgress(video, true);
  });
  observe();
  new MutationObserver((mutations) => {
    for (const mutation of mutations) {
      for (const node of mutation.addedNodes) {
        if (node.nodeType === 1) observe(node);
      }
    }
  }).observe(document.documentElement, { childList: true, subtree: true });
})();
''';

  /// Memastikan halaman embed player pihak ketiga pas dengan layar mobile
  /// agar bar kontrol (seperti tombol fullscreen di kanan) tidak terpotong.
  static const String responsiveViewportScript = r'''
(() => {
  if (window.__animeTubeResponsiveInstalled) return;
  window.__animeTubeResponsiveInstalled = true;
  try {
    let meta = document.querySelector('meta[name="viewport"]');
    if (!meta) {
      meta = document.createElement('meta');
      meta.name = 'viewport';
      document.head && document.head.appendChild(meta);
    }
    if (meta) {
      meta.setAttribute(
        'content',
        'width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no'
      );
    }
    const style = document.createElement('style');
    style.id = '__animeTubeResponsiveStyle';
    style.textContent = `
      html, body {
        margin: 0 !important;
        padding: 0 !important;
        width: 100% !important;
        height: 100% !important;
        overflow: hidden !important;
        background: #000 !important;
      }
      *, *::before, *::after {
        box-sizing: border-box !important;
      }
      video, iframe {
        max-width: 100% !important;
        max-height: 100% !important;
      }
    `;
    (document.head || document.documentElement).appendChild(style);
  } catch (_) {}
  const fitControls = () => {
    try {
      const vw = window.innerWidth || document.documentElement.clientWidth || 0;
      if (vw <= 0) return;
      const candidates = document.querySelectorAll(
        '[class*="control"], [class*="toolbar"], [class*="plyr__controls"], [class*="vjs-control-bar"], [class*="jw-controlbar"]'
      );
      for (const el of candidates) {
        if (!(el instanceof HTMLElement)) continue;
        const rect = el.getBoundingClientRect();
        if (rect.width <= vw + 2 && el.scrollWidth <= vw + 2) continue;
        const wide = Math.max(rect.width, el.scrollWidth);
        const scale = Math.max(0.62, Math.min(1, (vw - 8) / wide));
        el.style.maxWidth = '100vw';
        el.style.zoom = String(scale);
      }
    } catch (_) {}
  };
  fitControls();
  setTimeout(fitControls, 600);
  setTimeout(fitControls, 1500);
  window.addEventListener('resize', fitControls);
})();
''';

  static const String fullscreenBridgeScript = r'''
(() => {
  if (window.__animeTubeFullscreenBridgeInstalled) return;
  window.__animeTubeFullscreenBridgeInstalled = true;
  const send = (state) => {
    try { AnimeTubeFullscreen.postMessage(state); } catch (_) {}
  };
  const report = () => send(
    document.fullscreenElement || document.webkitFullscreenElement
      ? 'enter'
      : 'exit'
  );
  document.addEventListener('fullscreenchange', report, true);
  document.addEventListener('webkitfullscreenchange', report, true);
  document.addEventListener('webkitbeginfullscreen', () => send('enter'), true);
  document.addEventListener('webkitendfullscreen', () => send('exit'), true);
})();
''';

  static const _blockedHostSuffixes = <String>{
    'doubleclick.net',
    'googlesyndication.com',
    'googleadservices.com',
    'adservice.google.com',
    'popads.net',
    'popcash.net',
    'propellerads.com',
    'adsterra.com',
    'onclicka.com',
    'onclickalgo.com',
    'exoclick.com',
    'exosrv.com',
    'trafficjunky.net',
    'juicyads.com',
    'clickadu.com',
    'hilltopads.net',
    'monetag.com',
  };

  static bool isBlockedHost(String host) {
    final normalized = host.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    return _blockedHostSuffixes.any(
      (blocked) => normalized == blocked || normalized.endsWith('.$blocked'),
    );
  }

  static bool shouldAllowMainFrame({
    required Uri initialUri,
    required Uri requestedUri,
    required bool initialLoadFinished,
  }) {
    if (const {'about', 'data', 'blob'}.contains(requestedUri.scheme)) {
      return true;
    }
    if (requestedUri.scheme != 'http' && requestedUri.scheme != 'https') {
      return false;
    }
    if (isBlockedHost(requestedUri.host)) return false;
    if (!initialLoadFinished) return true;
    return _hostsAreRelated(initialUri.host, requestedUri.host);
  }

  static bool _hostsAreRelated(String first, String second) {
    final a = first.toLowerCase();
    final b = second.toLowerCase();
    return a == b || a.endsWith('.$b') || b.endsWith('.$a');
  }

  static const _dangerousExtensions = <String>{
    '.apk',
    '.xapk',
    '.apks',
    '.exe',
    '.msi',
    '.bat',
    '.cmd',
    '.scr',
    '.sh',
    '.jar',
    '.dmg',
    '.pkg',
    '.deb',
    '.rpm',
    '.vbs',
    '.ps1',
    '.hta',
  };

  /// Mendeteksi ekstensi file executable/installer yang berisiko malware.
  static bool isDangerousDownload(Uri uri) {
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    final path = uri.path.toLowerCase();
    return _dangerousExtensions.any(path.endsWith);
  }

  static bool isDownloadCandidate(Uri uri) {
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    if (isDangerousDownload(uri)) return false;
    final path = uri.path.toLowerCase();
    final query = uri.query.toLowerCase();
    const extensions = {
      '.mp4',
      '.mkv',
      '.avi',
      '.webm',
      '.zip',
      '.rar',
      '.7z',
      '.flv',
      '.mov',
      '.3gp',
    };
    if (extensions.any(path.endsWith)) return true;
    if (query.contains('export=download') ||
        query.contains('confirm=') ||
        query.contains('dl=1') ||
        query.contains('download=1') ||
        query.contains('response-content-disposition')) {
      return true;
    }
    final host = uri.host.toLowerCase();
    return host.endsWith('usercontent.google.com') ||
        (host.endsWith('drive.google.com') && path.contains('/uc')) ||
        (_isPixeldrainHost(host) && path.startsWith('/api/file/'));
  }

  /// Mengubah halaman berbagi file yang sudah dikenal menjadi endpoint file
  /// langsung. Tidak melakukan request jaringan sehingga aman untuk rate limit.
  static Uri? directDownloadForPage(Uri uri) {
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    final host = uri.host.toLowerCase();
    if (!_isPixeldrainHost(host)) return null;

    final segments = uri.pathSegments.where((part) => part.isNotEmpty).toList();
    if (segments.length < 2 || segments.first.toLowerCase() != 'u') {
      return null;
    }
    final fileId = segments[1];
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(fileId)) return null;
    return Uri.parse('${uri.origin}/api/file/$fileId?download');
  }

  static bool _isPixeldrainHost(String host) =>
      host == 'pixeldrain.com' || host.endsWith('.pixeldrain.com');

  static String get hardeningScript => r'''
(() => {
  if (window.__animeTubeAdShieldInstalled) return;
  window.__animeTubeAdShieldInstalled = true;
  window.open = () => null;

  const blockedHosts = [
    'doubleclick.net', 'googlesyndication.com', 'googleadservices.com',
    'adservice.google.com', 'popads.net', 'popcash.net',
    'propellerads.com', 'adsterra.com', 'onclicka.com', 'onclickalgo.com',
    'exoclick.com', 'exosrv.com', 'trafficjunky.net', 'juicyads.com',
    'clickadu.com', 'hilltopads.net', 'monetag.com'
  ];
  const isBlocked = (value) => {
    try {
      const host = new URL(value, location.href).hostname.toLowerCase();
      return blockedHosts.some((entry) => host === entry || host.endsWith('.' + entry));
    } catch (_) {
      return false;
    }
  };
  const clean = (root = document) => {
    if (root.matches && root.matches('iframe[src], script[src]') && isBlocked(root.src)) {
      root.remove();
      return;
    }
    root.querySelectorAll('iframe[src], script[src]').forEach((node) => {
      if (isBlocked(node.src)) node.remove();
    });
    root.querySelectorAll('.adsbygoogle, [id^="google_ads_"], [id^="div-gpt-ad"]').forEach(
      (node) => node.remove()
    );
  };

  document.addEventListener('click', (event) => {
    const anchor = event.target && event.target.closest
      ? event.target.closest('a[href]')
      : null;
    if (!anchor) return;
    let target;
    try { target = new URL(anchor.href, location.href); } catch (_) { return; }
    if (isBlocked(target.href) || (anchor.target === '_blank' && target.host !== location.host)) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }, true);

  clean();
  new MutationObserver((mutations) => {
    for (const mutation of mutations) {
      for (const node of mutation.addedNodes) {
        if (node.nodeType === 1) clean(node);
      }
    }
  }).observe(document.documentElement, { childList: true, subtree: true });
})();
''';

  /// Ad shield untuk browser download. Berbeda dari player, script ini
  /// mempertahankan navigasi lintas host dan mengubah target=_blank menjadi
  /// navigasi tab yang sama agar alur file host tidak menjadi tombol mati.
  static String get browserHardeningScript => r'''
(() => {
  if (window.__animeTubeDownloadBrowserInstalled) return;
  window.__animeTubeDownloadBrowserInstalled = true;

  const blockedHosts = [
    'doubleclick.net', 'googlesyndication.com', 'googleadservices.com',
    'adservice.google.com', 'popads.net', 'popcash.net',
    'propellerads.com', 'adsterra.com', 'onclicka.com', 'onclickalgo.com',
    'exoclick.com', 'exosrv.com', 'trafficjunky.net', 'juicyads.com',
    'clickadu.com', 'hilltopads.net', 'monetag.com'
  ];
  const downloadWords = /download|unduh|direct|get\s*link|generate|tetap\s*download|download\s*anyway/i;
  const downloadUrl = /\.(mp4|mkv|avi|webm|flv|mov|3gp|zip|rar|7z)(\?|#|$)|export=download|confirm=|[?&](dl|download)=1|response-content-disposition|drive\.google\.com\/uc|usercontent\.google\.com/i;
  const dangerousUrl = /\.(apk|xapk|apks|exe|msi|bat|cmd|scr|sh|jar|dmg|pkg|deb|rpm|vbs|ps1|hta)(\?|#|$)/i;
  const sent = new Map();
  let lastUserActionAt = 0;

  const absoluteUrl = (value) => {
    try {
      const parsed = new URL(value, location.href);
      return /^https?:$/.test(parsed.protocol) ? parsed.href : null;
    } catch (_) {
      return null;
    }
  };
  const isBlocked = (value) => {
    const full = absoluteUrl(value);
    if (!full) return false;
    const host = new URL(full).hostname.toLowerCase();
    return blockedHosts.some((entry) => host === entry || host.endsWith('.' + entry));
  };
  const notifyDownload = (value) => {
    const full = absoluteUrl(value);
    if (!full || isBlocked(full) || !window.AdmDownloadChannel) return;
    const now = Date.now();
    const previous = sent.get(full) || 0;
    if (now - previous < 1200) return;
    sent.set(full, now);
    window.AdmDownloadChannel.postMessage(full);
  };
  const pixeldrainDirectUrl = () => {
    const host = location.hostname.toLowerCase();
    if (host !== 'pixeldrain.com' && !host.endsWith('.pixeldrain.com')) return null;
    const match = location.pathname.match(/^\/u\/([a-z0-9_-]+)(?:\/|$)/i);
    if (!match) return null;
    return location.origin + '/api/file/' + encodeURIComponent(match[1]) + '?download';
  };
  const isCandidate = (url) =>
    Boolean(absoluteUrl(url)) && downloadUrl.test(url);
  const hasRecentUserAction = () => Date.now() - lastUserActionAt < 12000;
  const formUrl = (form) => {
    let action = form.action;
    if ((form.method || 'get').toLowerCase() !== 'get') return action;
    try {
      const target = new URL(action, location.href);
      for (const [key, value] of new FormData(form).entries()) {
        target.searchParams.set(key, value.toString());
      }
      return target.href;
    } catch (_) {
      return action;
    }
  };
  const clean = (root = document) => {
    if (root.matches && root.matches('iframe[src], script[src]') && isBlocked(root.src)) {
      root.remove();
      return;
    }
    root.querySelectorAll('iframe[src], script[src]').forEach((node) => {
      if (isBlocked(node.src)) node.remove();
    });
    root.querySelectorAll('.adsbygoogle, [id^="google_ads_"], [id^="div-gpt-ad"]').forEach(
      (node) => node.remove()
    );
  };

  document.addEventListener('click', (event) => {
    if (!event.isTrusted) return;
    const element = event.target instanceof Element ? event.target : null;
    if (!element) return;
    const actionable = element.closest(
      'a, button, input[type="submit"], input[type="button"], [role="button"]'
    );
    const actionableText = actionable
      ? (actionable.textContent || actionable.value || actionable.getAttribute('aria-label') || '')
      : '';
    const pixeldrainUrl = pixeldrainDirectUrl();
    if (pixeldrainUrl && actionable && downloadWords.test(actionableText)) {
      event.preventDefault();
      event.stopImmediatePropagation();
      notifyDownload(pixeldrainUrl);
      return;
    }
    const anchor = element.closest('a[href]');
    if (anchor) {
      const href = absoluteUrl(anchor.getAttribute('href') || anchor.href);
      if (href && (isBlocked(href) || dangerousUrl.test(href))) {
        event.preventDefault();
        event.stopImmediatePropagation();
        return;
      }
      if (href && isCandidate(href)) notifyDownload(href);
      if (anchor.target === '_blank') anchor.target = '_self';
    }

    const control = element.closest(
      'button, input[type="submit"], input[type="button"], #uc-download-link, [data-download-url], [data-href], [id*="download"], [class*="download"]'
    );
    if (!control) return;
    const text = control.textContent || control.value || '';
    const candidates = [
      control.getAttribute('data-download-url'),
      control.getAttribute('data-href'),
      control.getAttribute('href'),
      control.form && formUrl(control.form)
    ];
    const onclick = control.getAttribute('onclick') || '';
    const inlineUrl = onclick.match(/https?:\/\/[^\s'"<>]+/i);
    if (inlineUrl) candidates.push(inlineUrl[0]);
    for (const candidate of candidates) {
      if (candidate && isCandidate(candidate)) notifyDownload(candidate);
    }
  }, true);

  document.addEventListener('pointerdown', (event) => {
    const element = event.target instanceof Element ? event.target : null;
    const actionable = element && element.closest
      ? element.closest('a, button, input, [role="button"]')
      : null;
    if (actionable && window.AdmNavigationChannel) {
      lastUserActionAt = Date.now();
      window.AdmNavigationChannel.postMessage('user-action');
    }
  }, true);

  document.addEventListener('submit', (event) => {
    const form = event.target instanceof HTMLFormElement ? event.target : null;
    if (!form) return;
    if (isBlocked(form.action)) {
      event.preventDefault();
      event.stopImmediatePropagation();
      return;
    }
    if (form.target === '_blank') form.target = '_self';
    const action = formUrl(form);
    if (!event.isTrusted && !hasRecentUserAction()) return;
    if (window.AdmNavigationChannel) {
      window.AdmNavigationChannel.postMessage('user-action');
    }
    if (isCandidate(action)) notifyDownload(action);
  }, true);

  window.open = function(value) {
    const full = absoluteUrl(value);
    if (!full || isBlocked(full)) return null;
    if (hasRecentUserAction() && isCandidate(full)) notifyDownload(full);
    location.assign(full);
    return window;
  };

  document.querySelectorAll('a[target="_blank"]').forEach((anchor) => {
    if (!isBlocked(anchor.href)) anchor.target = '_self';
  });
  clean();
  new MutationObserver((mutations) => {
    for (const mutation of mutations) {
      for (const node of mutation.addedNodes) {
        if (node.nodeType !== 1) continue;
        clean(node);
        if (node.matches && node.matches('a[target="_blank"]') && !isBlocked(node.href)) {
          node.target = '_self';
        }
        if (node.querySelectorAll) {
          node.querySelectorAll('a[target="_blank"]').forEach((anchor) => {
            if (!isBlocked(anchor.href)) anchor.target = '_self';
          });
        }
      }
    }
  }).observe(document.documentElement, { childList: true, subtree: true });
})();
''';
}
