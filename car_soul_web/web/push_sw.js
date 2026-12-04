/* Car Soul Web Push service worker (VAPID). */
self.addEventListener('install', function (event) {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('push', function (event) {
  var title = 'Car Soul';
  var body = '';
  var data = {};
  try {
    if (event.data) {
      var payload = event.data.json();
      if (payload && typeof payload === 'object') {
        title = payload.title || title;
        body = payload.body || '';
        data = payload.data || {};
      }
    }
  } catch (e) {
    try {
      body = event.data ? event.data.text() : '';
    } catch (_) {}
  }
  event.waitUntil(
    self.registration.showNotification(title, {
      body: body || 'Уведомление Car Soul',
      icon: 'favicon.png',
      badge: 'favicon.png',
      data: data,
      tag: (data && data.alert_key) || (data && data.type) || 'carsoul',
    })
  );
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  var target = './';
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (clientList) {
      for (var i = 0; i < clientList.length; i++) {
        var client = clientList[i];
        if ('focus' in client) {
          return client.focus();
        }
      }
      if (self.clients.openWindow) {
        return self.clients.openWindow(target);
      }
    })
  );
});
