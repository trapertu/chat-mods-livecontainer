// The only application-managed persistent state is a count and a timestamp.
// A read/write transaction serializes simultaneous deliveries across worker restarts.
function deliveryStats(operation = 'read') {
  return new Promise((resolve, reject) => {
    const opening = indexedDB.open('exteraGram-WebPush-delivery-v1', 1);
    opening.onupgradeneeded = () => opening.result.createObjectStore('local');
    opening.onerror = opening.onblocked = () => reject(new Error('storage'));
    opening.onsuccess = () => {
      const db = opening.result;
      const tx = db.transaction('local', operation === 'read' ? 'readonly' : 'readwrite');
      const store = tx.objectStore('local');
      let result;
      tx.oncomplete = () => { db.close(); resolve(result); };
      tx.onabort = () => { db.close(); reject(new Error('storage')); };
      const request = store.get('delivery');
      request.onsuccess = () => {
        result = request.result || { count: 0, last: 0 };
        if (operation === 'record') {
          result = { count: result.count + 1, last: Date.now() };
          store.put(result, 'delivery');
        } else if (operation === 'clear') {
          result = { count: 0, last: 0 };
          store.delete('delivery');
        }
      };
    };
  });
}
