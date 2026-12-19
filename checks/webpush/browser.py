"""Local-only UI check. Uses a real service worker and WebCrypto, with a synthetic PushSubscription."""
from contextlib import contextmanager
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import subprocess
import sys
import threading
from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[2]


class LocalHandler(SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


@contextmanager
def local_site():
    httpd = ThreadingHTTPServer(("127.0.0.1", 0), partial(LocalHandler, directory=ROOT / "docs"))
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    try:
        yield f"http://127.0.0.1:{httpd.server_port}/"
    finally:
        httpd.shutdown()
        httpd.server_close()


MOCK = r"""
Object.defineProperty(navigator, 'standalone', {value: true});
Object.defineProperty(window, 'Notification', {value: {permission: 'default'}, configurable: true});
window.testState = { events: [], clip: '', sends: 0, sub: null };
const test = window.testState;
const fixture = window.fixture = FIXTURE;
const managers = new Map();
function manager(scope) {
  if (managers.has(scope)) return managers.get(scope);
  let subscription;
  const instance = {
    async getSubscription() { return subscription; },
    async subscribe(options) {
        if (!options.userVisibleOnly || options.applicationServerKey.byteLength !== 65) throw Error('options');
        Notification.permission = 'granted';
        test.sends++;
        subscription = { endpoint: fixture.token.endpoint, options,
            toJSON() { return fixture.token; },
            async unsubscribe() { subscription = null; return true; }
        };
        return subscription;
    }
  };
  managers.set(scope, instance);
  return instance;
}
Object.defineProperty(ServiceWorkerRegistration.prototype, 'pushManager', { get() { return manager(this.scope); } });
ServiceWorkerRegistration.prototype.showNotification = async (title, args) => { test.events.push(title); };
Object.defineProperty(navigator, 'clipboard', {value:{
    async readText() { if (test.deny) throw Error(); return test.clip; },
    async writeText(value) { if (test.deny) throw Error(); test.clip=value; }
}});
"""


def check(browser, engine, base, out, fixture):
    errors, requests = [], []
    def new_page(width, theme, standalone):
        context = browser.new_context(viewport={"width": width, "height": 844}, color_scheme=theme, locale="ru-RU")
        if standalone:
            context.add_init_script(script=MOCK.replace("FIXTURE", json.dumps(fixture)))
        page = context.new_page()
        page.on("pageerror", lambda exc: errors.append(str(exc)))
        page.on("request", lambda request: requests.append(request.url))
        page.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
        page.set_default_timeout(12000)
        page.goto(base, wait_until="load")
        return page

    def snapshot(page, name):
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth"), name
        # Playwright's WebKit screenshot helper briefly injects an inline style.
        # Keep the app's strict CSP, and allow exactly that refusal during capture.
        before = len(errors)
        page.screenshot(path=out / f"{engine}-{name}.png", full_page=True, caret="initial")
        if engine == "webkit" and len(errors) == before + 1 and errors[-1].startswith("Refused to apply a stylesheet"):
            errors.pop()

    for width, theme in [(390, "light"), (320, "dark")]:
        page = new_page(width, theme, False)
        expect(page.locator("#install")).to_be_visible()
        expect(page.locator("#standalone")).to_be_hidden()
        snapshot(page, "install-" + theme)
        page.context.close()

    page = new_page(390, "light", True)
    at = page.locator
    try:
        expect(at("#relayPaste")).to_be_visible()
        snapshot(page, "simple")
        # A regular Telegram Web code cannot pair the ntfy receiver.
        page.evaluate("testState.clip = window.fixture.code")
        at("#relayPaste").click()
        expect(at("#relayError")).to_contain_text("EXS2.")
        page.evaluate("testState.clip = 'EXS2.7C11EE53.' + window.fixture.code.slice(5)")
        at("#relayPaste").click()
        expect(at("#relayFingerprint")).to_have_text("7C11EE53")
        assert page.evaluate("testState.sends") == 0
        snapshot(page, "simple-approve")
        at("#relayConnect").click()
        expect(at("#relayCheck")).to_have_text(fixture["fingerprint"])
        at("#relayCopy").click()
        expect(at("#relayBack")).to_be_visible()
        assert page.evaluate("testState.clip.startsWith('EXN2.') && !testState.clip.includes(fixture.token.endpoint) && !testState.clip.includes(fixture.token.keys.auth)")
        snapshot(page, "simple-answer")
        at("#relayReset").click()
        expect(at("#relayStats")).to_be_visible()
        page.evaluate("deliveryStats('probe','simple')")
        page.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
        expect(at("#relayTest")).not_to_have_text("Пока нет")
        expect(at("#relayCount")).to_have_text("0")
        page.evaluate("deliveryStats('record','simple')")
        page.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
        expect(at("#relayCount")).to_have_text("1")
        page.emulate_media(color_scheme="dark")
        page.set_viewport_size({"width": 320, "height": 700})
        snapshot(page, "simple-received")
        at("#relayTools > summary").click()
        at("#relayAdd").click()
        page.evaluate("testState.deny = true")
        at("#relayPaste").click()
        at("#relayCode").fill("EXS2.0657DABB." + fixture["code"][5:])
        at("#relayRead").click()
        expect(at("#relayFingerprint")).to_have_text("0657DABB")
        at("#relayConnect").click()
        at("#relayCopy").click()
        expect(at("#relayAnswer")).to_be_visible()
        assert at("#relayAnswer").input_value().startswith("EXN2.")
        at("#relayReset").click()
        expect(at("#relayList button")).to_have_count(2)
        at("#relayTools > summary").click()
        page.on("dialog", lambda dialog: dialog.accept())
        at("#relayList button").first.click()
        expect(at("#relayList button")).to_have_count(1)
        expect(at("#relayCount")).to_have_text("1")
        at("#relayList button").first.click()
        expect(at("#relayPaste")).to_be_visible()
        assert page.evaluate("deliveryStats('read','simple').then(x=>x.count)") == 0
        assert page.evaluate("deliveryStats().then(x=>x.count)") == 0
        assert page.evaluate("testState.sends") == 2
        page.evaluate("testState.deny = false; testState.sends = 0; testState.clip = ''")
        page.emulate_media(color_scheme="light")
        page.set_viewport_size({"width": 390, "height": 844})
        at("#directMode > summary").click()
        expect(at("#enable")).to_be_visible()
        snapshot(page, "enable")
        at("#enable").click()
        expect(at("#paste")).to_be_visible()
        snapshot(page, "pair")
        at("#paste").click()
        expect(at("#message")).to_contain_text("EXW1.")
        page.evaluate("testState.clip = window.fixture.code")
        at("#paste").click()
        expect(at("#fingerprint")).to_have_text(fixture["fingerprint"])
        at("#copy").click()
        expect(at("#back")).to_be_visible()
        assert page.evaluate("testState.clip.startsWith('EXR1.') && !testState.clip.includes(fixture.token.endpoint)")
        snapshot(page, "copied")
        at("#reset").click()
        page.evaluate("testState.deny = true")
        at("#paste").click()
        expect(at("#code")).to_be_visible()
        at("#code").fill(fixture["code"])
        at("#create").click()
        at("#copy").click()
        expect(at("#fallback")).to_be_visible()
        assert at("#fallback").input_value().startswith("EXR1.")
        assert at("#code").input_value() == ""
        at("#reset").click()
        at("#tools > summary").click()
        at("#test").click()
        expect(at("#testResult")).to_contain_text("локальный")
        assert page.evaluate("testState.events.length === 1 && testState.sends === 1")
        expect(at("#count")).to_have_text("0")
        assert page.evaluate("localStorage.length + sessionStorage.length") == 0
        # Simulated receipts only. The worker's push callback is independently exercised in pairing.mjs.
        page.evaluate("Promise.all(Array.from({length: 5}, () => deliveryStats('record')))")
        page.evaluate("document.dispatchEvent(new Event('visibilitychange'))")
        expect(at("#count")).to_have_text("5")
        at("#pair").evaluate("el => el.open = false")
        at("#tools").evaluate("el => el.open = false")
        page.emulate_media(color_scheme="dark")
        page.set_viewport_size({"width": 320, "height": 670})
        snapshot(page, "received")
        at("#tools > summary").click()
        at("#remove").click()
        expect(at("#enable")).to_be_visible()
        assert page.evaluate("deliveryStats().then(x=>x.count)") == 0
        page.evaluate("Notification.permission = 'denied'; document.dispatchEvent(new Event('visibilitychange'))")
        expect(at("#state")).to_contain_text("выключены")
        snapshot(page, "denied")
        page.evaluate("Notification.permission = 'default'")
        at("#retry").click()
        expect(at("#enable")).to_be_visible()
        # The installed shell can relaunch with no network after first install.
        page.wait_for_function("navigator.serviceWorker.controller !== null")
        page.context.set_offline(True)
        page.reload(wait_until="load")
        at("#directMode > summary").click()
        expect(at("#enable")).to_be_visible()
    except Exception:
        snapshot(page, "failed")
        print(engine, "state", at("#state").text_content(), "errors", errors[:5], flush=True)
        raise
    finally:
        page.context.close()
    assert all(url.startswith(base) and "?" not in url and "#" not in url and all(k not in url for k in ("EXW1.", "EXR1.", "EXS2.", "EXN2.")) for url in requests)
    assert not errors, errors[:5]
    print(engine, "OK • install, permission, binding, clipboard fallback, local test, stats, revocation, offline launch", flush=True)


if __name__ == "__main__":
    output = Path(sys.argv[1]).resolve()
    output.mkdir(parents=True, exist_ok=True)
    data = json.loads(subprocess.check_output(["node", "checks/webpush/pairing.mjs", "--fixture"], cwd=ROOT))
    with local_site() as url, sync_playwright() as pw:
        for name in sys.argv[2:] or ["webkit", "chromium", "firefox"]:
            session = getattr(pw, name).launch()
            try:
                check(session, name, url, output, data)
            finally:
                session.close()
