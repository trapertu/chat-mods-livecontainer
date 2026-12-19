import { bytes } from './pairing.js';
import { relayKey, parseCode, simpleResponse } from './simple/protocol.js';

const $ = id => document.getElementById(id);
const base = new URL('./simple/', location.href).href;
let receivers = [], pair, answer, expiry, generation = 0, busy = false;

function error(message = '') {
  $('relayError').hidden = !message;
  $('relayError').textContent = message;
  $('relayDot').dataset.state = message ? 'error' : receivers.length ? 'ok' : '';
}

function describe(e) {
  if (e.message === 'code' || e.message === 'format') return 'Нужен новый код EXS2. из раздела Web Push в exteraGram. Код входа из Telegram здесь не нужен.';
  if (e.message === 'provider' || e.message === 'sender') return 'Нужна подписка Apple для ntfy. Откройте иконку exteraPush на iPhone или выберите приложение ntfy в exteraGram.';
  if (window.Notification?.permission === 'denied' || e.name === 'NotAllowedError') return 'Разрешите уведомления в настройках iPhone для exteraPush.';
  if (e.name === 'InvalidStateError') return 'Подписка iOS недоступна. Удалите старый приёмник этого канала или выберите приложение ntfy в exteraGram.';
  return 'Не удалось подготовить приёмник. Проверьте сеть и обновите код. В exteraGram также можно выбрать приложение ntfy.';
}

function lock(value) {
  busy = value;
  for (const button of $('simple').querySelectorAll('button')) button.disabled = value;
}

function clear() {
  generation++;
  clearTimeout(expiry);
  pair?.key.fill(0);
  pair = undefined;
  answer = undefined;
  $('relayConfirm').hidden = $('relayGenerated').hidden = $('relayAnswer').hidden = $('relayBack').hidden = true;
  $('relayCode').value = $('relayAnswer').value = $('relayFingerprint').textContent = $('relayCheck').textContent = '';
  $('relayManual').open = false;
  $('relayCopy').textContent = 'Скопировать ответ';
  $('relayReset').textContent = 'Завершить';
}

async function stats() {
  const format = value => value ? new Date(value).toLocaleString('ru-RU', {
    day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit'
  }) : 'Пока нет';
  try {
    const data = await deliveryStats('read', 'simple');
    $('relayCount').textContent = String(data.count);
    $('relayLast').textContent = format(data.last);
    $('relayTest').textContent = format(data.test);
    if (!$('relayStats').hidden && !$('relayError').textContent) {
      if (data.count) $('relayState').textContent = 'Сигнал доставлен на это устройство.';
      else if (data.test) $('relayState').textContent = 'Тест доставлен. Проверьте новое сообщение в чате со звуком.';
    }
  } catch {
    $('relayCount').textContent = $('relayLast').textContent = $('relayTest').textContent = '—';
  }
}

function home() {
  clear();
  error();
  $('relayRetry').hidden = true;
  $('relayStats').hidden = $('relayTools').hidden = !receivers.length;
  $('relaySetup').hidden = !!receivers.length;
  $('relayState').textContent = receivers.length ?
    'Приёмник iOS готов. Завершите привязку в exteraGram и проверьте доставку.' :
    'Получайте сигналы о сообщениях без имени и текста.';
  const list = $('relayList');
  list.replaceChildren();
  for (const { id, reg } of receivers) {
    const button = document.createElement('button');
    button.className = 'secondary';
    button.textContent = 'Удалить приёмник ' + id;
    button.onclick = () => remove(id, reg);
    list.append(button);
  }
  if (receivers.length) stats();
}

async function registration(id) {
  // The scope contains only the short display fingerprint. Each account gets
  // a different Apple endpoint, so updating one never replaces another's topics.
  const scope = base + id + '/';
  const reg = await navigator.serviceWorker.register('./simple/sw.js', { scope, updateViaCache: 'none' });
  if (reg.scope !== scope || !reg.pushManager) throw Error('worker');
  if (reg.active?.state !== 'activated') {
    const candidate = reg.installing || reg.waiting || reg.active;
    if (!candidate) throw Error('worker');
    await new Promise((resolve, reject) => {
      const stop = setTimeout(() => finish(false), 15000);
      function finish(ok) {
        clearTimeout(stop);
        candidate.removeEventListener('statechange', check);
        if (ok) resolve(); else reject(Error('worker'));
      }
      function check() {
        if (candidate.state === 'activated') finish(true);
        if (candidate.state === 'redundant') finish(false);
      }
      candidate.addEventListener('statechange', check);
      check();
    });
  }
  return reg;
}

async function start() {
  if (busy) return;
  lock(true);
  clear();
  error();
  try {
    if (!isSecureContext || !('Notification' in window) || !navigator.serviceWorker || !crypto.subtle) throw Error('worker');
    const all = await navigator.serviceWorker.getRegistrations();
    const available = [];
    for (const reg of all) {
      if (!reg.scope.startsWith(base)) continue;
      const match = /^([0-9A-F]{8})\/$/.exec(reg.scope.slice(base.length));
      if (!match || !reg.pushManager) continue;
      const sub = await reg.pushManager.getSubscription().catch(() => null);
      if (sub && (!sub.expirationTime || sub.expirationTime > Date.now())) available.push({ id: match[1], reg });
    }
    receivers = available;
    home();
    if (Notification.permission === 'denied') throw Error('permission');
  } catch (e) {
    $('relayRetry').hidden = false;
    $('relayState').textContent = 'Приёмник недоступен';
    error(e.message === 'permission' ? describe(e) : 'Откройте exteraPush с экрана «Домой» на iOS 16.4 или новее. Для альтернативного приёма в exteraGram есть приложение ntfy.');
  } finally { lock(false); }
}

async function read(text) {
  if (busy) return;
  lock(true);
  clear();
  error();
  try {
    const parsed = parseCode(text);
    const reg = await registration(parsed.id);
    pair = { ...parsed, reg };
    $('relayState').textContent = 'Разрешите уведомления для этого канала.';
    $('relayFingerprint').textContent = parsed.id;
    $('relayStats').hidden = $('relayTools').hidden = $('relaySetup').hidden = true;
    $('relayConfirm').hidden = false;
    $('relayTools').open = false;
    expiry = setTimeout(() => {
      home();
      error('Срок кода истёк. Скопируйте новый код в exteraGram.');
    }, 600000);
  } catch (e) {
    $('relayManual').open = true;
    error(describe(e));
  } finally { lock(false); }
}

async function connect() {
  if (!pair || busy) return;
  const attempt = generation;
  const current = pair;
  lock(true);
  error();
  try {
    // subscribe must be the first async operation in the user's tap handler on iOS.
    const sub = await current.reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: bytes(relayKey, 65) });
    if (attempt !== generation) return;
    const result = await simpleResponse(current, sub);
    if (attempt !== generation) return;
    answer = result.text;
    pair = undefined;
    $('relayConfirm').hidden = true;
    $('relayGenerated').hidden = false;
    $('relayCheck').textContent = result.fingerprint;
    $('relayState').textContent = 'Ответ для exteraGram готов';
  } catch (e) {
    if (attempt !== generation) return;
    home();
    error(describe(e));
  } finally { lock(false); }
}

async function remove(id, reg) {
  if (busy || !confirm('Удалить приёмник ' + id + ' в exteraPush?')) return;
  lock(true);
  error();
  try {
    const sub = await reg.pushManager.getSubscription();
    if (sub && !await sub.unsubscribe() && await reg.pushManager.getSubscription()) throw Error('unsubscribe');
    await reg.unregister();
    receivers = receivers.filter(item => item.id !== id);
    if (!receivers.length) await deliveryStats('clear', 'simple').catch(() => {});
    home();
    $('relayState').textContent = 'Приёмник ' + id + ' удалён.';
  } catch { error('Не удалось удалить приёмник. Проверьте соединение и повторите.'); }
  finally { lock(false); }
}

$('relayPaste').onclick = async () => {
  try { await read(await navigator.clipboard.readText()); }
  catch {
    $('relayManual').open = true;
    $('relayCode').focus();
    error('Зажмите поле и выберите «Вставить».');
  }
};
$('relayRead').onclick = () => read($('relayCode').value);
$('relayConnect').onclick = connect;
$('relayCancel').onclick = home;
$('relayRetry').onclick = $('relayReset').onclick = start;
$('relayCopy').onclick = async () => {
  if (!answer) return;
  const attempt = generation;
  try {
    await navigator.clipboard.writeText(answer);
    if (generation !== attempt) return;
    $('relayCopy').textContent = 'Ответ скопирован';
    error();
  } catch {
    if (generation !== attempt) return;
    $('relayAnswer').hidden = false;
    $('relayAnswer').value = answer;
    $('relayAnswer').focus();
    $('relayAnswer').select();
    error('Выделите весь зашифрованный ответ и нажмите «Скопировать».');
  }
  $('relayBack').hidden = false;
  $('relayReset').textContent = 'Перейти к проверке доставки';
};
$('relayAdd').onclick = () => {
  $('relayTools').open = false;
  $('relaySetup').hidden = false;
  $('relayPaste').focus();
};

if ((navigator.standalone || matchMedia('(display-mode: standalone)').matches) && window.top === window.self) {
  navigator.serviceWorker?.addEventListener('message', e => {
    if (e.data !== 'simple-delivery') return;
    if (answer && !$('relayBack').hidden) start(); else stats();
  });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) $('relayCode').value = '';
    else if (answer && !$('relayBack').hidden) start();
    else if (receivers.length) stats();
  });
  start();
}
