// Local-only fixtures. No endpoint is registered by this test.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createDecipheriv, ECDH } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { bytes, sender } from '../../docs/pairing.js';
import { parseCode, simpleResponse, relayKey } from '../../docs/simple/protocol.js';

const fixture = JSON.parse(readFileSync('checks/webpush/webpush-test.json', 'utf8'));
const id = '7C11EE53';
const code = 'EXS2.' + id + '.' + fixture.code.slice(5);
const sub = { toJSON: () => fixture.token, options: { applicationServerKey: bytes(relayKey, 65) } };

function open(response, label = 'exteraGram Simple Push v2\n' + id) {
  assert.ok(response.startsWith('EXN2.'));
  const data = Buffer.from(response.slice(5), 'base64url');
  const box = createDecipheriv('aes-256-gcm', Buffer.from(code.slice(-43), 'base64url'), data.subarray(0, 12));
  box.setAAD(Buffer.from(label));
  box.setAuthTag(data.subarray(-16));
  return JSON.parse(Buffer.concat([box.update(data.subarray(12, -16)), box.final()]).toString());
}

test('Simple Push uses an independent sender and a one-time encrypted Apple receiver', async () => {
  ECDH.convertKey(bytes(relayKey, 65), 'prime256v1');
  assert.notEqual(sender, relayKey);
  const a = parseCode(code);
  const first = await simpleResponse(a, sub);
  assert.ok(a.key.every(value => !value));
  assert.deepEqual(open(first.text), fixture.token);
  assert.equal(first.fingerprint, fixture.fingerprint);
  assert.notEqual(first.text, (await simpleResponse(parseCode(code), sub)).text);
  assert.throws(() => open(first.text, 'exteraGram Web Push v1'));
  assert.throws(() => open(first.text, 'exteraGram Simple Push v2\n00000000'));
  for (const raw of [fixture.code, 'EXS1.' + 'a'.repeat(48), 'x', code + 'a', code.replace(id, 'zzzzzzzz'), 'https://ntfy.sh/topic']) {
    assert.throws(() => parseCode(raw));
  }
  await assert.rejects(simpleResponse(parseCode(code), { ...sub, options: { applicationServerKey: bytes(sender, 65) } }));
  for (const host of ['foo.push.apple.com', 'web.push.apple.com.evil.example', 'ntfy.sh']) {
    await assert.rejects(simpleResponse(parseCode(code), { ...sub, toJSON: () => ({
      ...fixture.token, endpoint: fixture.token.endpoint.replace('web.push.apple.com', host)
    }) }));
  }
});

test('worker separates probes from version signals, renders no external data, opens the fixed web app', async () => {
  const handlers = {}, notifications = [], receipts = [], opens = [];
  const home = 'https://example.test/port/';
  const self = {
    registration: { scope: home + 'simple/7C11EE53/', async showNotification(title, options) { notifications.push({title, ...options}); } },
    addEventListener(type, cb) { handlers[type] = cb; },
    clients: { matchAll: async () => [], openWindow: async url => opens.push(url) }
  };
  runInNewContext(readFileSync('docs/simple/sw.js', 'utf8'), { self, URL, importScripts() {},
    async deliveryStats(op, bucket) { receipts.push([op, bucket]); } });
  const fixtures = [
    {event:'message', message:{message:'extera-probe-v1'}},
    {event:'message', message:{message:'version=14'}},
    {event:'message', message:{message:'version=1'}},
    {event:'subscription_expiring'},
    {event:'message', message:{message:'untrusted name', click:'https://example.org/'}},
    null
  ];
  for (const item of fixtures) {
    let pending;
    handlers.push({data: {json: () => item}, waitUntil(job) { pending = job; }});
    await pending;
  }
  assert.equal(notifications.length, fixtures.length);
  assert.deepEqual(receipts, [['probe','simple'], ['record','simple'], ['record','simple']]);
  assert.ok(notifications.every(n => n.title === 'exteraGram' && n.icon === home + 'touch.png' && Object.keys(n).length === 3));
  assert.ok(!JSON.stringify(notifications).includes('untrusted'));
  let job;
  handlers.notificationclick({ notification: { close() {} }, waitUntil(task) { job = task; } });
  await job;
  assert.deepEqual(opens, [home]);
});

test('a failed shell upgrade leaves the installed receiver intact and retries with fresh modules', async () => {
  const handlers = {}, scope = 'https://example.org/chat-mods-livecontainer/';
  const previous = 'exteraGram-push-shell-v2';
  let latest, fail = true, skip = 0, claimed = 0, assets = [], removed = [], job;
  const self = {
    registration: { scope }, addEventListener(name, fn) { handlers[name] = fn; },
    clients: { async claim() { claimed++; } }, async skipWaiting() { skip++; }
  };
  const caches = {
    async open(name) {
      latest = name;
      return {
        async addAll(requests) {
          assets = requests;
          if (fail) throw new Error('incomplete download');
        },
        async match(req) { return req.url === scope ? 'offline' : undefined; }
      };
    },
    async keys() { return [previous, latest, 'other-site']; },
    async delete(key) { removed.push(key); }
  };
  const fetch = async (_, options) => {
    assert.equal(options.cache, 'no-cache');
    throw new Error('offline');
  };
  runInNewContext(readFileSync('docs/sw.js', 'utf8'), { self, Request, URL, Response, caches, fetch, importScripts() {} });
  const evt = { waitUntil(task) { job = task; }, respondWith(task) { job = task; } };
  handlers.install(evt);
  await assert.rejects(job, /incomplete download/);
  assert.equal(skip, 0);
  assert.equal(claimed, 0);
  assert.deepEqual(removed, []);
  fail = false;
  handlers.install(evt);
  await job;
  assert.equal(skip, 1);
  assert.ok(assets.every(r => r.url.startsWith(scope) && r.cache === 'reload'));
  for (const file of ['', 'simple.js', 'simple/protocol.js', 'simple/sw.js', 'pairing.js', 'stats.js']) {
    assert.ok(assets.some(r => r.url === scope + file));
  }
  handlers.activate(evt);
  await job;
  assert.equal(claimed, 1);
  assert.deepEqual(removed, [previous]);
  handlers.fetch({ ...evt, request: new Request(scope) });
  assert.equal(await job, 'offline');
});
