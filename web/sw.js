/* LMSFV Gestión — service worker: la app abre aunque no haya señal; los datos siempre vienen de la red. */
const VERSION = 'lmsfv-v2';
const SHELL = ['./', './index.html', './theme.css', './config.js', './manifest.json', './logo.jpg', './icons/icon-192.png', './icons/icon-512.png'];
self.addEventListener('install', e => { e.waitUntil(caches.open(VERSION).then(c => c.addAll(SHELL)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const req = e.request; if (req.method !== 'GET') return;
  const url = new URL(req.url);
  // Datos y autenticación (Supabase): siempre red, nunca caché.
  if (url.hostname.endsWith('supabase.co')) return;
  // Archivos de la app: red primero (para recibir las actualizaciones), caché si no hay red.
  if (url.origin === location.origin) {
    e.respondWith(fetch(req).then(r => { const copy = r.clone(); caches.open(VERSION).then(c => c.put(req, copy)); return r; }).catch(() => caches.match(req).then(r => r || caches.match('./index.html'))));
    return;
  }
  // Librerías y fuentes de CDN: caché primero.
  e.respondWith(caches.match(req).then(r => r || fetch(req).then(res => { const copy = res.clone(); caches.open(VERSION).then(c => c.put(req, copy)); return res; }).catch(() => r)));
});
