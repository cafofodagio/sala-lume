// Service worker da Sala Lume — Pacote 2 (v4).
// Recebe notificações push (mensagem nova, aprovação pendente/decidida) e
// mostra o aviso mesmo com a sala fechada. Ao tocar, abre/foca a sala.
self.addEventListener('install', (event) => { self.skipWaiting(); });
self.addEventListener('activate', (event) => { event.waitUntil(self.clients.claim()); });

self.addEventListener('push', (event) => {
  let data = {};
  try { data = event.data ? event.data.json() : {}; } catch (e) { /* sem dados */ }
  const title = data.title || 'Sala Lume';
  const body = data.body || 'Nova mensagem na sala';
  const tag = data.tag || ('sala-' + Date.now());
  event.waitUntil(self.registration.showNotification(title, {
    body,
    tag,
    icon: 'icon-192.png',
    badge: 'icon-192.png',
    vibrate: [200, 80, 200],
    requireInteraction: false,
    silent: false
  }));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clients) => {
      for (const c of clients) {
        if ('focus' in c) {
          // v5.2: além de focar, manda a sala recarregar — era aqui que a
          // mensagem do push não aparecia na tela já aberta.
          c.postMessage({ type: 'sala-refresh' });
          return c.focus();
        }
      }
      if (self.clients.openWindow) return self.clients.openWindow('./');
    })
  );
});
