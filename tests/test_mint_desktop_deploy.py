import os
import platform
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
COMMAND = ROOT / "scripts/apply-mint-desktop"
IS_MINT = platform.freedesktop_os_release().get("ID") == "linuxmint"
PERSONAL_SETTINGS = (
    ".ssh/config",
    ".config/Code/User/settings.json",
    ".config/alacritty/alacritty.toml",
    ".config/autostart/nm-applet.desktop",
    ".config/ghostty/config",
    ".config/rofi/config.rasi",
    ".config/xfce4/helpers.rc",
)


class MintDesktopDeploy(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.home = Path(self.temporary.name) / "home"
        self.home.mkdir()
        self.state = Path(self.temporary.name) / "state"
        self.environment = dict(os.environ, HOME=str(self.home), XDG_STATE_HOME=str(self.state))

    def write_personal_files(self):
        for path in PERSONAL_SETTINGS:
            target = self.home / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("keep\n")

    def run_deploy(self, *arguments):
        return subprocess.run(
            ["bash", str(COMMAND), *arguments],
            env=self.environment,
            cwd=self.temporary.name,
            capture_output=True,
            text=True,
        )

    def test_preview_lists_desktop_files_and_keeps_home_untouched(self):
        self.write_personal_files()
        before = sorted(self.home.rglob("*"))

        result = self.run_deploy()

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for expected in (
            ".config/alacritty/croissant.toml",
            ".config/i3/config",
            ".config/autostart/i3.desktop",
            ".config/quickshell/croissant/components/Panel.qml",
            ".config/theme/greeter.png",
            ".config/rofi/croissant.rasi",
            ".local/scripts/i3-workspace-panel-watchdog",
        ):
            self.assertIn(f"create {expected}\n", result.stdout)
        self.assertEqual(sorted(self.home.rglob("*")), before)
        self.assertFalse(self.state.exists())
        for path in (*PERSONAL_SETTINGS, ".local/scripts/ssh"):
            self.assertNotIn(path, result.stdout)

    def test_preview_blocks_paths_that_redirect_outside_the_desktop(self):
        ssh_directory = self.home / ".ssh"
        ssh_directory.mkdir()
        sentinel = ssh_directory / "config"
        sentinel.write_text("keep\n")
        config_directory = self.home / ".config"
        config_directory.mkdir()
        (config_directory / "i3").symlink_to(ssh_directory, target_is_directory=True)

        result = self.run_deploy("--dry-run")

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("symlink", result.stderr)
        self.assertIn(".config/i3", result.stderr)
        self.assertEqual(sentinel.read_text(), "keep\n")
        self.assertFalse(self.state.exists())

    @unittest.skipIf(IS_MINT, "non-Mint host required")
    def test_apply_refuses_to_write_on_other_distributions(self):
        result = self.run_deploy("--apply")

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Linux Mint", result.stderr)
        self.assertEqual(list(self.home.iterdir()), [])
        self.assertFalse(self.state.exists())

    @unittest.skipUnless(IS_MINT, "Linux Mint required for --apply")
    def test_apply_copies_mint_i3_and_preserves_personal_settings(self):
        self.write_personal_files()

        result = self.run_deploy("--apply")

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        i3_config = ROOT / "home/mint-xfce/.config/i3/config"
        self.assertEqual((self.home / ".config/i3/config").read_bytes(), i3_config.read_bytes())
        for path in PERSONAL_SETTINGS:
            self.assertEqual((self.home / path).read_text(), "keep\n")
        self.assertTrue(self.state.joinpath("dotfiles/deployed-files/mint-xfce").is_file())


if __name__ == "__main__":
    unittest.main()
