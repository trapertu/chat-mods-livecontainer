// Public applicationServerKey distributed in Telegram Web K, src/config/app.ts.
// Only Telegram holds the corresponding sender key. No Telegram login happens here.
export const sender = 'BHEbKOXt-GD8MCTTYiAYT3I5R4MB0epIE7Tbbymj1uR0xJRE_7m27eXTVAC_P19TeZnO9413lRz-0oZ87JRPKPM';
const utf8 = new TextEncoder();
const context = utf8.encode('exteraGram Web Push v1');

export function base64url(bytes) {
  return btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '');
}

export function bytes(value, length) {
  if (typeof value !== 'string' || value.length !== Math.ceil(length * 4 / 3) ||
      !/^[A-Za-z0-9_-]+$/.test(value)) throw new Error('format');
  const raw = Uint8Array.from(atob(value.replaceAll('-', '+').replaceAll('_', '/')), c => c.charCodeAt(0));
  if (raw.length !== length || base64url(raw) !== value) throw new Error('format');
  return raw;
}

export function subscriptionData(subscription, expectedSender = sender) {
  const { endpoint, keys } = subscription.toJSON();
  if (typeof endpoint !== 'string' || endpoint.length > 1800 ||
      !/^https:\/\/(?:[a-z0-9][a-z0-9-]{0,62}\.)+push\.apple\.com\/[A-Za-z0-9_~./=+:-]{16,1536}$/.test(endpoint) ||
      endpoint.includes('..') || new URL(endpoint).href !== endpoint) throw new Error('provider');
  const supplied = subscription.options?.applicationServerKey;
  if (supplied && base64url(new Uint8Array(supplied)) !== expectedSender) throw new Error('sender');
  if (bytes(keys.p256dh, 65)[0] !== 4) throw new Error('point');
  bytes(keys.auth, 16);
  return { endpoint, keys: { p256dh: keys.p256dh, auth: keys.auth }, vapid: true };
}

export async function makeResponse(code, subscription) {
  const trimmed = code.trim();
  if (!trimmed.startsWith('EXW1.')) throw new Error('code');
  return sealResponse(bytes(trimmed.slice(5), 32), subscriptionData(subscription), context, 'EXR1.');
}

export async function sealResponse(secret, token, additionalData, prefix) {
  const key = await crypto.subtle.importKey('raw', secret, 'AES-GCM', false, ['encrypt']);
  secret.fill(0);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const box = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData, tagLength: 128 },
    key, utf8.encode(JSON.stringify(token)));
  const combined = new Uint8Array(iv.length + box.byteLength);
  combined.set(iv);
  combined.set(new Uint8Array(box), iv.length);
  const identity = [token.endpoint, token.keys.p256dh, token.keys.auth].join('\n');
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', utf8.encode(identity)));
  const hex = Array.from(hash.slice(0, 4), b => b.toString(16).padStart(2, '0')).join('').toUpperCase();
  return { text: prefix + base64url(combined), fingerprint: hex.slice(0, 4) + ' ' + hex.slice(4) };
}
