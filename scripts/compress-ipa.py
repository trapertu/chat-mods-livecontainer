from copy import copy
from pathlib import Path
import shutil
import sys
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile


if len(sys.argv) != 3:
    sys.exit("Usage: python3 scripts/compress-ipa.py INPUT_IPA OUTPUT_IPA")

source, destination = map(Path, sys.argv[1:])
if source.resolve() == destination.resolve():
    sys.exit("Use a different path for the output IPA.")

with ZipFile(source) as original, ZipFile(destination, "w") as compressed:
    compressed.comment = original.comment
    expected = []
    for entry in original.infolist():
        expected.append((entry.filename, entry.file_size, entry.CRC, entry.external_attr))
        target = copy(entry)
        target.compress_type = ZIP_STORED if entry.is_dir() else ZIP_DEFLATED
        with original.open(entry) as reader, compressed.open(target, "w") as writer:
            shutil.copyfileobj(reader, writer, 1024 * 1024)

with ZipFile(destination) as compressed:
    actual = [
        (entry.filename, entry.file_size, entry.CRC, entry.external_attr)
        for entry in compressed.infolist()
    ]
    if actual != expected or compressed.testzip() is not None:
        sys.exit("The compressed IPA failed content verification.")

print(f"Verified package: {source.stat().st_size:,} -> {destination.stat().st_size:,} bytes")
