"""Exercise the release installer in a temporary project, without a network connection."""

import hashlib
import json
import stat
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import build_macos
import harbour
import pack_harbour


def spec(data):
    return {"size": len(data), "sha256": hashlib.sha256(data).hexdigest()}


class HarbourPackTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.output = self.root / "Harbour"
        self.zip = self.root / "Tideway-Harbour-1.0.0.zip"
        self.files = {"wake.bin": b"sea", "Credits/LICENSE": b"notice", ".gdignore": b""}
        self.manifest = {
            "version": "1.0.0",
            "archive": self.zip.name,
            "files": {"wake.bin": spec(b"sea")},
            "extra": {"Credits/LICENSE": spec(b"notice"), ".gdignore": spec(b"")},
        }
        self.archive()
        (self.root / "project.godot").write_text('config/version="1.0.0"\n')

    def archive(self, extra=None):
        with zipfile.ZipFile(self.zip, "w") as pack:
            for name, data in self.files.items():
                pack.writestr("Harbour/" + name, data)
            if extra:
                extra(pack)
        for field, value in spec(self.zip.read_bytes()).items():
            self.manifest["archive_" + field] = value
        (self.root / "assets.json").write_text(json.dumps(self.manifest))

    def install(self):
        harbour.install(self.zip, self.output, harbour.load_manifest(self.root))

    def reject(self):
        with self.assertRaises(harbour.PackError):
            self.install()
        self.assertFalse(self.output.exists())
        self.assertFalse(list(self.root.glob(".harbour-*")))

    def test_install_twice_and_verify(self):
        self.install()
        self.install()
        harbour.verify(self.output, self.manifest)
        self.assertEqual((self.output / "Credits/LICENSE").read_bytes(), b"notice")

    def test_existing_changes_are_preserved(self):
        self.install()
        current = self.output / "wake.bin"
        current.write_bytes(b"mod")
        with self.assertRaises(harbour.PackError):
            self.install()
        self.assertEqual(current.read_bytes(), b"mod")

    def test_archive_checksum(self):
        data = self.zip.read_bytes()
        self.zip.write_bytes(data[:-1] + bytes([data[-1] ^ 1]))
        self.reject()

    def test_member_checksum(self):
        self.files["wake.bin"] = b"bad"
        self.archive()
        self.reject()

    def test_missing_and_duplicate_members(self):
        del self.files["Credits/LICENSE"]
        self.archive()
        self.reject()
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            self.archive(lambda pack: pack.writestr("Harbour/wake.bin", b"sea"))
        self.reject()

    def test_path_traversal(self):
        self.archive(lambda pack: pack.writestr("Harbour/../../outside", b"bad"))
        self.reject()
        self.assertFalse((self.root / "outside").exists())
        self.manifest["files"]["../outside"] = spec(b"bad")
        self.archive()
        self.reject()

    def test_symlink_member(self):
        del self.files["wake.bin"]
        link = zipfile.ZipInfo("Harbour/wake.bin")
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        self.archive(lambda pack: pack.writestr(link, b"sea"))
        self.reject()

    def test_wrong_version(self):
        (self.root / "project.godot").write_text('config/version="1.0.1"\n')
        self.reject()

    def test_rebuild_edited_pack(self):
        self.install()
        with tempfile.TemporaryDirectory() as scratch:
            output = Path(scratch) / "custom release"
            edited = b"new wave shape"
            (self.output / "wake.bin").write_bytes(edited)
            (self.output / "local-only.txt").write_text("not part of the game")
            updated = pack_harbour.package(self.root, output, "1.0.1")
            self.assertEqual(updated["archive"], "Tideway-Harbour-1.0.1.zip")
            self.assertEqual(updated["files"]["wake.bin"], spec(edited))
            self.assertEqual(updated["extra"], self.manifest["extra"])
            self.assertEqual(self.manifest, harbour.load_manifest(self.root))
            self.assertEqual(json.loads((output / "assets.json").read_text()), updated)
            installed = Path(scratch) / "Harbour"
            harbour.install(output / updated["archive"], installed, updated)
            harbour.verify(installed, updated)
            self.assertFalse((installed / "local-only.txt").exists())
            self.assertEqual((installed / "wake.bin").read_bytes(), edited)
            with self.assertRaises(harbour.PackError):
                pack_harbour.package(self.root, output)
            self.assertEqual(json.loads((output / "assets.json").read_text()), updated)

    def test_rebuild_validation(self):
        self.install()
        with tempfile.TemporaryDirectory() as scratch:
            output = Path(scratch) / "release"
            with self.assertRaises(harbour.PackError):
                pack_harbour.package(self.root, output, "../example")
            with self.assertRaises(harbour.PackError):
                pack_harbour.package(self.root, self.root / "new")
            (self.output / "Credits/LICENSE").unlink()
            with self.assertRaises(harbour.PackError):
                pack_harbour.package(self.root, output)
            self.assertFalse(output.exists())
            self.assertFalse(list(Path(scratch).iterdir()))

    def test_rebuild_rejects_linked_inputs(self):
        self.install()
        with tempfile.TemporaryDirectory() as scratch:
            output = Path(scratch) / "release"
            source = self.output / "wake.bin"
            source.unlink()
            try:
                source.symlink_to(self.zip)
            except (NotImplementedError, OSError):
                self.skipTest("Symbolic links are unavailable")
            with self.assertRaises(harbour.PackError):
                pack_harbour.package(self.root, output)
            self.assertFalse(output.exists())

    def test_invalid_structure(self):
        for name in ("nested/wake.bin", "WAKE.BIN", "../other.bin"):
            self.manifest["files"][name] = spec(b"sea")
            self.archive()
            with self.assertRaises(harbour.PackError):
                harbour.load_manifest(self.root)
            del self.manifest["files"][name]
        del self.manifest["extra"][".gdignore"]
        self.archive()
        with self.assertRaises(harbour.PackError):
            harbour.load_manifest(self.root)

    def test_copy_release_files(self):
        self.install()
        (self.output / "play.trace").write_text("local")
        destination = self.root / "Resources" / "Harbour"
        with patch.object(harbour, "GAME", self.root):
            with patch.object(build_macos.subprocess, "run") as copy:
                copy.return_value.returncode = 1
                build_macos.copy_data(destination, self.manifest)
        harbour.verify(destination, self.manifest)
        self.assertFalse((destination / "play.trace").exists())
        (self.output / "wake.bin").write_bytes(b"edit")
        self.assertEqual((destination / "wake.bin").read_bytes(), b"sea")

    @unittest.skipUnless(sys.platform == "darwin", "macOS copy tool")
    def test_macos_copy_command(self):
        self.install()
        destination = self.root / "Resources" / "Harbour"
        # The native copy command can fall back to a regular copy on other volumes.
        with patch.object(harbour, "GAME", self.root):
            with patch.object(build_macos.shutil, "copyfile", side_effect=AssertionError("cp failed")):
                build_macos.copy_data(destination, self.manifest)
        harbour.verify(destination, self.manifest)
        (self.output / "wake.bin").write_bytes(b"edit")
        self.assertEqual((destination / "wake.bin").read_bytes(), b"sea")

    def test_origin(self):
        for origin in ("git@github.com:crew/harbour.git", "https://github.com/crew/harbour/",
                       "ssh://git@github.com/crew/harbour.git"):
            with patch.object(subprocess, "check_output", return_value=origin):
                self.assertEqual(harbour.repository(), "crew/harbour")
        with patch.object(subprocess, "check_output", return_value="https://example.org/crew/harbour"):
            with self.assertRaises(harbour.PackError):
                harbour.repository()
        with self.assertRaises(harbour.PackError):
            harbour.repository("owner/repo/../other")

    def test_fetch_from_release(self):
        with patch("urllib.request.build_opener") as opener:
            opener.return_value.open.return_value = self.zip.open("rb")
            harbour.fetch("crew/harbour", self.output, self.manifest)
            opener.return_value.open.assert_called_once_with(
                f"https://github.com/crew/harbour/releases/download/v1.0.0/{self.zip.name}",
                timeout=90,
            )
        harbour.verify(self.output, self.manifest)


if __name__ == "__main__":
    unittest.main()
