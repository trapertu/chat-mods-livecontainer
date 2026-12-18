// Run with Node 22.12+ from the port root. All keys and endpoints here are synthetic.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createDecipheriv, createECDH, createHash, ECDH } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { base64url, bytes, makeResponse, sender, subscriptionData } from '../../docs/pairing.js';

const secret = Buffer.from(Array.from({ length: 32 }, (_, i) => i));
const code = 'EXW1.' + secret.toString('base64url');
const dh = createECDH('prime256v1');
dh.setPrivateKey(Buffer.alloc(32, 7));
const token = { endpoint: 'https://web.push.apple.com/EXTERA_TEST_ONLY_1234567890',
  keys: { p256dh: dh.getPublicKey().toString('base64url'), auth: Buffer.alloc(16, 5).toString('base64url') }, vapid: true };
const subscription = { toJSON: () => token, options: { applicationServerKey: bytes(sender, 65) } };

function decrypt(text) {
  assert.ok(text.startsWith('EXR1.'));
  const data = Buffer.from(text.slice(5), 'base64url');
  const gcm = createDecipheriv('aes-256-gcm', secret, data.subarray(0, 12));
  gcm.setAAD(Buffer.from('exteraGram Web Push v1'));
  gcm.setAuthTag(data.subarray(-16));
  return JSON.parse(Buffer.concat([gcm.update(data.subarray(12, -16)), gcm.final()]).toString());
}

if (process.argv.includes('--fixture')) {
  const result = await makeResponse(code, subscription);
  process.stdout.write(JSON.stringify({ code, ...result, token }) + '\n');
} else {
  test('WebCrypto envelope and code are interoperable, randomized and authenticated', async () => {
    const first = await makeResponse(code, subscription);
    const second = await makeResponse(code, subscription);
    assert.deepEqual(decrypt(first.text), token);
    assert.notEqual(first.text, second.text);
    assert.equal(first.fingerprint, second.fingerprint);
    const hex = createHash('sha256').update([token.endpoint, token.keys.p256dh, token.keys.auth].join('\n')).digest('hex').slice(0, 8).toUpperCase();
    assert.equal(first.fingerprint, hex.slice(0, 4) + ' ' + hex.slice(4));
    assert.ok(!first.text.includes(token.endpoint) && !first.text.includes(token.keys.auth));
    const corrupt = first.text.slice(0, 24) + (first.text[24] === 'a' ? 'b' : 'a') + first.text.slice(25);
    assert.throws(() => decrypt(corrupt));
    ECDH.convertKey(bytes(sender, 65), 'prime256v1');
    assert.equal(base64url(bytes(sender, 65)), sender);
  });

  test('reject malformed codes, off-domain endpoints and invalid key shapes', async () => {
    for (const invalid of ['', 'EXW1.abc', code + '=', '12345', code.replace('EXW1.', 'EXW2.'), 'https://example.org']) {
      await assert.rejects(makeResponse(invalid, subscription));
    }
    for (const endpoint of ['https://push.apple.com.evil.example/a', 'https://web.push.apple.com@evil.example/1234567890abcdef',
      'https://web.push.apple.com:443/1234567890abcdef', 'https://web.push.apple.com/../1234567890abcdef',
      token.endpoint + '?x', token.endpoint + '#tag', token.endpoint + '\n', token.endpoint + 'A'.repeat(2000),
      'http://web.push.apple.com/1234567890abcdef', 'https://example.org/1234567890abcdef']) {
      assert.throws(() => subscriptionData({ toJSON: () => ({ ...token, endpoint }) }));
    }
    assert.throws(() => subscriptionData({ ...subscription, options: { applicationServerKey: new Uint8Array(65) } }));
    for (const keys of [{}, { ...token.keys, auth: 'AA' }, { ...token.keys, p256dh: 'AA' }]) {
      assert.throws(() => subscriptionData({ toJSON: () => ({ ...token, keys }) }));
    }
  });

  test('each received push shows immediately, even without storage and with unreadable payload', async () => {
    const handlers = {};
    let count = 0, visible = 0, windows = 0, focus = 0, active = [];
    const scope = 'https://example.org/chat-mods-livecontainer/';
    const self = {
      addEventListener: (name, action) => { handlers[name] = action; },
      registration: { scope, showNotification: async (title, options) => {
        visible++;
        assert.equal(title, 'exteraGram');
        assert.equal(options.body, 'Новое уведомление');
        assert.deepEqual(Object.keys(options).sort(), ['body', 'icon']);
      } },
      clients: { matchAll: async () => active, openWindow: async target => { assert.equal(target, scope); windows++; } }
    };
    runInNewContext(readFileSync('docs/sw.js', 'utf8'), { self, URL, importScripts() {},
      async deliveryStats(key) { assert.equal(key, 'record'); count++; if (count === 2) throw new Error('storage'); } });
    let pending;
    const event = { get data() { throw new Error('must never read payload'); }, waitUntil(task) { pending = task; } };
    for (let i = 1; i <= 2; i++) {
      handlers.push(event);
      assert.equal(visible, i);
      await pending;
      assert.equal(count, i);
    }
    const click = { notification: { close() {} }, waitUntil: event.waitUntil };
    handlers.notificationclick(click);
    await pending;
    active = [{ url: scope, focus() { focus++; } }];
    handlers.notificationclick(click);
    await pending;
    assert.equal(windows, 1);
    assert.equal(focus, 1);
  });
}
