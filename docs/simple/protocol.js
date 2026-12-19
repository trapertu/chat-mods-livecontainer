import { bytes, sealResponse, subscriptionData } from '../pairing.js';

// Public VAPID key from ntfy.sh/config.js. No third-party scripts or
// network registration from the PWA. The native app owns the relay topic.
export const relayKey = 'BEMjM0sNxh41x0a6Lz3YaqkJ7AUhZefxsOQgw-at69i0fM1CybVBcj7-QQXf4N_tPCgFnOXdRbQ5jrSrr9Yg9Lc';

export function parseCode(text) {
  if (typeof text !== 'string' || text.length > 64) throw Error('code');
  const match = /^EXS2\.([0-9A-F]{8})\.([A-Za-z0-9_-]{43})$/.exec(text.trim());
  if (!match) throw Error('code');
  return { id: match[1], key: bytes(match[2], 32) };
}

export async function simpleResponse(pair, sub) {
  const token = subscriptionData(sub, relayKey);
  if (new URL(token.endpoint).hostname !== 'web.push.apple.com') throw Error('provider');
  const context = new TextEncoder().encode('exteraGram Simple Push v2\n' + pair.id);
  return sealResponse(pair.key, token, context, 'EXN2.');
}
