"""Check the source tree and distribution format without Godot or the large download."""

import re
import stat
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import build_macos
import harbour


class ProjectTests(unittest.TestCase):
    def test_credits_travel_with_the_game(self):
        manifest = harbour.load_manifest()
        extra = manifest["extra"]
        self.assertIn(".gdignore", extra)
        for name in ("harbour.jsonl", "skyline.jsonl", "water.wkb", "README.md"):
            self.assertIn("Geography/" + name, extra)
        for file in [ROOT / "LICENSE", ROOT / "THIRD_PARTY_NOTICES.md", *(ROOT / "licenses").glob("*.txt")]:
            spec = extra["Credits/" + file.relative_to(ROOT).as_posix()]
            with file.open("rb") as stream:
                harbour.check_stream(stream, file.name, spec)

    def test_runtime_resources(self):
        # The raw world is read next to the PCK. Every other literal res://
        # reference must be present in the pack, including shader includes.
        files = set(build_macos.source_files(harbour.GAME))
        self.assertIn("project.godot", files)
        for name in files:
            if Path(name).suffix not in {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".godot"}:
                continue
            text = (harbour.GAME / name).read_text(encoding="utf-8")
            for path in re.findall(r"""["']res://([^"'\n]+)["']""", text):
                if path != "Harbour":
                    self.assertIn(path, files, f"{name} references a resource missing from the app")

    def test_resource_ids(self):
        seen = {}
        for name in build_macos.source_files(harbour.GAME):
            if name.endswith((".gd", ".gdshader", ".gdshaderinc")):
                uid = (harbour.GAME / (name + ".uid")).read_text(encoding="utf-8").strip()
                self.assertRegex(uid, r"^uid://[a-z0-9]+$")
                self.assertNotIn(uid, seen, name)
                seen[uid] = name

    def test_readme_links(self):
        for page in [ROOT / "README.md", ROOT / "THIRD_PARTY_NOTICES.md", *(ROOT / "docs").glob("*.md")]:
            for url in re.findall(r"\]\(([^)]+)\)", page.read_text(encoding="utf-8")):
                if url.startswith(("https://", "#")):
                    continue
                path = (page.parent / url.split("#")[0]).resolve()
                self.assertTrue(path.is_relative_to(ROOT) and path.exists(), f"{page.name} links to {url}")


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.app = Path(work.name) / "Tideway.app"
        self.destination = self.app.with_suffix(".zip")
        self.binary = self.app / "Contents/MacOS/Tideway"
        self.data = self.app / "Contents/Resources/Harbour/.gdignore"
        self.binary.parent.mkdir(parents=True)
        self.data.parent.mkdir(parents=True)
        self.binary.write_bytes(b"program")
        self.data.touch()

    def test_permissions_and_layout(self):
        (self.app / ".DS_Store").touch()
        (self.data.parent / "._image.png").touch()
        build_macos.archive_bundle(self.app, self.destination)
        with zipfile.ZipFile(self.destination) as bundle:
            self.assertEqual(len(bundle.namelist()), 2)
            for path, mode in ((self.binary, 0o755), (self.data, 0o644)):
                info = bundle.getinfo(path.relative_to(self.app.parent).as_posix())
                self.assertEqual(info.external_attr >> 16, stat.S_IFREG | mode)
                self.assertEqual(bundle.read(info), path.read_bytes())

    def test_existing_archive_is_preserved(self):
        self.destination.write_bytes(b"previous")
        with self.assertRaises(harbour.PackError):
            build_macos.archive_bundle(self.app, self.destination)
        self.assertEqual(self.destination.read_bytes(), b"previous")

    def test_rejects_symbolic_links(self):
        try:
            (self.app / "link").symlink_to(self.binary)
        except (NotImplementedError, OSError):
            self.skipTest("Symbolic links are unavailable")
        with self.assertRaises(harbour.PackError):
            build_macos.archive_bundle(self.app, self.destination)
        self.assertFalse(self.destination.exists())


if __name__ == "__main__":
    unittest.main()
