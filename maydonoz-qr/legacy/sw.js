self.addEventListener('install',e=>self.skipWaiting());
self.addEventListener('activate',e=>self.clients.claim());
self.addEventListener('fetch',()=>{});
self.addEventListener('push',e=>{const d=e.data?e.data.json():{title:'Maydonoz',body:'Bugün cumartesi! Çarkını çevir, hediyeni kap.'};e.waitUntil(self.registration.showNotification(d.title,{body:d.body,icon:'/icon-192.png'}))});
