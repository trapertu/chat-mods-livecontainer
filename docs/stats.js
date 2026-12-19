// Independent counters for direct and relay delivery. A probe never adds to
// the incoming-message count. No payloads or channel names in this database.
function deliveryStats(operation = 'read', bucket = 'delivery') {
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
      const request = store.get(bucket);
      request.onsuccess = () => {
        result = request.result || { count: 0, last: 0 };
        if (operation === 'record') {
          result = { ...result, count: result.count + 1, last: Date.now() };
          store.put(result, bucket);
        } else if (operation === 'probe') {
          result = { ...result, test: Date.now() };
          store.put(result, bucket);
        } else if (operation === 'clear') {
          result = { count: 0, last: 0 };
          store.delete(bucket);
        }
      };
    };
  });
}
