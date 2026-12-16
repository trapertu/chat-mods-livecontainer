import hashlib
import importlib.util
from pathlib import Path
import plistlib
import re
import unittest

root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("browser_rules", root / "scripts" / "build-browser-rules.py")
rules = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rules)


class BrowserRulesTests(unittest.TestCase):
    def test_only_simple_third_party_hosts(self):
        hosts, _ = rules.convert([
            "||ad.example^", "||ad.example^$third-party", "||sub.ad.example^",
            "||b.tracker.example^$third-party", "||bad..example^", "||-ad.example^",
            "||foo.example/path^", "||foo.example^$important", "||x.example^$domain=page.example",
            "||*.adserver.example^", "||one.example^$script", "||localhost^", "||127.0.0.1^",
            "||a.b.c.123^", "||a.example^$redirect=empty", "||" + "x" * 64 + ".example^",
            "@@||except.example^", "! ||comment.example^", "||hello.example^" + "\n",
        ], [], [])
        self.assertEqual(hosts, ["ad.example", "b.tracker.example"])

    def test_keep_exempt_hosts_and_parents(self):
        hosts, selectors = rules.convert([
            "||tracker.example^", "||sub.cdn.example^", "||asset.example^",
            "||sub.asset.example^", "||other.example^",
        ], [
            "@@||media.tracker.example/playlist.js$script", "@@||cdn.example^$image",
            "@@||asset.example^", "news.example#@#.ad-test",
        ], ["##.ad-test", "###ad-top"])
        self.assertEqual(hosts, ["other.example"])
        self.assertEqual(selectors, ["#ad-top"])

    def test_no_procedural_selectors_or_scriptlets(self):
        _, selectors = rules.convert([], [], [
            "##.ad-leaderboard", "##.ad-leaderboard", "###ads_1", "##.advertisement",
            "##.read", "##.story", "##article", "##.ad a", "##.ad-test:has(.x)", "##.header",
            "example.org##.ads", "##+js(foo)", "##.ad{}body{}", "##.ad[data-test]",
            '##.ad","selector":"body', "##.ad,.article", "##.ad-" + "x" * 80,
        ])
        self.assertEqual(selectors, ["#ads_1", ".ad-leaderboard", ".advertisement"])

    def test_app_resource_is_consistent(self):
        data = rules.OUTPUT.read_bytes()
        self.assertLessEqual(len(data), 5_000_000)
        resource = plistlib.loads(data)
        self.assertEqual(set(resource), {"version", "revision", "domains", "selectors"})
        self.assertEqual(resource["revision"], rules.REVISION)
        domains, selectors = resource["domains"], resource["selectors"]
        self.assertTrue(20000 < len(domains) <= 60000)
        self.assertTrue(100 < len(selectors) < 15000)
        self.assertEqual(domains, sorted(set(domains)))
        self.assertEqual(selectors, sorted(set(selectors)))
        for host in domains:
            self.assertTrue(rules.DOMAIN.fullmatch(host) and 4 <= len(host) <= 253, host)
        for selector in selectors:
            self.assertTrue(rules.SIMPLE_SELECTOR.fullmatch("##" + selector), selector)
        self.assertIn(".ad-leaderboard", selectors)
        self.assertTrue({".article", ".content", "#story", ".banner", "#main"}.isdisjoint(selectors))
        self.assertTrue({"telegram.org", "t.me", "example.org", "apple.com"}.isdisjoint(domains))
        payload = "\n".join(domains + selectors).encode("ascii")
        self.assertEqual(resource["version"], hashlib.sha256(payload).hexdigest()[:16])

    def test_network_filter_matches_only_domain_boundary(self):
        expression = re.compile(r"^https?://([^/:?#]+[.])?tracker[.]example[/:]")
        for url in ["https://tracker.example/a", "http://cdn.track.tracker.example:8080/a"]:
            self.assertIsNotNone(expression.search(url), url)
        for url in ["https://nottracker.example/a", "https://tracker.example.org/a",
                    "https://article.example/track.tracker.example/a",
                    "https://article.example/?x=.tracker.example/a", "file://tracker.example/a"]:
            self.assertIsNone(expression.search(url), url)

