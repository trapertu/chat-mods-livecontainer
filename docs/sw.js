'use strict';
importScripts('./stats.js');
const home = self.registration.scope;
const cacheName = 'exteraGram-push-shell-v5';
const shell = ['./', './index.html', './app.css', './app.js', './stats.js', './pairing.js',
  './simple.js', './simple/protocol.js', './simple/sw.js',
  './manifest.webmanifest', './touch.png', './icon.png'].map(file => new URL(file, home).href);

self.addEventListener('install', event => {
  // Do not mix the previous HTTP cache with new modules. If a download
  // fails, leave the last installed worker and its offline copy in place.
  const downloads = shell.map(url => new Request(url, { cache: 'reload' }));
  event.waitUntil(caches.open(cacheName).then(cache => cache.addAll(downloads)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', event => {
  event.waitUntil(Promise.all([self.clients.claim(), caches.keys().then(keys => Promise.all(
    keys.filter(key => key.startsWith('exteraGram-push-shell-') && key !== cacheName).map(key => caches.delete(key))
  ))]));
});
self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET' || !shell.includes(event.request.url)) return;
  event.respondWith(fetch(event.request, { cache: 'no-cache' }).catch(async () => {
    const cached = await (await caches.open(cacheName)).match(event.request);
    return cached || Response.error();
  }));
});

async function windows() {
  const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  return all.filter(client => client.url === home || client.url === home + 'index.html');
}

self.addEventListener('push', event => {
  // Start the visible notification synchronously, including for an empty payload.
  // Never read, store or forward message content, user IDs or sender names.
  const visible = self.registration.showNotification('exteraGram', {
    body: 'Новое уведомление', icon: './touch.png'
  });
  const receipt = deliveryStats('record')
    .then(windows).then(clients => clients.forEach(client => client.postMessage('delivery')))
    .catch(() => {});
  event.waitUntil(Promise.all([visible, receipt]));
});

self.addEventListener('notificationclick', event => {
  event.notification.close();
  event.waitUntil(windows().then(list => list.length ? list[0].focus() : self.clients.openWindow(home)));
});
