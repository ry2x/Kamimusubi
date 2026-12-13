import os
from pathlib import Path
import subprocess
import tempfile
import unittest


REPO = Path(__file__).resolve().parents[1]
CLI = REPO / "packaging" / "kamimusubi" / "kamimusubi"
TEMPLATE = REPO / "config.json.template"


class ConfigCliTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.home = self.base / "home"
        self.xdg = self.base / "xdg config"
        self.home.mkdir()
        self.env = {
            "PATH": os.defpath,
            "HOME": str(self.home),
            "XDG_RUNTIME_DIR": str(self.base / "runtime"),
            "KAMIMUSUBI_DIR": str(REPO),
        }

    def init_config(self, **overrides):
        return subprocess.run(
            [CLI, "init-config"],
            cwd=self.base,
            env=self.env | overrides,
            capture_output=True,
            check=True,
            text=True,
            timeout=5,
        ).stdout

    def test_home_default(self):
        config = self.home / ".config" / "kamimusubi" / "config.json"
        self.assertEqual(self.init_config(), f"Created config: {config}\n")
        self.assertEqual(config.read_bytes(), TEMPLATE.read_bytes())

    def test_xdg_config_home(self):
        config = self.xdg / "kamimusubi" / "config.json"
        self.init_config(XDG_CONFIG_HOME=str(self.xdg), KAMIMUSUBI_CONFIG="")
        self.assertEqual(config.read_bytes(), TEMPLATE.read_bytes())
        self.assertFalse((self.home / ".config").exists())

    def test_config_override(self):
        config = self.base / "custom location" / "nested" / "settings.json"
        self.init_config(XDG_CONFIG_HOME=str(self.xdg), KAMIMUSUBI_CONFIG=str(config))
        self.assertEqual(config.read_bytes(), TEMPLATE.read_bytes())
        self.assertFalse(self.xdg.exists())
        self.assertFalse((self.home / ".config").exists())

    def test_existing_relative_config_override(self):
        config = self.base / "settings.json"
        config.write_text('{"brightnessBackend":"brightnessctl"}\n')
        output = self.init_config(KAMIMUSUBI_CONFIG=config.name)
        self.assertEqual(output, "Config already exists: settings.json\n")
        self.assertEqual(config.read_text(), '{"brightnessBackend":"brightnessctl"}\n')

    def test_dangling_config_symlink(self):
        target = self.base / "absent.json"
        config = self.base / "settings.json"
        config.symlink_to(target)
        output = self.init_config(KAMIMUSUBI_CONFIG=str(config))
        self.assertEqual(output, f"Config already exists: {config}\n")
        self.assertEqual(config.readlink(), target)
        self.assertFalse(target.exists())
