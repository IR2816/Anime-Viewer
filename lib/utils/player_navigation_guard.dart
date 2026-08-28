abstract final class PlayerNavigationGuard {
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
}
