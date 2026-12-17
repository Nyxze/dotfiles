import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "home/common/.local/scripts/croissant-bookmarks"


class BookmarkTests(unittest.TestCase):
    def run_in(self, home):
        env = {k: v for k, v in os.environ.items() if k != "XDG_CONFIG_HOME"}
        env["HOME"] = str(home)
        return subprocess.run(["sh", str(SCRIPT)], env=env, check=True)

    def test_places_follow_the_home_directory_and_skip_missing_ones(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "someone-else"
            (home / "Documents").mkdir(parents=True)
            (home / "stuff/dotfiles").mkdir(parents=True)
            config = home / ".config/croissant"
            config.mkdir(parents=True)
            (config / "bookmarks").write_text("# comment\nDocuments\nProjects\nstuff/dotfiles\n")
            self.run_in(home)
            written = (home / ".config/gtk-3.0/bookmarks").read_text().splitlines()
            self.assertEqual(written, [
                f"file://{home}/Documents Documents",
                f"file://{home}/stuff/dotfiles dotfiles",
            ])

    def test_without_a_list_nothing_is_written(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.run_in(tmp)
            self.assertFalse(Path(tmp, ".config/gtk-3.0/bookmarks").exists())


if __name__ == "__main__":
    unittest.main()
