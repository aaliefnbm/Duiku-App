// DUIKU’ — Service Worker PWA v26.20.1
const CACHE_NAME = 'duiku-pwa-v26.20.1';
const CORE_ASSETS = [
  './',
  './index.html',
  './supabase-config.js',
  './manifest.webmanifest',
  './favicon.ico',
  './favicon.png',
  './apple-touch-icon.png',
  './icon-192.png',
  './icon-512.png',
  './icon-512-maskable.png',
  './sfx-print.mp3',
  './sfx-tear.mp3'
];
// P1-8: critical CDN assets precached at install so the app works offline
// after the first visit (page <script>/<link> requests are no-cors, so their
// opaque responses were previously never stored). URLs are version-pinned in
// index.html; bump CACHE_NAME to refresh them. Font files (fonts.gstatic.com)
// have per-UA URLs, so they are captured cache-first at runtime instead.
const CDN_ASSETS = [
  'https://fonts.googleapis.com/css2?family=Nunito:wght@600;700;800;900&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap',
  'https://cdn.tailwindcss.com/3.4.17',
  'https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js',
  'https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.full.min.js',
  'https://unpkg.com/lucide@0.460.0/dist/umd/lucide.min.js',
  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0'
];
const CACHEABLE_CDN_HOSTS = new Set([
  'cdn.tailwindcss.com',
  'cdn.jsdelivr.net',
  'unpkg.com',
  'cdn.sheetjs.com',
  'fonts.googleapis.com',
  'fonts.gstatic.com'
]);

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    // Cache each asset independently so one optional asset cannot block the app shell.
    const results = await Promise.allSettled(CORE_ASSETS.map((asset) => cache.add(asset)));
    results.forEach((result, index) => {
      if (result.status === 'rejected') console.warn('[DUIKU SW] Gagal precache:', CORE_ASSETS[index], result.reason);
    });
    const cdnResults = await Promise.allSettled(CDN_ASSETS.map((url) => precacheCdn(cache, url)));
    cdnResults.forEach((result, index) => {
      if (result.status === 'rejected') console.warn('[DUIKU SW] Gagal precache CDN:', CDN_ASSETS[index], result.reason);
    });
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(
      keys
        .filter((key) => key.startsWith('duiku-pwa-') && key !== CACHE_NAME)
        .map((key) => caches.delete(key))
    );
    await self.clients.claim();
  })());
});

self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') self.skipWaiting();
});

function isCacheableResponse(response, allowOpaque = false) {
  if (!response) return false;
  if (allowOpaque && response.type === 'opaque') return true;
  return response.ok && (response.type === 'basic' || response.type === 'cors');
}

async function putInCache(request, response, allowOpaque = false) {
  if (!isCacheableResponse(response, allowOpaque)) return;
  const cache = await caches.open(CACHE_NAME);
  await cache.put(request, response.clone());
}

// Prefer a CORS fetch so a failed/404 CDN asset is detected and not stored;
// fall back to no-cors (opaque) for hosts without CORS headers. The browser
// filters a CORS response served to a no-cors page request down to opaque.
async function precacheCdn(cache, url) {
  try {
    const response = await fetch(url, { mode: 'cors', credentials: 'omit' });
    if (!response.ok) throw new Error('HTTP ' + response.status);
    await cache.put(url, response);
  } catch (_) {
    const opaque = await fetch(url, { mode: 'no-cors', credentials: 'omit' });
    await cache.put(url, opaque);
  }
}

// Cache-first for pinned CDN assets; fonts CSS is revalidated in background
// because its contents can change without a URL change.
async function cdnCacheFirst(event) {
  const request = event.request;
  const cached = await caches.match(request, { ignoreSearch: false, ignoreVary: true });
  if (cached) {
    if (new URL(request.url).hostname === 'fonts.googleapis.com') {
      event.waitUntil(
        fetch(request)
          .then((response) => putInCache(request, response, true))
          .catch(() => {})
      );
    }
    return cached;
  }
  const response = await fetch(request);
  if (isCacheableResponse(response, true)) {
    event.waitUntil(putInCache(request, response, true));
  }
  return response;
}

async function fetchWithTimeout(request, timeoutMs) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(request, { signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

async function networkFirst(event, timeoutMs = 4500) {
  const request = event.request;
  try {
    const response = await fetchWithTimeout(request, timeoutMs);
    if (isCacheableResponse(response)) event.waitUntil(putInCache(request, response));
    return response;
  } catch (error) {
    const cached = await caches.match(request, { ignoreSearch: true });
    if (cached) return cached;
    if (request.mode === 'navigate') {
      const shell = await caches.match('./index.html', { ignoreSearch: true });
      if (shell) return shell;
    }
    throw error;
  }
}

async function staleWhileRevalidate(event) {
  const request = event.request;
  const cached = await caches.match(request, { ignoreSearch: false });
  const networkPromise = fetch(request)
    .then(async (response) => {
      if (isCacheableResponse(response)) await putInCache(request, response);
      return response;
    })
    .catch(() => null);

  if (cached) {
    event.waitUntil(networkPromise);
    return cached;
  }
  const response = await networkPromise;
  if (response) return response;
  throw new Error('Network unavailable and resource is not cached');
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  if (request.headers.has('range')) return;

  let url;
  try {
    url = new URL(request.url);
  } catch (_) {
    return;
  }
  if (url.protocol !== 'http:' && url.protocol !== 'https:') return;

  // Never cache private/API/import traffic.
  if (
    url.hostname.endsWith('.supabase.co') ||
    url.hostname === 'docs.google.com' ||
    url.hostname.endsWith('.googleusercontent.com')
  ) return;

  const sameOrigin = url.origin === self.location.origin;
  if (request.mode === 'navigate') {
    event.respondWith(networkFirst(event));
    return;
  }
  if (sameOrigin) {
    const networkFirstPaths = ['/index.html', '/supabase-config.js', '/manifest.webmanifest'];
    if (networkFirstPaths.some((path) => url.pathname.endsWith(path))) {
      event.respondWith(networkFirst(event));
    } else {
      event.respondWith(staleWhileRevalidate(event));
    }
    return;
  }
  if (CACHEABLE_CDN_HOSTS.has(url.hostname)) {
    event.respondWith(cdnCacheFirst(event));
  }
});
