/* Bridge: PushManager.subscribe ↔ Flutter (window.carsoulPush). */
(function () {
  function urlBase64ToUint8Array(base64String) {
    var padding = '='.repeat((4 - (base64String.length % 4)) % 4);
    var base64 = (base64String + padding).replace(/-/g, '+').replace(/_/g, '/');
    var raw = atob(base64);
    var out = new Uint8Array(raw.length);
    for (var i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
    return out;
  }

  async function ensureSw() {
    if (!('serviceWorker' in navigator) || !('PushManager' in window)) {
      return { ok: false, reason: 'unsupported' };
    }
    try {
      var reg = await navigator.serviceWorker.register('push_sw.js', { scope: './' });
      await navigator.serviceWorker.ready;
      return { ok: true, scope: reg.scope };
    } catch (e) {
      return { ok: false, reason: String(e) };
    }
  }

  window.carsoulPush = {
    permission: function () {
      try {
        return Notification.permission || 'default';
      } catch (_) {
        return 'unsupported';
      }
    },
    ensureSw: async function () {
      return JSON.stringify(await ensureSw());
    },
    subscribe: async function (vapidPublicKey) {
      var ready = await ensureSw();
      if (!ready.ok) return JSON.stringify(ready);
      try {
        if (Notification.permission === 'default') {
          await Notification.requestPermission();
        }
        if (Notification.permission !== 'granted') {
          return JSON.stringify({ ok: false, reason: 'permission_denied' });
        }
        var reg = await navigator.serviceWorker.ready;
        var sub = await reg.pushManager.getSubscription();
        if (!sub) {
          sub = await reg.pushManager.subscribe({
            userVisibleOnly: true,
            applicationServerKey: urlBase64ToUint8Array(vapidPublicKey),
          });
        }
        return JSON.stringify({
          ok: true,
          subscription: sub.toJSON(),
          permission: Notification.permission,
        });
      } catch (e) {
        return JSON.stringify({ ok: false, reason: String(e) });
      }
    },
    unsubscribe: async function () {
      try {
        if (!('serviceWorker' in navigator)) {
          return JSON.stringify({ ok: true, removed: false });
        }
        var reg = await navigator.serviceWorker.ready;
        var sub = await reg.pushManager.getSubscription();
        if (!sub) return JSON.stringify({ ok: true, removed: false, subscription: null });
        var json = sub.toJSON();
        await sub.unsubscribe();
        return JSON.stringify({ ok: true, removed: true, subscription: json });
      } catch (e) {
        return JSON.stringify({ ok: false, reason: String(e) });
      }
    },
  };
})();
