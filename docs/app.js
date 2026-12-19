import { bytes, sender, subscriptionData, makeResponse } from './pairing.js';

const $ = id => document.getElementById(id);
let registration, subscription, response, expiry;
let checking = false;
let pairing = 0;
const installed = navigator.standalone || matchMedia('(display-mode: standalone)').matches;

function status(title, detail, action, color = '') {
  $('dot').dataset.state = color;
  $('state').textContent = title;
  $('detail').textContent = detail;
  $('enable').hidden = action !== 'enable';
  $('retry').hidden = action !== 'retry';
  $('connected').hidden = action !== 'connected';
}

function clearResponse() {
  pairing++;
  clearTimeout(expiry);
  response = undefined;
  $('code').value = $('fallback').value = $('fingerprint').textContent = $('message').textContent = '';
  $('fallback').hidden = $('back').hidden = $('generated').hidden = true;
  $('instructions').hidden = false;
  $('copy').textContent = 'Скопировать ответ';
}

function denied() {
  clearResponse();
  status('Уведомления выключены', 'Откройте «Настройки → Уведомления → exteraPush» на iPhone и разрешите уведомления. Затем вернитесь сюда.', 'retry', 'error');
}

async function stats() {
  try {
    const data = await deliveryStats();
    $('storage').hidden = true;
    $('last').textContent = data.last ? new Date(data.last).toLocaleString('ru-RU', {
      day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit'
    }) : 'Пока нет';
    $('count').textContent = String(data.count);
    return data.count;
  } catch {
    $('storage').hidden = false;
    $('last').textContent = $('count').textContent = '—';
    return 0;
  }
}

async function displaySubscription(next) {
  if (next && next.expirationTime && next.expirationTime <= Date.now()) {
    await next.unsubscribe();
    next = null;
  }
  if (!next) {
    subscription = undefined;
    clearResponse();
    status('Включите уведомления', 'Разрешите баннеры для exteraPush, затем привяжите подписку к своему аккаунту в exteraGram.', 'enable');
    return;
  }
  try {
    subscriptionData(next);
  } catch {
    subscription = undefined;
    clearResponse();
    status('Подписка не подходит', 'Для подключения нужен адрес Web Push от Apple. Откройте эту страницу с экрана «Домой» на iPhone или iPad. Если подписка устарела, удалите веб-приложение и добавьте заново.', 'retry', 'error');
    return;
  }
  const changed = !subscription || subscription.endpoint !== next.endpoint;
  if (changed) clearResponse();
  subscription = next;
  const count = await stats();
  if (changed) $('pair').open = !count;
  status(count ? 'Уведомления получены' : 'Подписка iOS готова', count ?
    'Уведомления приходили на это устройство. Время последнего события указано ниже.' :
    'Привяжите подписку к своему аккаунту. Если уже сделали это, дождитесь первого сообщения.',
  'connected', 'ok');
  const area = $('connected');
  area.insertBefore(count ? $('stats') : $('pair'), area.firstElementChild);
}

async function refresh() {
  if (checking) return;
  checking = true;
  try {
    if (!isSecureContext || !('serviceWorker' in navigator) || !('Notification' in window) || !crypto.subtle) {
      status('Web Push недоступен', 'Убедитесь, что на устройстве установлена iOS или iPadOS 16.4 или новее. Добавьте страницу на экран «Домой» из Safari.', 'retry', 'error');
      return;
    }
    if (!registration) {
      const expected = new URL('./', location.href).href;
      const worker = await navigator.serviceWorker.register('./sw.js', { scope: './', updateViaCache: 'none' });
      if (worker.scope !== expected) throw new Error('scope');
      // A reopened Home Screen app can still be controlled by the previous
      // worker. Check once per launch, without delaying pairing or requiring
      // a network connection to show the last delivery.
      if (worker.active && !worker.installing && navigator.onLine) {
        worker.update().catch(() => {});
      }
      registration = await Promise.race([navigator.serviceWorker.ready,
        new Promise((_, reject) => setTimeout(() => reject(new Error('worker')), 15000))]);
      if (registration.scope !== expected || !registration.pushManager) {
        registration = undefined;
        throw new Error('scope');
      }
    }
    if (Notification.permission === 'denied') return denied();
    await displaySubscription(await registration.pushManager.getSubscription());
  } catch {
    status('Не удалось проверить подписку', 'Проверьте интернет и запустите exteraPush с экрана «Домой».', 'retry', 'error');
  } finally { checking = false; }
}

$('enable').onclick = async () => {
  if (!registration || checking) return;
  checking = true;
  $('enable').disabled = true;
  try {
    // Safari requires subscribe() directly in a user gesture, before any await.
    const next = await registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: bytes(sender, 65) });
    await deliveryStats('clear').catch(() => {});
    await displaySubscription(next);
  } catch (error) {
    if (Notification.permission === 'denied') return denied();
    const reason = error.name === 'NotAllowedError' ? 'Подтвердите разрешение iOS.' :
      error.name === 'InvalidStateError' ? 'Удалите старое веб-приложение и добавьте его заново.' :
      'Проверьте соединение и попробуйте ещё раз.';
    status('Не удалось включить Web Push', reason, 'enable', 'error');
  } finally { checking = false; $('enable').disabled = false; }
};

async function prepare(text) {
  clearResponse();
  const attempt = pairing;
  try {
    if (!text || text.length > 64) throw new Error('code');
    const result = await makeResponse(text, subscription);
    if (attempt !== pairing) return;
    response = result.text;
    $('fingerprint').textContent = result.fingerprint;
    $('generated').hidden = false;
    $('instructions').hidden = true;
    expiry = setTimeout(clearResponse, 600000);
  } catch {
    if (attempt !== pairing) return;
    $('manual').open = true;
    $('message').textContent = 'Скопируйте свежий код Web Push из exteraGram. Он начинается с EXW1. Код входа из Telegram здесь не нужен.';
  }
}

$('paste').onclick = async () => {
  try {
    const value = await navigator.clipboard.readText();
    await prepare(value);
  } catch {
    $('manual').open = true;
    $('message').textContent = 'Зажмите поле и выберите «Вставить». Затем нажмите «Подготовить ответ».';
    $('code').focus();
  }
};
$('create').onclick = () => prepare($('code').value);
$('copy').onclick = async () => {
  if (!response) return;
  try {
    await navigator.clipboard.writeText(response);
    $('copy').textContent = 'Ответ скопирован';
    $('message').textContent = '';
  } catch {
    $('fallback').hidden = false;
    $('fallback').value = response;
    $('fallback').focus();
    $('fallback').select();
    $('message').textContent = 'Выделите весь зашифрованный ответ и нажмите «Скопировать».';
  }
  $('back').hidden = false;
};
$('test').onclick = async () => {
  try {
    await registration.showNotification('exteraGram · Локальный тест', {
      body: 'Баннеры работают. Доставка из Telegram проверяется отдельно.', icon: './touch.png'
    });
    $('testResult').textContent = 'iOS приняла запрос на локальный баннер. Счётчик доставки не изменился.';
  } catch {
    $('testResult').textContent = 'Проверьте разрешение на уведомления для exteraPush.';
  }
};
$('remove').onclick = async () => {
  if (!subscription || !confirm('Удалить подписку на этом устройстве? Чтобы вернуть уведомления, потребуется новая привязка.')) return;
  try {
    if (!await subscription.unsubscribe() && await registration.pushManager.getSubscription()) throw new Error('remove');
    await deliveryStats('clear').catch(() => {});
    $('tools').open = false;
    $('testResult').textContent = '';
    await displaySubscription(null);
  } catch {
    $('testResult').textContent = 'Не удалось отключить подписку. Проверьте интернет и повторите.';
  }
};
$('reset').onclick = clearResponse;
$('retry').onclick = refresh;
if (installed && window.top === window.self) {
  $('install').hidden = true;
  $('standalone').hidden = false;
  navigator.serviceWorker?.addEventListener('message', event => {
    if (event.data === 'delivery') refresh();
  });
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) refresh();
    else $('code').value = '';
  });
  refresh();
}
