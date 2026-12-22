#!/usr/bin/env python3
"""Package edited Harbour assets and a matching manifest without modifying the project."""

import argparse
import hashlib
import json
import os
import re
import stat
import tempfile
import zipfile
from pathlib import Path

import harbour

# Pin archive metadata so identical builds with the same compressor are reproducible.
ARCHIVE_TIME = (2026, 12, 22, 0, 0, 0)


def measure(source, target=None):
    digest = hashlib.sha256()
    size = 0
    with source.open("rb") as stream:
        for block in iter(lambda: stream.read(harbour.CHUNK), b""):
            size += len(block)
            digest.update(block)
            if target is not None:
                target.write(block)
    return {"size": size, "sha256": digest.hexdigest()}


def package(game, output, version=None):
    manifest = harbour.load_manifest(game)
    folder = game / "Harbour"
    if version is None:
        version = manifest["version"]
    harbour.require(re.fullmatch(harbour.VERSION, version), "Expected a version such as 1.2.3.")
    harbour.require(not os.path.lexists(output) and game.resolve() not in output.resolve().parents,
                    "Choose a new output directory outside the Godot project.")
    manifest["version"] = version
    manifest["archive"] = f"Tideway-Harbour-{version}.zip"
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent, prefix=".build-") as temp:
        stage = Path(temp) / "release"
        stage.mkdir()
        archive = stage / manifest["archive"]
        # Read the explicit list. Extra saves, notes and exports cannot enter a release.
        with zipfile.ZipFile(archive, "x", allowZip64=False) as pack:
            for name, spec in sorted(harbour.entries(manifest).items()):
                source = harbour.local_file(folder, name)
                info = zipfile.ZipInfo("Harbour/" + name, ARCHIVE_TIME)
                info.create_system = 3
                info.external_attr = (stat.S_IFREG | 0o644) << 16
                if source.suffix.lower() not in (".jpg", ".png", ".mp3"):
                    info.compress_type = zipfile.ZIP_DEFLATED
                with pack.open(info, "w") as target:
                    spec.update(measure(source, target))
        # A source that changed during compression must be packaged again.
        harbour.verify(folder, manifest)
        stats = measure(archive)
        harbour.require(stats["size"] < 2**31, "The archive exceeds the GitHub release asset limit.")
        manifest["archive_size"] = stats["size"]
        manifest["archive_sha256"] = stats["sha256"]
        (stage / "assets.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        harbour.require(not os.path.lexists(output), "The output path is now in use.")
        stage.rename(output)
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="a new directory for the ZIP and assets.json")
    parser.add_argument("--version", help="target version in X.Y.Z form, defaults to the project version")
    args = parser.parse_args()
    output = args.output.expanduser().absolute()
    try:
        manifest = package(harbour.GAME, output, args.version)
    except (harbour.PackError, OSError, ValueError, TypeError, KeyError, zipfile.LargeZipFile) as exc:
        parser.error(str(exc))
    print(f"Wrote {manifest['archive']} and assets.json to {output}.")
    print(f"SHA-256  {manifest['archive_sha256']}")
    print("Review the new manifest before copying it into game/.")


if __name__ == "__main__":
    main()
