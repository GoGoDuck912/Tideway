#!/usr/bin/env python3
"""Install and verify the matching Sydney Harbour archive using Python 3.9+."""

import argparse
import hashlib
import http.client
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
import zipfile
import zlib
from pathlib import Path

GAME = Path(__file__).resolve().parents[1] / "game"
CHUNK = 1024 * 1024
VERSION = r"[0-9]+\.[0-9]+\.[0-9]+"


class PackError(Exception):
    """The pack cannot safely be used with this checkout."""


def require(condition, message):
    if not condition:
        raise PackError(message)


def entries(manifest):
    return {**manifest["files"], **manifest["extra"]}


def load_manifest(game=GAME):
    manifest = json.loads((game / "assets.json").read_text(encoding="utf-8"))
    version = manifest["version"]
    require(re.fullmatch(VERSION, version), "Invalid version.")
    project = (game / "project.godot").read_text(encoding="utf-8").splitlines()
    require(f'config/version="{version}"' in project, "Game and archive versions differ.")
    require(manifest["archive"] == f"Tideway-Harbour-{version}.zip", "Unexpected archive name.")
    require(isinstance(manifest["files"], dict) and manifest["files"], "Missing runtime asset list.")
    require(isinstance(manifest["extra"], dict) and ".gdignore" in manifest["extra"],
            "Missing supplemental asset list or .gdignore.")
    require(not set(manifest["files"]).intersection(manifest["extra"]), "Duplicate file entry.")
    seen = set()
    for name, spec in entries(manifest).items():
        require("/" not in name or name in manifest["extra"], "Runtime files belong at the pack root.")
        for part in name.split("/"):
            require(re.fullmatch(r"[A-Za-z0-9_.-]+", part) and part not in (".", ".."),
                    f"Invalid asset path {name!r}.")
        require(name.lower() not in seen, f"Ambiguous asset path {name!r}.")
        seen.add(name.lower())
        validate_spec(spec)
    validate_spec({"size": manifest["archive_size"], "sha256": manifest["archive_sha256"]})
    return manifest


def validate_spec(spec):
    require(isinstance(spec["size"], int) and spec["size"] >= 0, "Invalid byte count.")
    require(re.fullmatch("[0-9a-f]{64}", spec["sha256"]), "Invalid SHA-256 value.")


def check_stream(stream, name, spec, target=None, progress=False):
    """Read a bounded stream, optionally copying the bytes as they are checked."""
    digest = hashlib.sha256()
    total = 0
    milestone = 10
    while True:
        block = stream.read(CHUNK)
        if not block:
            break
        total += len(block)
        require(total <= spec["size"], f"{name} exceeds the expected size.")
        digest.update(block)
        if target is not None:
            target.write(block)
        if progress and spec["size"] and total * 100 >= milestone * spec["size"]:
            print(f"  {total / spec['size']:.0%}  ({total / 2**20:.0f} MiB)", file=sys.stderr)
            milestone += 10
    require(total == spec["size"], f"{name} is incomplete.")
    require(digest.hexdigest() == spec["sha256"], f"SHA-256 mismatch for {name}.")


def local_file(folder, name):
    """Check every component, including intermediate directories, before opening a pack file."""
    require(folder.is_dir() and not folder.is_symlink(), f"Expected a local folder at {folder}.")
    path = folder
    for part in name.split("/"):
        path /= part
        require(not path.is_symlink(), f"Unexpected symbolic link in {path}.")
    require(path.is_file(), f"Missing {path}.")
    return path


def verify(folder, manifest):
    for name, spec in entries(manifest).items():
        path = local_file(folder, name)
        require(path.stat().st_size == spec["size"], f"Incorrect file size for {name}.")
        with path.open("rb") as stream:
            check_stream(stream, name, spec)


def already_installed(folder, manifest):
    if not os.path.lexists(folder):
        return False
    try:
        verify(folder, manifest)
    except (OSError, PackError) as exc:
        raise PackError(f"{exc}\nMove the existing Harbour folder aside before installing.") from exc
    return True


def unpack(archive, destination, manifest):
    expected = {f"Harbour/{name}": spec for name, spec in entries(manifest).items()}
    members = archive.infolist()
    require(len(members) == len(expected) and set(archive.namelist()) == set(expected),
            "Unexpected, duplicate or missing files in the archive.")
    for item in members:
        name = item.filename
        require(stat.S_IFMT(item.external_attr >> 16) in (0, stat.S_IFREG)
                and not item.is_dir() and not item.flag_bits & 1, f"Invalid member {name}.")
        require(item.file_size == expected[name]["size"], f"Incorrect size for {name}.")
        out = destination / name
        out.parent.mkdir(parents=True, exist_ok=True)
        with archive.open(item) as stream, out.open("xb") as target:
            check_stream(stream, name, expected[name], target)


def archive_spec(manifest):
    return {"size": manifest["archive_size"], "sha256": manifest["archive_sha256"]}


def install(source, folder, manifest):
    if already_installed(folder, manifest):
        return
    require(source.is_file(), f"Archive not found at {source}.")
    with source.open("rb") as stream:
        check_stream(stream, source.name, archive_spec(manifest))
        stream.seek(0)
        # Stay on the project volume. An interrupted install cannot leave a
        # partially extracted world where the game looks for the data.
        with tempfile.TemporaryDirectory(dir=folder.parent, prefix=".harbour-") as scratch:
            stage = Path(scratch)
            (stage / ".gdignore").touch()
            with zipfile.ZipFile(stream) as archive:
                unpack(archive, stage, manifest)
            require(not os.path.lexists(folder), "An installation appeared while extracting.")
            (stage / "Harbour").rename(folder)


REPOSITORY = r"[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+"


def repository(override=None):
    if override:
        name = override
    else:
        try:
            origin = subprocess.check_output(
                ["git", "remote", "get-url", "origin"], cwd=GAME.parent,
                text=True, stderr=subprocess.DEVNULL,
            ).strip().rstrip("/")
        except (OSError, subprocess.CalledProcessError):
            origin = ""
        match = re.fullmatch(
            rf"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)({REPOSITORY})",
            origin,
        )
        require(match, "No public GitHub origin found. Specify --repo OWNER/REPOSITORY or use install.")
        name = match.group(1).removesuffix(".git")
    require(re.fullmatch(REPOSITORY, name) and name.split("/")[1] not in (".", ".."),
            "Use a GitHub repository name in OWNER/REPOSITORY form.")
    return name


class SecureRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        require(urllib.parse.urlsplit(newurl).scheme == "https", "Expected an HTTPS redirect.")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def fetch(repo, folder, manifest):
    if already_installed(folder, manifest):
        return
    name = manifest["archive"]
    url = f"https://github.com/{repository(repo)}/releases/download/v{manifest['version']}/{name}"
    print(f"Downloading {name} ({manifest['archive_size'] / 2**20:.0f} MiB)", flush=True)
    with tempfile.TemporaryDirectory(dir=folder.parent, prefix=".harbour-") as scratch:
        file = Path(scratch) / name
        opener = urllib.request.build_opener(SecureRedirect())
        with opener.open(url, timeout=90) as response, file.open("xb") as target:
            check_stream(response, name, archive_spec(manifest), target, progress=sys.stderr.isatty())
        print("Verifying and installing Sydney Harbour…", flush=True)
        install(file, folder, manifest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    local = commands.add_parser("install", help="verify and install a local release ZIP")
    local.add_argument("archive", type=Path)
    remote = commands.add_parser("fetch", help="download and install the matching GitHub release")
    remote.add_argument("--repo", metavar="OWNER/REPOSITORY", help="defaults to the GitHub origin")
    commands.add_parser("verify", help="check every installed file against the manifest")
    args = parser.parse_args()
    folder = GAME / "Harbour"
    try:
        manifest = load_manifest()
        if args.command == "verify":
            verify(folder, manifest)
        elif args.command == "install":
            install(args.archive.expanduser(), folder, manifest)
        else:
            fetch(args.repo, folder, manifest)
    except KeyboardInterrupt:
        print("Cancelled.", file=sys.stderr)
        return 130
    except (PackError, OSError, ValueError, KeyError, TypeError, EOFError, http.client.HTTPException,
            zipfile.BadZipFile, zlib.error) as exc:
        print(f"Harbour check failed. {exc}", file=sys.stderr)
        return 1
    print(f"Tideway {manifest['version']} ready. Verified {len(entries(manifest))} files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
