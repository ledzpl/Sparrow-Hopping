"""Check bootstrap authentication without downloading model files."""
import hashlib
import io
import os
import sys
import tempfile
import unittest
import urllib.error
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

from scripts import fetch_models


class FetchModelsTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.speaker = "community-1/config.yaml"
        self.files = {fetch_models.ASR_FILE: b"public", self.speaker: b"gated"}
        hashes = {name: hashlib.sha256(data).hexdigest() for name, data in self.files.items()}
        self.enterContext(patch.object(fetch_models, "PINNED", hashes))
        self.enterContext(patch.dict(os.environ))
        os.environ.pop("HF_TOKEN", None)
        self.open = self.enterContext(patch("urllib.request.build_opener")).return_value.open
        self.enterContext(redirect_stdout(io.StringIO()))

    def fetch(self, *args):
        with patch.object(sys, "argv", ["fetch_models.py", str(self.root), *args]):
            fetch_models.main()

    def test_missing_token_stops_before_any_download(self):
        with self.assertRaisesRegex(SystemExit, "HF_TOKEN이 필요합니다") as error:
            self.fetch()
        self.assertIn("--models-from", str(error.exception))
        self.assertIn(fetch_models.SPEAKER_PAGE, str(error.exception))
        self.open.assert_not_called()

    def test_copied_and_cached_models_need_no_token(self):
        source = self.root / "local models"
        for name, data in self.files.items():
            (source / name).parent.mkdir(parents=True, exist_ok=True)
            (source / name).write_bytes(data)
        self.fetch("--models-from", str(source))
        self.fetch()
        self.open.assert_not_called()
        for name, data in self.files.items():
            self.assertEqual((self.root / name).read_bytes(), data)

    def test_only_public_model_missing_needs_no_token(self):
        cached = self.root / self.speaker
        cached.parent.mkdir()
        cached.write_bytes(self.files[self.speaker])
        self.open.return_value = io.BytesIO(b"public")
        self.fetch()
        self.open.assert_called_once()
        self.assertIsNone(self.open.call_args.args[0].get_header("Authorization"))

    def test_rejected_token_gives_guidance_without_printing_token(self):
        os.environ["HF_TOKEN"] = "test-secret"
        for code in (401, 403):
            with self.subTest(code=code):
                self.open.side_effect = urllib.error.HTTPError("url", code, "denied", {}, None)
                with self.assertRaisesRegex(SystemExit, f"HTTP {code}") as error:
                    self.fetch()
                self.assertIn("HF_TOKEN", str(error.exception))
                self.assertNotIn("test-secret", str(error.exception))

    def test_only_speaker_request_gets_token(self):
        os.environ["HF_TOKEN"] = "test-secret"
        self.open.side_effect = [io.BytesIO(b"gated"), io.BytesIO(b"public")]
        self.fetch()
        speaker, public = [call.args[0] for call in self.open.call_args_list]
        self.assertEqual(speaker.get_header("Authorization"), "Bearer test-secret")
        self.assertIsNone(public.get_header("Authorization"))
