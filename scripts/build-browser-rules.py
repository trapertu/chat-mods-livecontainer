"""Convert the portable host and simple selector subset of EasyList to WebKit data.

Run this script with the path to a checkout of the exact revision below. It
performs no network operations. Normal app builds use the committed plist.
"""
import argparse
import hashlib
from pathlib import Path
import plistlib
import re
import subprocess

REVISION = "dd08856e9375427c5f0e0d57b274d807d8f3dcac"
ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "branding" / "ExteraBrowserRules.plist"
NETWORK = (
    "easylist/easylist_adservers.txt",
    "easyprivacy/easyprivacy_trackingservers.txt",
    "easyprivacy/easyprivacy_trackingservers_general.txt",
    "easyprivacy/easyprivacy_trackingservers_international.txt",
    "easyprivacy/easyprivacy_trackingservers_thirdparty.txt",
    "easyprivacy/easyprivacy_trackingservers_mining.txt",
)
ALLOW = (
    "easylist/easylist_allowlist.txt",
    "easylist/easylist_allowlist_dimensions.txt",
    "easylist/easylist_allowlist_general_hide.txt",
    "easyprivacy/easyprivacy_allowlist.txt",
    "easyprivacy/easyprivacy_allowlist_international.txt",
)
COSMETIC = "easylist/easylist_general_hide.txt"
DOMAIN = re.compile(r"[a-z0-9](?:[-a-z0-9]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[-a-z0-9]{0,61}[a-z0-9])?)+")
NETWORK_RULE = re.compile(r"\|\|([a-z0-9.-]{4,253})\^(?:\$third-party)?")
SIMPLE_SELECTOR = re.compile(r"##([.#][a-zA-Z_][a-zA-Z0-9_-]{1,79})")
AD_NAME = re.compile(r"(?:^|[-_])(?:ads?|advertisements?|adverts?|adserver|adslot|adunit|adzone|adcontainer|adsense|adbanner|bannerads?)(?:[-_0-9]|$)", re.I)


def convert(network_lines, exception_lines, cosmetic_lines):
    hosts = set()
    for line in network_lines:
        match = NETWORK_RULE.fullmatch(line)
        if not match:
            continue
        host = match[1]
        if DOMAIN.fullmatch(host) and host.rsplit(".", 1)[-1].isalpha():
            hosts.add(host)
    exceptions = set()
    allowed_selectors = set()
    for line in exception_lines:
        if line.startswith("@@||"):
            host = re.split(r"[/^?:$*]", line[4:], maxsplit=1)[0].strip(".").lower()
            if DOMAIN.fullmatch(host):
                exceptions.add(host)
        if "#@#" in line:
            allowed_selectors.add(line.split("#@#", 1)[1])
    # If an upstream rule exempts even part of a host, keep that host
    # available. Otherwise a domain-only conversion can break video and login.
    for host in exceptions:
        parts = host.split(".")
        for i in range(len(parts) - 1):
            hosts.discard(".".join(parts[i:]))
    compact = []
    for host in sorted(hosts):
        parts = host.split(".")
        if not any(".".join(parts[i:]) in hosts or ".".join(parts[i:]) in exceptions for i in range(1, len(parts) - 1)):
            compact.append(host)
    selectors = set()
    for line in cosmetic_lines:
        match = SIMPLE_SELECTOR.fullmatch(line)
        if match and match[1] not in allowed_selectors and AD_NAME.search(match[1][1:]):
            selectors.add(match[1])
    return compact, sorted(selectors)


def make_rules(checkout):
    def git(*args):
        return subprocess.check_output(["git", "-C", str(checkout), *args])
    if git("rev-parse", "HEAD").decode("ascii").strip() != REVISION:
        raise ValueError(f"Expected easylist/easylist at {REVISION}")

    def read(paths):
        for path in paths:
            yield from git("show", f"HEAD:{path}").decode("utf-8-sig").splitlines()

    domains, selectors = convert(read(NETWORK), read(ALLOW), read([COSMETIC]))
    if not (20000 < len(domains) <= 60000 and 100 < len(selectors) < 15000):
        raise ValueError("Unexpected filter size")
    version = hashlib.sha256("\n".join(domains + selectors).encode("ascii")).hexdigest()[:16]
    return {"revision": REVISION, "version": version, "domains": domains, "selectors": selectors}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("checkout", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    rules = make_rules(args.checkout)
    output = plistlib.dumps(rules, fmt=plistlib.FMT_BINARY, sort_keys=True)
    if args.check:
        if output != OUTPUT.read_bytes():
            raise SystemExit("Committed rules do not match the pinned sources")
    else:
        OUTPUT.write_bytes(output)
    print(f"{len(rules['domains'])} third-party domains, {len(rules['selectors'])} simple selectors, {len(output)} bytes, {rules['version']}")


if __name__ == "__main__":
    main()
