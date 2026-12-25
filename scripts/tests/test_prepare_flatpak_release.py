#!/usr/bin/env python3
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at http://mozilla.org/MPL/2.0/.

import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest
from contextlib import redirect_stdout
from io import StringIO

SCRIPT_PATH = Path(__file__).resolve().parents[1] / "prepare-flatpak-release.py"
SCRIPT_SPEC = importlib.util.spec_from_file_location(
    "prepare_flatpak_release", SCRIPT_PATH
)
if SCRIPT_SPEC is None or SCRIPT_SPEC.loader is None:
    raise ImportError(f"Could not load release script from {SCRIPT_PATH}")
flatpak_release = importlib.util.module_from_spec(SCRIPT_SPEC)
SCRIPT_SPEC.loader.exec_module(flatpak_release)


class PrepareFlatpakReleaseTests(unittest.TestCase):
    def test_get_sha256sum_returns_digest_for_file(self) -> None:
        payload = b"offline flatpak release test"
        with tempfile.TemporaryDirectory() as tmp_str:
            archive = Path(tmp_str) / "archive.tar.xz"
            archive.write_bytes(payload)

            actual = flatpak_release.get_sha256sum(archive)

        self.assertEqual(actual, hashlib.sha256(payload).hexdigest())

    def test_get_sha256sum_exits_one_for_missing_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            missing_archive = Path(tmp_str) / "missing.tar.xz"
            output = StringIO()

            with redirect_stdout(output):
                with self.assertRaises(SystemExit) as raised:
                    flatpak_release.get_sha256sum(missing_archive)

        self.assertEqual(raised.exception.code, 1)
        self.assertIn("not found", output.getvalue())

    def test_build_template_replaces_all_release_values(self) -> None:
        template = (
            "version={version}\n"
            "linux={linux_sha256}\n"
            "linux_aarch64={linux_aarch64_sha256}\n"
            "flatpak={flatpak_sha256}\n"
        )
        output = StringIO()

        with redirect_stdout(output):
            result = flatpak_release.build_template(
                template,
                linux_sha256="linux-hash",
                flatpak_sha256="flatpak-hash",
                version="1.2.3",
                linux_aarch64_sha256="arm64-hash",
            )

        self.assertEqual(
            result,
            "version=1.2.3\n"
            "linux=linux-hash\n"
            "linux_aarch64=arm64-hash\n"
            "flatpak=flatpak-hash\n",
        )

    def test_get_template_reads_flatpak_template_from_directory(self) -> None:
        template_text = "app-id: {version}\n"
        with tempfile.TemporaryDirectory() as tmp_str:
            template_path = Path(tmp_str) / f"{flatpak_release.FLATID}.yml.template"
            template_path.write_text(template_text, encoding="utf-8")
            output = StringIO()

            with redirect_stdout(output):
                result = flatpak_release.get_template(tmp_str)

        self.assertEqual(result, template_text)

    def test_get_template_exits_one_for_missing_template(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            output = StringIO()

            with redirect_stdout(output):
                with self.assertRaises(SystemExit) as raised:
                    flatpak_release.get_template(tmp_str)

        self.assertEqual(raised.exception.code, 1)
        self.assertIn("not found", output.getvalue())


if __name__ == "__main__":
    unittest.main()
