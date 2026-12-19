'use strict';
importScripts('../stats.js');
const root = new URL('../../', self.registration.scope).href;
self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));

async function appWindows() {
  const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  return all.filter(client => client.url === root || client.url === root + 'index.html');
}

self.addEventListener('push', event => {
  // Treat every external payload as untrusted. Never render its text, actions,
  // URLs, topic or icons. Test and subscription events must not count as messages.
  let kind = 'other';
  try {
    const payload = event.data.json();
    if (payload.event === 'subscription_expiring') kind = 'renew';
    if (payload.event === 'message') {
      const value = payload.message?.message;
      if (value === 'extera-probe-v1') kind = 'probe';
      else if (typeof value === 'string' && /^version=-?\d{1,32}$/.test(value.trim())) kind = 'record';
    }
  } catch {}
  const body = kind === 'probe' ? 'Проверка канала прошла' :
    kind === 'renew' ? 'Откройте exteraGram, чтобы обновить подписку' :
    kind === 'record' ? 'Новое уведомление' : 'Получен сигнал Simple Push';
  const visible = self.registration.showNotification('exteraGram', {
    body, icon: new URL('touch.png', root).href
  });
  const receipt = (kind === 'record' || kind === 'probe' ? deliveryStats(kind, 'simple') : Promise.resolve())
    .then(appWindows).then(list => list.forEach(client => client.postMessage('simple-delivery'))).catch(() => {});
  event.waitUntil(Promise.all([visible, receipt]));
});

self.addEventListener('notificationclick', event => {
  event.notification.close();
  event.waitUntil(appWindows().then(list => list.length ? list[0].focus() : self.clients.openWindow(root)));
});
