#!/usr/bin/env python3
"""Build a locally signed Apple Silicon app from Godot 4.5.1 and its export template."""

import argparse
import collections
import hashlib
import os
import plistlib
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

import harbour

TOOLS = Path(__file__).resolve().parent
TEMPLATE = (
    Path.home() / "Library/Application Support/Godot/export_templates/4.5.1.stable/macos.zip"
)
XCODE_LIPO = Path("/Applications/Xcode.app/Contents/Developer/Toolchains") / "XcodeDefault.xctoolchain/usr/bin/lipo"
RUNTIME = "macos_template.app/Contents/MacOS/godot_macos_release.universal"
RUNTIME_SHA256 = "3bdfef756b735361fb3000832faa68f6c7bc2ddd0a03d61e9d2981f63f14469a"
ROOT_FILES = (
    "project.godot", "assets.json", "harbour.png", "start.tscn", "race.tscn",
    "start.gd", "assets.gd", "harbour.gd", "film.gd", "tideway.gd",
)


def run(*args):
    subprocess.run(args, check=True)


def source_files(game):
    """Only game resources go in the PCK, regardless of other working files."""
    paths = [game / name for name in ROOT_FILES]
    for folder, extensions in (("scripts", (".gd",)), ("shaders", (".gdshader", ".gdshaderinc"))):
        for path in (game / folder).rglob("*"):
            parts = path.relative_to(game).parts
            if path.suffix in extensions and not any(s.startswith(".") for s in parts):
                paths.append(path)
    for path in sorted(paths):
        name = path.relative_to(game).as_posix()
        harbour.require(path.is_file() and path.resolve() == path and "\n" not in name,
                        f"Missing or invalid project file {name}.")
        yield name


def copy_data(folder, manifest):
    # Copy only verified release files. On APFS, try a copy-on-write clone.
    groups = collections.defaultdict(list)
    for file in harbour.entries(manifest):
        groups[Path(file).parent].append(harbour.GAME / "Harbour" / file)
    for directory, files in groups.items():
        target = folder / directory
        target.mkdir(parents=True, exist_ok=True)
        clone = subprocess.run(
            ["/bin/cp", "-c", *files, target], stderr=subprocess.DEVNULL,
        )
        if clone.returncode:
            for source in files:
                shutil.copyfile(source, target / source.name)
        for source in files:
            (target / source.name).chmod(0o644)
    harbour.verify(folder, manifest)


def write_plists(contents, version):
    info = {
        "CFBundleDevelopmentRegion": "en",
        "CFBundleDisplayName": "Tideway",
        "CFBundleExecutable": "Tideway",
        "CFBundleIconFile": "icon.icns",
        "CFBundleIdentifier": "local.tideway.harbour",
        "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleName": "Tideway",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": version,
        "CFBundleSupportedPlatforms": ["MacOSX"],
        "CFBundleVersion": "9",
        "LSApplicationCategoryType": "public.app-category.sports-games",
        "NSHighResolutionCapable": True,
        "NSHumanReadableCopyright": "© 2026 Peike Li",
        "NSPrincipalClass": "NSApplication",
    }
    privacy = {
        "NSPrivacyTracking": False,
        "NSPrivacyTrackingDomains": [],
        "NSPrivacyCollectedDataTypes": [],
    }
    app_info = contents / "Info.plist"
    manifest = contents / "Resources/PrivacyInfo.xcprivacy"
    app_info.write_bytes(plistlib.dumps(info))
    manifest.write_bytes(plistlib.dumps(privacy))
    run("plutil", "-lint", app_info, manifest)


def assemble(app, editor, template, manifest):
    work = app.parent
    contents = app / "Contents"
    resources = contents / "Resources"
    executable = contents / "MacOS/Tideway"
    resources.mkdir(parents=True)
    executable.parent.mkdir()
    runtime = work / "godot_macos_release.universal"
    with zipfile.ZipFile(template) as archive:
        with archive.open(RUNTIME) as src, runtime.open("xb") as dst:
            shutil.copyfileobj(src, dst)
    with runtime.open("rb") as file:
        digest = hashlib.sha256()
        for chunk in iter(lambda: file.read(harbour.CHUNK), b""):
            digest.update(chunk)
        harbour.require(digest.hexdigest() == RUNTIME_SHA256,
                        "Expected the official Godot 4.5.1 macOS release runtime.")
    # The system shim can point at an uninstalled Command Line Tools tree.
    # Prefer the full Xcode tool in that case without changing xcode-select.
    lipo = shutil.which("lipo")
    if lipo in (None, "/usr/bin/lipo") and XCODE_LIPO.is_file():
        lipo = str(XCODE_LIPO)
    harbour.require(lipo, "Install Xcode or the Command Line Tools to provide lipo.")
    run(lipo, runtime, "-thin", "arm64", "-output", executable)
    executable.chmod(0o755)
    shutil.copyfile(TOOLS / "icon.icns", resources / "icon.icns")
    write_plists(contents, manifest["version"])

    files = work / "sources.txt"
    classes = work / "classes.cfg"
    files.write_text("\n".join(source_files(harbour.GAME)) + "\n", encoding="utf-8")
    classes.write_text("list=Array[Dictionary]([])\n", encoding="utf-8")
    run(editor, "--headless", "--log-file", work / "pack.log", "--path", harbour.GAME,
        "--script", TOOLS / "pack.gd", "--", resources / "Tideway.pck", files, classes)
    harbour.require((resources / "Tideway.pck").is_file(), "No resource pack was written.")
    copy_data(resources / "Harbour", manifest)
    run("codesign", "--force", "--sign", "-", app)
    run("codesign", "--verify", "--deep", "--strict", app)


def archive_bundle(app, destination):
    """Keep the executable bit and the signed resource layout, without Finder metadata."""
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent, prefix=".build-") as work:
        pending = Path(work) / destination.name
        with zipfile.ZipFile(pending, "x", allowZip64=False) as bundle:
            for source in sorted(app.rglob("*")):
                harbour.require(not source.is_symlink(), "Unexpected link inside the application.")
                if source.is_dir() or source.name == ".DS_Store" or source.name.startswith("._"):
                    continue
                harbour.require(source.is_file(), "Unexpected file type inside the application.")
                info = zipfile.ZipInfo.from_file(source, source.relative_to(app.parent).as_posix())
                info.create_system = 3
                mode = 0o755 if source.parent.name == "MacOS" else 0o644
                info.external_attr = (stat.S_IFREG | mode) << 16
                if source.suffix.lower() not in (".jpg", ".png", ".mp3", ".icns"):
                    info.compress_type = zipfile.ZIP_DEFLATED
                with bundle.open(info, "w") as target, source.open("rb") as data:
                    shutil.copyfileobj(data, target, harbour.CHUNK)
        harbour.require(not os.path.lexists(destination), "The archive path is now in use.")
        pending.rename(destination)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="a new path ending in .app")
    parser.add_argument("--godot", type=Path, default=Path("/Applications/Godot.app/Contents/MacOS/Godot"))
    parser.add_argument("--template", type=Path, default=TEMPLATE, help="path to the installed macos.zip")
    parser.add_argument("--archive", type=Path, help="also create a new ZIP for distribution")
    args = parser.parse_args()
    output = args.output.expanduser().absolute()
    editor = args.godot.expanduser().resolve()
    template = args.template.expanduser().resolve()
    try:
        harbour.require(sys.platform == "darwin", "Build the macOS app on a Mac.")
        harbour.require(output.suffix == ".app" and not os.path.lexists(output),
                        "Choose a new, unused path ending in .app.")
        archive = args.archive.expanduser().absolute() if args.archive else None
        if archive:
            harbour.require(archive.suffix == ".zip" and not os.path.lexists(archive)
                            and output.resolve() not in archive.resolve().parents,
                            "Choose an unused .zip path outside the app.")
        harbour.require(template.is_file(), "Install the Godot 4.5.1 export templates or pass --template.")
        version = subprocess.check_output([editor, "--version"], text=True)
        harbour.require(version.startswith("4.5.1.stable"), "Use Godot 4.5.1 stable.")
        manifest = harbour.load_manifest()
        harbour.verify(harbour.GAME / "Harbour", manifest)
        output.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=output.parent, prefix=".build-") as scratch:
            app = Path(scratch) / output.name
            assemble(app, editor, template, manifest)
            harbour.require(not os.path.lexists(output), "The target path is now in use.")
            app.rename(output)
        if archive:
            archive_bundle(output, archive)
            print(f"Archived {archive}.")
    except (harbour.PackError, OSError, ValueError, KeyError, subprocess.CalledProcessError,
            zipfile.BadZipFile, zipfile.LargeZipFile) as exc:
        parser.error(str(exc))
    print(f"Built {output}. Signed locally for Apple Silicon.")


if __name__ == "__main__":
    main()
