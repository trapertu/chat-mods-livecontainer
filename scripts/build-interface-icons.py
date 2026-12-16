#!/usr/bin/env python3
"""Compile the exteraGram Solar and Remix VectorDrawables into template masks.

Usage: python scripts/build-interface-icons.py <exteraGram repository>
Requires Node with sharp 0.34.5. The generated plist is committed for reproducible iOS builds.
"""
import base64
import collections
import io
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile
from xml.sax.saxutils import quoteattr

REVISION = "b4d852f48f2734a0bee1a74a0939be621612262a"
ROOT = Path(__file__).resolve().parents[1]
SOURCE = "TMessagesProj/src/main/"
FAMILIES = ("solar", "remix")
ANDROID = "{http://schemas.android.com/apk/res/android}"


def draw(element):
    def value(key, default=""):
        return element.get(ANDROID + key, default)

    if element.tag == "group":
        sx, sy = float(value("scaleX", "1")), float(value("scaleY", "1"))
        dx = float(value("translateX", "0")) + float(value("pivotX", "0")) * (1 - sx)
        dy = float(value("translateY", "0")) + float(value("pivotY", "0")) * (1 - sy)
        return f'<g transform="translate({dx} {dy}) scale({sx} {sy})">' + "".join(map(draw, element)) + "</g>"
    if element.tag != "path":
        raise ValueError(f"Unexpected drawable element {element.tag}")
    # iOS tints these as template images. Preserve the paths, holes, strokes and partial alpha.
    attrs = {
        "d": value("pathData"),
        "fill": "#fff" if value("fillColor") else "none",
        "fill-opacity": value("fillAlpha", "1"),
        "fill-rule": "evenodd" if value("fillType") == "evenOdd" else "nonzero",
    }
    if value("strokeColor"):
        attrs.update({
            "stroke": "#fff", "stroke-width": value("strokeWidth", "1"),
            "stroke-opacity": value("strokeAlpha", "1"),
            "stroke-linecap": value("strokeLineCap", "butt"),
            "stroke-linejoin": value("strokeLineJoin", "miter"),
        })
    return "<path " + " ".join(key + "=" + quoteattr(val) for key, val in attrs.items()) + "/>"


def vector(raw):
    root = ET.fromstring(raw)
    width = float(root.attrib[ANDROID + "viewportWidth"])
    height = float(root.attrib[ANDROID + "viewportHeight"])
    if root.tag != "vector" or not 0 < width < 1000 or not 0 < height < 1000:
        raise ValueError("Invalid drawable viewport")
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="84" height="84" viewBox="0 0 {width} {height}">' + "".join(map(draw, root)) + "</svg>"


RENDER = r"""
const sharp = require("sharp");
const all = JSON.parse(require("fs").readFileSync(0, "utf8"));
(async () => {
    const result = {};
    for (const [key, svg] of Object.entries(all)) {
        const image = sharp(Buffer.from(svg)).ensureAlpha();
        const { data, info } = await image.raw().toBuffer({ resolveWithObject: true });
        let ink = 0;
        for (let i = 3; i < data.length; i += 4) if (data[i] !== 0) ink++;
        if (info.width !== 84 || info.height !== 84 || ink === 0) throw new Error("Empty icon " + key);
        result[key] = (await image.png({ compressionLevel: 9, adaptiveFiltering: true }).toBuffer()).toString("base64");
    }
    process.stdout.write(JSON.stringify(result));
})().catch(err => { console.error(err); process.exitCode = 1; });
"""


def compile_catalog(checkout):
    def git(*args):
        return subprocess.check_output(["git", "-C", str(checkout), *args])

    raw = git("archive", "--format=zip", REVISION, *(SOURCE + f"res-{name}/drawable" for name in FAMILIES),
              SOURCE + "res/drawable/menu_day_mode_solar.xml")
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        vectors = {Path(key).stem: vector(archive.read(key)) for key in sorted(archive.namelist()) if key.endswith(".xml")}
    kotlin = git("show", REVISION + ":" + SOURCE + "java/com/exteragram/messenger/icons/BaseIconPacks.kt").decode()
    aliases = collections.defaultdict(dict)
    for logical, actual in re.findall(r"put\(R\.drawable\.(\w+), R\.drawable\.(\w+)\)", kotlin):
        family = actual.rsplit("_", 1)[-1]
        if family in FAMILIES:
            if actual not in vectors:
                raise ValueError(f"Missing drawable {actual}")
            aliases[family][logical] = actual
    if len(vectors) != 997 or any(len(aliases[key]) < 600 for key in FAMILIES):
        raise ValueError("Incomplete Android icon catalog")
    json_bytes = subprocess.run(["node", "-e", RENDER], cwd=ROOT, input=json.dumps(vectors).encode(),
                                check=True, stdout=subprocess.PIPE).stdout
    icons = {key: base64.b64decode(value) for key, value in json.loads(json_bytes).items()}
    assert icons.keys() == vectors.keys()
    return {"revision": REVISION, "masks": icons, "aliases": dict(aliases)}


if __name__ == "__main__":
    catalog = compile_catalog(Path(sys.argv[1]).resolve())
    data = plistlib.dumps(catalog, fmt=plistlib.FMT_BINARY, sort_keys=True)
    (ROOT / "branding" / "ExteraInterfaceIcons.plist").write_bytes(data)
    print("Compiled", len(catalog["masks"]), "template masks,", len(data), "bytes")

