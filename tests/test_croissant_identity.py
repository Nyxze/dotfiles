import json
import os
from pathlib import Path
import pty
import re
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
COMMON = ROOT / "home/common"
SCRIPTS = COMMON / ".local/scripts"
WELCOME = SCRIPTS / "croissant-welcome"
ABOUT = SCRIPTS / "croissant-about"
FASTFETCH = COMMON / ".config/fastfetch"
ZSH = COMMON / ".config/zsh"
ANSI = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]")


class Sandbox:
    """A throwaway XDG tree with the fastfetch files deployed into it."""

    def __init__(self, testcase):
        self.tmp = Path(tempfile.mkdtemp())
        testcase.addCleanup(shutil.rmtree, self.tmp, True)
        self.config = self.tmp / "config"
        self.state = self.tmp / "state"
        shutil.copytree(FASTFETCH, self.config / "fastfetch")
        self.marker = self.state / "croissant/welcome-done"
        self.env = {
            **os.environ,
            "XDG_CONFIG_HOME": str(self.config),
            "XDG_STATE_HOME": str(self.state),
            "COLUMNS": "80",
            "HOME": str(self.tmp),
        }
        self.env.pop("NO_COLOR", None)
        self.env.pop("CROISSANT_WELCOME_SPAWNED", None)

    def run(self, script, *args, env=None):
        return subprocess.run(
            [str(script), *args], env={**self.env, **(env or {})},
            capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=30,
        )


class WelcomeTests(unittest.TestCase):
    def setUp(self):
        self.box = Sandbox(self)

    def test_dry_run_shows_until_the_marker_exists(self):
        result = self.box.run(WELCOME, "--dry-run")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.split()[0], "show")
        self.assertIn(str(self.box.marker), result.stdout)
        self.assertFalse(self.box.marker.exists(), "a dry run must not write the marker")

    def test_dry_run_skips_once_seen_and_force_overrides(self):
        self.box.marker.parent.mkdir(parents=True)
        self.box.marker.touch()
        self.assertEqual(self.box.run(WELCOME, "--dry-run").stdout.split()[0], "skip")
        self.assertEqual(self.box.run(WELCOME, "--force", "--dry-run").stdout.split()[0], "show")

    def test_seen_welcome_exits_silently(self):
        self.box.marker.parent.mkdir(parents=True)
        self.box.marker.touch()
        result = self.box.run(WELCOME)
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))

    def test_print_fits_a_default_window_and_leaves_no_marker(self):
        result = self.box.run(WELCOME, "--print")
        self.assertEqual(result.returncode, 0)
        lines = ANSI.sub("", result.stdout).rstrip("\n").split("\n")
        self.assertLessEqual(len(lines), 24)
        text = "\n".join(lines)
        for keys in ("Super+Alt+Space", "Super+Shift+K", "Super+D", "Print"):
            self.assertIn(keys, text)
        self.assertIn("press any key", text)
        self.assertTrue(all(len(line) <= 80 for line in lines))
        self.assertFalse(self.box.marker.exists())

    def test_no_color_prints_no_escapes(self):
        result = self.box.run(WELCOME, "--print", env={"NO_COLOR": "1"})
        self.assertNotIn("\x1b", result.stdout)

    def test_a_key_press_writes_the_marker(self):
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(str(WELCOME), [str(WELCOME)], self.box.env)
        try:
            os.read(fd, 65536)  # the screen
            os.write(fd, b"x")
            while True:
                try:
                    if not os.read(fd, 65536):
                        break
                except OSError:
                    break
        finally:
            os.waitpid(pid, 0)
            os.close(fd)
        self.assertTrue(self.box.marker.exists())
        self.assertEqual(self.box.run(WELCOME, "--dry-run").stdout.split()[0], "skip")


class AboutTests(unittest.TestCase):
    def setUp(self):
        self.box = Sandbox(self)

    def bin_dir(self, tools, fastfetch=False):
        bin_dir = self.box.tmp / "bin"
        bin_dir.mkdir()
        for tool in tools:
            os.symlink(shutil.which(tool), bin_dir / tool)
        if fastfetch:
            fake = bin_dir / "fastfetch"
            fake.write_text("#!/bin/sh\necho fake-fastfetch \"$@\"\n")
            fake.chmod(0o755)
        return str(bin_dir)

    TOOLS = ("sed", "uname", "uptime", "cat")

    def test_uses_fastfetch_with_the_branded_config(self):
        path = self.bin_dir(self.TOOLS, fastfetch=True)
        result = self.box.run(ABOUT, env={"PATH": path})
        self.assertEqual(result.returncode, 0)
        self.assertIn("--config", result.stdout)
        self.assertIn(str(self.box.config / "fastfetch/config.jsonc"), result.stdout)

    def test_falls_back_to_plain_facts_without_fastfetch(self):
        path = self.bin_dir(self.TOOLS)
        result = self.box.run(ABOUT, env={"PATH": path})
        self.assertEqual(result.returncode, 0)
        self.assertRegex(result.stdout, r"(?m)^OS\s")
        self.assertRegex(result.stdout, r"(?m)^KERNEL\s")
        self.assertIn("fastfetch is not installed", result.stderr)

    def test_help(self):
        self.assertIn("usage", self.box.run(ABOUT, "--help").stdout)
        self.assertEqual(self.box.run(ABOUT, "--bogus").returncode, 2)


class FastfetchFilesTests(unittest.TestCase):
    def test_config_is_valid_jsonc(self):
        text = (FASTFETCH / "config.jsonc").read_text()
        config = json.loads(re.sub(r"(?m)^\s*//.*$", "", text))
        self.assertEqual(config["logo"]["type"], "file")
        self.assertEqual(set(config["logo"]["color"]), {"1", "2", "3"})
        kinds = [m if isinstance(m, str) else m["type"] for m in config["modules"]]
        for needed in ("os", "kernel", "shell", "cpu", "memory"):
            self.assertIn(needed, kinds)

    def test_logo_only_uses_palette_slots_and_fits(self):
        lines = (FASTFETCH / "croissant.txt").read_text().rstrip("\n").split("\n")
        self.assertTrue(6 <= len(lines) <= 14)
        text = "\n".join(lines)
        self.assertEqual(set(re.findall(r"\$(.)", text)), {"1", "2", "3"})
        self.assertNotIn("\\", text)
        for line in lines:
            self.assertLessEqual(len(re.sub(r"\$\d", "", line)), 50)

    def test_wordmark_is_one_line(self):
        self.assertEqual((FASTFETCH / "wordmark.txt").read_text().count("\n"), 1)


@unittest.skipUnless(shutil.which("zsh"), "zsh not installed")
class ZshTests(unittest.TestCase):
    def zsh(self, code):
        return subprocess.run(
            ["zsh", "-fc", code], capture_output=True, text=True, timeout=30,
        ).stdout

    def test_files_parse(self):
        for name in ("croissant.zsh", "croissant.zsh-theme"):
            subprocess.run(["zsh", "-n", str(ZSH / name)], check=True)
        subprocess.run(["zsh", "-n", str(COMMON / ".zshrc")], check=True)

    def test_slow_command_durations(self):
        out = self.zsh(
            f"source {ZSH}/croissant.zsh-theme; "
            "for s in 4 75 3700; do _croissant_duration $s; echo; done"
        )
        self.assertEqual(out.split("\n")[:3], ["4s", "1m 15s", "1h 01m"])

    def test_prompt_shows_branch_and_dirty_marker(self):
        with tempfile.TemporaryDirectory() as tmp:
            git = lambda *a: subprocess.run(
                ["git", "-C", tmp, *a], check=True, capture_output=True,
                env={**os.environ, "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t",
                     "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t"})
            git("init", "-q", "-b", "trunk")
            (Path(tmp) / "f").write_text("a")
            git("add", "f")
            git("commit", "-qm", "x")
            code = (f"source {ZSH}/croissant.zsh-theme; cd {tmp}; "
                    "_croissant_precmd; print -P -- \"$PROMPT\"")
            clean = ANSI.sub("", self.zsh(code))
            self.assertIn("trunk", clean)
            self.assertNotIn("*", clean)
            (Path(tmp) / "f").write_text("b")
            self.assertIn("*", ANSI.sub("", self.zsh(code)))

    def test_exit_status_in_the_right_prompt(self):
        out = self.zsh(
            f"source {ZSH}/croissant.zsh-theme; print -P -- \"$RPROMPT\"; false; "
            "print -P -- \"$RPROMPT\""
        )
        ok, failed = ANSI.sub("", out).split("\n")[:2]
        self.assertEqual((ok.strip(), failed.strip()), ("", "1"))


if __name__ == "__main__":
    unittest.main()
