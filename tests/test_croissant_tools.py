"""Tests for the shared croissant-* scripts.

Each script runs for real inside a sandbox: a private HOME, XDG directories and
a PATH holding only stub programs plus a few coreutils. A stub appends its own
command line to $STUB_LOG, so a test can assert what a script would have run
without a screen, a compositor or the real tools.
"""

import json
from pathlib import Path
import os
import re
import shutil
import struct
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "home/common/.local/scripts"
WALLPAPERS = ROOT / "home/common/.config/theme/wallpapers"

CORE_TOOLS = (
    "bash", "env", "sh", "date", "mkdir", "rm", "cat", "sed", "head", "tail",
    "grep", "awk", "sort", "cut", "tr", "basename", "dirname", "mktemp", "seq",
    "sleep", "setsid", "timeout", "wc", "uname", "mv", "python3", "kill", "jq",
)


class Sandbox:
    def __init__(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="croissant-test."))
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        self.home = self.tmp / "home"
        self.home.mkdir()
        self.log = self.tmp / "stub.log"
        self.log.touch()
        for tool in CORE_TOOLS:
            real = shutil.which(tool)
            if real:
                (self.bin / tool).symlink_to(real)

    def cleanup(self):
        # A recording test can leave a detached stub behind; stop it first.
        for pid_file in self.tmp.rglob("record.pid"):
            try:
                os.kill(int(pid_file.read_text()), 9)
            except (OSError, ValueError):
                pass
        shutil.rmtree(self.tmp, ignore_errors=True)

    def stub(self, name, body="", log=True):
        """A command that logs its arguments, then runs `body` (sh)."""
        path = self.bin / name
        path.unlink(missing_ok=True)
        logging = 'printf \'%s\\n\' "$(basename "$0") $*" >> "$STUB_LOG"\n' if log else ""
        path.write_text(f"#!/bin/sh\n{logging}{body}\n")
        path.chmod(0o755)

    def remove(self, name):
        (self.bin / name).unlink(missing_ok=True)

    def run(self, script, *args, env=None, stdin=subprocess.DEVNULL):
        environment = {
            "PATH": str(self.bin),
            "HOME": str(self.home),
            "XDG_STATE_HOME": str(self.home / "state"),
            "XDG_CONFIG_HOME": str(self.home / "config"),
            "XDG_CACHE_HOME": str(self.home / "cache"),
            "XDG_PICTURES_DIR": str(self.home / "Pictures"),
            "XDG_VIDEOS_DIR": str(self.home / "Videos"),
            "STUB_LOG": str(self.log),
            "TMPDIR": str(self.tmp),
            "NO_COLOR": "1",
        }
        environment.update(env or {})
        return subprocess.run(
            [str(SCRIPTS / script), *args],
            capture_output=True, text=True, env=environment, stdin=stdin, timeout=60,
        )

    def calls(self):
        return self.log.read_text().splitlines()

    def called(self, prefix):
        return [line for line in self.calls() if line.startswith(prefix)]


class SandboxTest(unittest.TestCase):
    def setUp(self):
        self.sb = Sandbox()
        self.addCleanup(self.sb.cleanup)
        self.sb.stub("notify-send")


# --- every script -----------------------------------------------------------

class CommonContractTests(SandboxTest):
    SCRIPT_NAMES = (
        "croissant-capture", "croissant-record", "croissant-colorpick",
        "croissant-nightlight", "croissant-wallpaper", "croissant-update",
        "croissant-doctor",
    )

    def test_scripts_are_executable_and_parse(self):
        for name in self.SCRIPT_NAMES:
            with self.subTest(name=name):
                path = SCRIPTS / name
                self.assertTrue(os.access(path, os.X_OK))
                subprocess.run(["bash", "-n", str(path)], check=True)

    def test_help_exits_zero_and_names_the_command(self):
        for name in self.SCRIPT_NAMES:
            with self.subTest(name=name):
                result = self.sb.run(name, "--help")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"Usage: {name}", result.stdout)

    def test_unknown_argument_is_a_usage_error(self):
        for name in self.SCRIPT_NAMES:
            with self.subTest(name=name):
                result = self.sb.run(name, "--bogus")
                self.assertEqual(result.returncode, 2)
                self.assertIn("unknown argument", result.stderr)


# --- capture ----------------------------------------------------------------

class CaptureTests(SandboxTest):
    def x11(self, **extra):
        return {"CROISSANT_SESSION": "x11", **extra}

    def test_filename_is_a_timestamp_png_in_pictures_screenshots(self):
        for tool in ("maim", "xclip", "slop"):
            self.sb.stub(tool)
        result = self.sb.run("croissant-capture", "region", "--dry-run", env=self.x11())
        self.assertEqual(result.returncode, 0, result.stderr)
        match = re.search(r"^file=(.*)$", result.stdout, re.M)
        self.assertRegex(
            match.group(1),
            rf"^{re.escape(str(self.sb.home))}/Pictures/Screenshots/\d{{4}}-\d\d-\d\d_\d\d-\d\d-\d\d\.png$",
        )

    def test_pictures_dir_comes_from_user_dirs_when_unset(self):
        for tool in ("maim", "xclip", "slop"):
            self.sb.stub(tool)
        conf = self.sb.home / "config"
        conf.mkdir()
        (conf / "user-dirs.dirs").write_text('XDG_PICTURES_DIR="$HOME/Bilder"\n')
        result = self.sb.run(
            "croissant-capture", "--dry-run", env=self.x11(XDG_PICTURES_DIR="")
        )
        self.assertIn(f"file={self.sb.home}/Bilder/Screenshots/", result.stdout)

    def test_region_is_the_default_and_x11_uses_maim_with_the_selection(self):
        for tool in ("maim", "xclip", "slop"):
            self.sb.stub(tool)
        result = self.sb.run("croissant-capture", "--dry-run", env=self.x11())
        self.assertIn("+ maim -u -g", result.stdout)
        self.assertIn("+ xclip -selection clipboard -t image/png -i", result.stdout)

    def test_wayland_screen_uses_the_focused_monitor(self):
        for tool in ("grim", "wl-copy"):
            self.sb.stub(tool)
        self.sb.stub("hyprctl", """echo '[{"name":"eDP-1","focused":false},{"name":"DP-2","focused":true}]'""")
        result = self.sb.run(
            "croissant-capture", "screen", "--dry-run",
            env={"CROISSANT_SESSION": "wayland"},
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertRegex(result.stdout, r"\+ grim -o DP-2 \S+\.png")
        self.assertIn("+ wl-copy --type image/png <", result.stdout)

    def test_wayland_window_uses_the_active_window_geometry(self):
        for tool in ("grim", "wl-copy"):
            self.sb.stub(tool)
        self.sb.stub("hyprctl", """echo '{"at":[-2148,33],"size":[2142,1401]}'""")
        result = self.sb.run(
            "croissant-capture", "window", "--dry-run", "--no-save",
            env={"CROISSANT_SESSION": "wayland"},
        )
        self.assertIn(r"+ grim -g -2148\,33\ 2142x1401", result.stdout)

    def test_x11_window_takes_the_focused_leaf_of_the_i3_tree(self):
        for tool in ("maim", "xclip"):
            self.sb.stub(tool)
        tree = {
            "type": "root", "focused": False, "window": None,
            "nodes": [{
                "type": "con", "focused": False, "window": None,
                "nodes": [
                    {"type": "con", "focused": False, "window": 10, "nodes": [], "floating_nodes": [],
                     "rect": {"x": 0, "y": 0, "width": 100, "height": 100}},
                    {"type": "con", "focused": True, "window": 11, "nodes": [], "floating_nodes": [],
                     "rect": {"x": 640, "y": 40, "width": 1280, "height": 720}},
                ],
                "floating_nodes": [],
            }],
            "floating_nodes": [],
        }
        self.sb.stub("i3-msg", f"echo '{json.dumps(tree)}'", log=False)
        result = self.sb.run("croissant-capture", "window", "--dry-run", env=self.x11())
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("+ maim -u -g 1280x720+640+40", result.stdout)

    def test_window_mode_without_a_focused_window_fails_with_a_notification(self):
        for tool in ("grim", "wl-copy"):
            self.sb.stub(tool)
        self.sb.stub("hyprctl", "echo '{}'", log=False)
        result = self.sb.run("croissant-capture", "window", env={"CROISSANT_SESSION": "wayland"})
        self.assertEqual(result.returncode, 1)
        self.assertTrue(self.sb.called("notify-send"))
        self.assertIn("No focused window", self.sb.calls()[-1])

    def test_missing_dependency_notifies_and_exits_one(self):
        self.sb.stub("xclip")
        result = self.sb.run("croissant-capture", "screen", env=self.x11())
        self.assertEqual(result.returncode, 1)
        self.assertIn("maim missing", result.stderr)
        self.assertIn("maim missing", self.sb.called("notify-send")[0])

    def test_wayland_region_needs_a_selector(self):
        for tool in ("grim", "wl-copy"):
            self.sb.stub(tool)
        result = self.sb.run("croissant-capture", "region", env={"CROISSANT_SESSION": "wayland"})
        self.assertEqual(result.returncode, 1)
        self.assertIn("slurp missing", result.stderr)

    def test_full_run_saves_copies_and_notifies_with_a_thumbnail(self):
        self.sb.stub("maim", 'for last; do :; done; echo png > "$last"')
        self.sb.stub("slop", "echo 200x100+10+20")
        self.sb.stub("xclip", "cat >/dev/null")
        result = self.sb.run("croissant-capture", "region", env=self.x11())
        self.assertEqual(result.returncode, 0, result.stderr)
        saved = list((self.sb.home / "Pictures/Screenshots").glob("*.png"))
        self.assertEqual(len(saved), 1)
        self.assertTrue(self.sb.called("slop -b 2 -c 1,0.831,0,1"))
        self.assertTrue(self.sb.called("maim -u -g 200x100+10+20"))
        self.assertTrue(self.sb.called("xclip -selection clipboard -t image/png"))
        note = self.sb.called("notify-send")[-1]
        self.assertIn("-a System -u low", note)
        self.assertIn("x-canonical-private-synchronous:croissant-capture", note)
        self.assertIn(f"-i {saved[0]}", note)

    def test_cancelled_selection_does_nothing(self):
        self.sb.stub("maim")
        self.sb.stub("xclip")
        self.sb.stub("slop", "exit 1")
        result = self.sb.run("croissant-capture", env=self.x11())
        self.assertEqual(result.returncode, 0)
        self.assertFalse(self.sb.called("maim"))
        self.assertFalse(self.sb.called("notify-send"))

    def test_no_save_leaves_no_file_behind(self):
        self.sb.stub("maim", 'for last; do :; done; echo png > "$last"')
        self.sb.stub("xclip", "cat >/dev/null")
        result = self.sb.run("croissant-capture", "screen", "--no-save", env=self.x11())
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(list(self.sb.tmp.glob("croissant-capture.*")), [])
        self.assertFalse((self.sb.home / "Pictures").exists())
        self.assertNotIn(" -i ", self.sb.called("notify-send")[-1])

    def test_annotate_runs_the_annotator_and_copies_afterwards(self):
        self.sb.stub("maim", 'for last; do :; done; echo png > "$last"')
        self.sb.stub("xclip", "cat >/dev/null")
        self.sb.stub("satty")
        result = self.sb.run("croissant-capture", "screen", "--annotate", env=self.x11())
        self.assertEqual(result.returncode, 0, result.stderr)
        order = [line.split()[0] for line in self.sb.calls() if not line.startswith("notify")]
        self.assertEqual(order, ["maim", "satty", "xclip"])

    def test_same_second_does_not_overwrite(self):
        directory = self.sb.home / "Pictures/Screenshots"
        directory.mkdir(parents=True)
        for tool in ("maim", "xclip"):
            self.sb.stub(tool)
        first = self.sb.run("croissant-capture", "screen", "--dry-run", env=self.x11())
        name = re.search(r"file=(.*)$", first.stdout, re.M).group(1)
        Path(name).write_text("taken")
        # The timestamp may tick over; both outcomes must be a fresh path.
        second = self.sb.run("croissant-capture", "screen", "--dry-run", env=self.x11())
        self.assertNotEqual(re.search(r"file=(.*)$", second.stdout, re.M).group(1), name)


# --- record -----------------------------------------------------------------

FAKE_FFMPEG = r"""#!/bin/sh
printf '%s\n' "ffmpeg $*" >> "$STUB_LOG"
for last; do :; done
trap 'echo mp4 > "$last"; exit 0' INT TERM
while :; do sleep 0.1; done
"""


class RecordTests(SandboxTest):
    def setUp(self):
        super().setUp()
        self.env = {"CROISSANT_SESSION": "x11", "DISPLAY": ":0"}
        self.state = self.sb.home / "state/croissant"
        self.sb.stub("i3-msg", """case "$2" in
  get_workspaces) echo '[{"output":"HDMI-1","focused":true}]' ;;
  get_outputs) echo '[{"name":"HDMI-1","rect":{"x":1920,"y":0,"width":2561,"height":1441}}]' ;;
esac""", log=False)

    def fake_ffmpeg(self):
        path = self.sb.bin / "ffmpeg"
        path.write_text(FAKE_FFMPEG)
        path.chmod(0o755)

    def test_status_is_idle_without_state(self):
        result = self.sb.run("croissant-record", "status", env=self.env)
        self.assertEqual((result.returncode, result.stdout), (0, "idle\n"))
        self.assertEqual(self.sb.run("croissant-record", "status", "--json").stdout, '{"state":"idle"}\n')

    def test_stale_state_is_cleared_and_reads_idle(self):
        self.state.mkdir(parents=True)
        (self.state / "record.pid").write_text("999999\n")
        (self.state / "record.state").write_text("pid=999999\nfile=/x.mp4\nsince=1\n")
        self.assertEqual(self.sb.run("croissant-record", "status").stdout, "idle\n")
        self.assertFalse((self.state / "record.pid").exists())
        self.assertFalse((self.state / "record.state").exists())

    def test_a_reused_pid_of_another_program_is_not_a_recording(self):
        self.state.mkdir(parents=True)
        proc = subprocess.Popen(["sleep", "30"])
        self.addCleanup(proc.wait)
        self.addCleanup(proc.kill)
        (self.state / "record.pid").write_text(f"{proc.pid}\n")
        self.assertEqual(self.sb.run("croissant-record", "status").stdout, "idle\n")

    def test_start_dry_run_builds_an_even_sized_h264_command_for_the_focused_output(self):
        self.sb.stub("ffmpeg")
        result = self.sb.run("croissant-record", "start", "--dry-run", env=self.env)
        self.assertEqual(result.returncode, 0, result.stderr)
        out = result.stdout
        self.assertRegex(out, r"file=\S+/Videos/Recordings/\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d\.mp4")
        self.assertIn("-f x11grab", out)
        self.assertIn("-video_size 2560x1440", out)       # 2561x1441 rounded down to even
        self.assertRegex(out, r":0\+1920\\?,0")
        self.assertIn("-crf 23", out)
        self.assertIn("-pix_fmt yuv420p", out)
        self.assertNotIn("pulse", out)                    # audio is off by default

    def test_audio_flag_adds_the_pulse_input(self):
        self.sb.stub("ffmpeg")
        result = self.sb.run("croissant-record", "start", "--dry-run", "--audio", env=self.env)
        self.assertIn("-f pulse -i default", result.stdout)

    def test_wayland_uses_wf_recorder_on_the_focused_monitor(self):
        self.sb.stub("wf-recorder")
        self.sb.stub("hyprctl", """echo '[{"name":"DP-2","focused":true}]'""", log=False)
        result = self.sb.run(
            "croissant-record", "start", "--dry-run", env={"CROISSANT_SESSION": "wayland"}
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("+ wf-recorder -f", result.stdout)
        self.assertIn("-o DP-2", result.stdout)
        self.assertIn("-p crf=23", result.stdout)

    def test_missing_recorder_notifies_and_exits_one(self):
        result = self.sb.run("croissant-record", "start", env=self.env)
        self.assertEqual(result.returncode, 1)
        self.assertIn("ffmpeg missing", self.sb.called("notify-send")[0])

    def test_lifecycle_start_status_stop_finalises_the_file(self):
        self.fake_ffmpeg()
        started = self.sb.run("croissant-record", "start", env=self.env)
        self.assertEqual(started.returncode, 0, started.stderr)
        self.assertEqual(self.sb.run("croissant-record", "status").stdout, "recording\n")

        info = json.loads(self.sb.run("croissant-record", "status", "--json").stdout)
        self.assertEqual(info["state"], "recording")
        self.assertTrue(info["file"].endswith(".mp4"))
        self.assertGreaterEqual(info["elapsed"], 0)

        # A second start must not spawn a second recorder.
        before = len(self.sb.called("ffmpeg"))
        self.sb.run("croissant-record", "start", env=self.env)
        self.assertEqual(len(self.sb.called("ffmpeg")), before)

        stopped = self.sb.run("croissant-record", "stop", env=self.env)
        self.assertEqual(stopped.returncode, 0, stopped.stderr)
        self.assertEqual(self.sb.run("croissant-record", "status").stdout, "idle\n")
        self.assertEqual(Path(info["file"]).read_text(), "mp4\n")
        self.assertFalse((self.state / "record.pid").exists())
        note = self.sb.called("notify-send")[-1]
        self.assertIn("Recording saved", note)
        self.assertIn(Path(info["file"]).name, note)
        self.assertIn("croissant-record", note)

    def test_toggle_starts_then_stops(self):
        self.fake_ffmpeg()
        self.sb.run("croissant-record", env=self.env)
        self.assertEqual(self.sb.run("croissant-record", "status").stdout, "recording\n")
        self.sb.run("croissant-record", "toggle", env=self.env)
        self.assertEqual(self.sb.run("croissant-record", "status").stdout, "idle\n")

    def test_a_recorder_that_dies_at_once_is_reported_and_cleaned_up(self):
        self.sb.stub("ffmpeg", "echo boom >&2; exit 1")
        result = self.sb.run("croissant-record", "start", env=self.env)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.sb.run("croissant-record", "status").stdout, "idle\n")
        self.assertIn("Recorder exited", self.sb.called("notify-send")[-1])

    def test_stop_when_idle_is_harmless(self):
        result = self.sb.run("croissant-record", "stop", env=self.env)
        self.assertEqual(result.returncode, 0)
        self.assertIn("Nothing to stop", self.sb.called("notify-send")[-1])


# --- colour picker ----------------------------------------------------------

class ColorpickTests(SandboxTest):
    def test_x11_copies_an_uppercase_hex_and_notifies_with_it(self):
        self.sb.stub("xcolor", "echo '#ffd400'")
        self.sb.stub("xclip", "cat > \"$STUB_LOG.clip\"")
        result = self.sb.run("croissant-colorpick", "--print", env={"CROISSANT_SESSION": "x11"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "#FFD400\n")
        self.assertEqual(Path(str(self.sb.log) + ".clip").read_text(), "#FFD400")
        self.assertIn("Colour #FFD400", self.sb.called("notify-send")[-1])

    def test_wayland_uses_hyprpicker_and_wl_copy(self):
        self.sb.stub("hyprpicker", "echo '#4B9BFF'")
        self.sb.stub("wl-copy", "cat > \"$STUB_LOG.clip\"")
        result = self.sb.run("croissant-colorpick", env={"CROISSANT_SESSION": "wayland"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(Path(str(self.sb.log) + ".clip").read_text(), "#4B9BFF")

    def test_cancelled_pick_copies_nothing(self):
        self.sb.stub("xcolor", "exit 1")
        self.sb.stub("xclip")
        result = self.sb.run("croissant-colorpick", env={"CROISSANT_SESSION": "x11"})
        self.assertEqual(result.returncode, 0)
        self.assertFalse(self.sb.called("xclip"))
        self.assertFalse(self.sb.called("notify-send"))

    def test_garbage_from_the_picker_is_an_honest_failure(self):
        self.sb.stub("xcolor", "echo nonsense")
        self.sb.stub("xclip")
        result = self.sb.run("croissant-colorpick", env={"CROISSANT_SESSION": "x11"})
        self.assertEqual(result.returncode, 1)
        self.assertFalse(self.sb.called("xclip"))
        self.assertIn("No colour read", self.sb.called("notify-send")[-1])

    def test_missing_picker_names_the_package(self):
        self.sb.stub("xclip")
        result = self.sb.run("croissant-colorpick", env={"CROISSANT_SESSION": "x11"})
        self.assertEqual(result.returncode, 1)
        self.assertIn("xcolor missing", self.sb.called("notify-send")[-1])

    def test_fallback_reads_the_pixel_with_slop_maim_and_imagemagick(self):
        self.sb.stub("slop", "echo '12 34'")
        self.sb.stub("maim", "echo png")
        self.sb.stub("convert", "cat >/dev/null; echo 0b1118ff", log=False)
        self.sb.stub("xclip", "cat > \"$STUB_LOG.clip\"")
        result = self.sb.run("croissant-colorpick", env={"CROISSANT_SESSION": "x11"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.sb.called("maim -u -g 1x1+12+34"))
        self.assertEqual(Path(str(self.sb.log) + ".clip").read_text(), "#0B1118")


# --- night light ------------------------------------------------------------

class NightlightTests(SandboxTest):
    def setUp(self):
        super().setUp()
        self.env = {"CROISSANT_SESSION": "x11"}
        self.state_file = self.sb.home / "state/croissant/nightlight"

    def neutral(self):
        self.sb.stub("xrandr", "printf 'eDP-1 connected\\n\\tGamma: 1.0:1.0:1.0\\n'", log=False)

    def warm(self):
        self.sb.stub("xrandr", "printf 'eDP-1 connected\\n\\tGamma: 1.0:0.8:0.6\\n'", log=False)

    def test_status_defaults_to_off(self):
        self.assertEqual(self.sb.run("croissant-nightlight", "status", env=self.env).stdout, "off\n")

    def test_on_runs_redshift_and_persists(self):
        self.sb.stub("redshift")
        result = self.sb.run("croissant-nightlight", "on", env=self.env)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.sb.called("redshift -m randr -P -O 4000"))
        self.assertEqual(self.state_file.read_text(), "on\n")
        self.assertEqual(self.sb.run("croissant-nightlight", "status", env=self.env).stdout, "on\n")
        self.assertIn("Night light On, 4000K", self.sb.called("notify-send")[-1])

    def test_toggle_flips_and_off_resets_with_redshift_x(self):
        self.sb.stub("redshift")
        self.sb.run("croissant-nightlight", "toggle", env=self.env)
        self.assertEqual(self.state_file.read_text(), "on\n")
        self.sb.run("croissant-nightlight", "toggle", env=self.env)
        self.assertEqual(self.state_file.read_text(), "off\n")
        self.assertTrue(self.sb.called("redshift -m randr -x"))

    def test_temperature_option_and_validation(self):
        self.sb.stub("redshift")
        self.sb.run("croissant-nightlight", "on", "--temp", "3300", env=self.env)
        self.assertTrue(self.sb.called("redshift -m randr -P -O 3300"))
        for bad in ("abc", "50", "99999"):
            with self.subTest(temp=bad):
                self.assertEqual(self.sb.run("croissant-nightlight", "on", "--temp", bad, env=self.env).returncode, 2)

    def test_missing_backend_fails_loudly_and_changes_nothing(self):
        result = self.sb.run("croissant-nightlight", "on", env=self.env)
        self.assertEqual(result.returncode, 1)
        self.assertFalse(self.state_file.exists())
        self.assertIn("redshift missing", self.sb.called("notify-send")[-1])

    def test_failed_backend_does_not_claim_success(self):
        self.sb.stub("redshift", "exit 1")
        result = self.sb.run("croissant-nightlight", "on", env=self.env)
        self.assertEqual(result.returncode, 1)
        self.assertFalse(self.state_file.exists())

    def test_status_corrects_the_state_from_the_real_gamma_ramp(self):
        self.sb.stub("redshift")
        self.sb.run("croissant-nightlight", "on", env=self.env)
        self.neutral()                     # something reset the screen
        self.assertEqual(self.sb.run("croissant-nightlight", "status", env=self.env).stdout, "off\n")
        self.assertEqual(self.state_file.read_text(), "off\n")
        self.warm()                        # someone ran redshift by hand
        self.assertEqual(self.sb.run("croissant-nightlight", "status", env=self.env).stdout, "on\n")

    def test_unknown_gamma_trusts_the_saved_state(self):
        self.sb.stub("redshift")
        self.sb.stub("xrandr", "echo 'eDP-1 connected'", log=False)
        self.sb.run("croissant-nightlight", "on", env=self.env)
        self.assertEqual(self.sb.run("croissant-nightlight", "status", env=self.env).stdout, "on\n")

    def test_apply_restores_only_a_saved_on(self):
        self.sb.stub("redshift")
        self.neutral()
        self.sb.run("croissant-nightlight", "apply", env=self.env)
        self.assertFalse(self.sb.called("redshift"))
        self.state_file.parent.mkdir(parents=True)
        self.state_file.write_text("on\n")
        self.sb.run("croissant-nightlight", "apply", env=self.env)
        self.assertTrue(self.sb.called("redshift -m randr -P -O 4000"))

    def test_wayland_starts_hyprsunset_and_off_stops_it(self):
        env = {"CROISSANT_SESSION": "wayland"}
        self.sb.stub("hyprsunset", "sleep 5")
        self.sb.stub("pgrep", "exit 0")
        self.sb.stub("pkill")
        self.sb.stub("hyprctl")
        self.sb.run("croissant-nightlight", "on", env=env)
        # hyprsunset already running: the temperature is changed over IPC.
        self.assertTrue(self.sb.called("hyprctl hyprsunset temperature 4000"))
        self.sb.run("croissant-nightlight", "off", env=env)
        self.assertTrue(self.sb.called("pkill -x hyprsunset"))

    def test_wayland_status_follows_the_process(self):
        env = {"CROISSANT_SESSION": "wayland"}
        self.sb.stub("hyprsunset")
        self.sb.stub("pgrep", "exit 1", log=False)
        self.state_file.parent.mkdir(parents=True)
        self.state_file.write_text("on\n")
        self.assertEqual(self.sb.run("croissant-nightlight", "status", env=env).stdout, "off\n")
        self.sb.stub("pgrep", "exit 0", log=False)
        self.assertEqual(self.sb.run("croissant-nightlight", "status", env=env).stdout, "on\n")

    def test_dry_run_changes_nothing(self):
        self.sb.stub("redshift")
        result = self.sb.run("croissant-nightlight", "on", "--dry-run", env=self.env)
        self.assertIn("+ redshift -m randr -P -O 4000", result.stdout)
        self.assertFalse(self.state_file.exists())
        self.assertFalse(self.sb.called("redshift"))


# --- wallpaper --------------------------------------------------------------

class WallpaperTests(SandboxTest):
    NAMES = ("wire", "amber", "blueprint", "mono")

    def setUp(self):
        super().setUp()
        self.dir = self.sb.home / "config/theme/wallpapers"
        self.dir.mkdir(parents=True)
        for name in self.NAMES:
            (self.dir / f"{name}.png").write_bytes(b"png")
        (self.dir / "make-variants.py").write_text("")
        (self.dir / "notes.txt").write_text("")
        self.sb.stub("feh")
        self.env = {"CROISSANT_SESSION": "x11"}
        self.state_file = self.sb.home / "state/croissant/wallpaper"

    def wp(self, *args, env=None):
        return self.sb.run("croissant-wallpaper", *args, env={**self.env, **(env or {})})

    def test_list_starts_at_wire_then_alphabetical_and_skips_other_files(self):
        self.assertEqual(self.wp("list").stdout.split(), ["wire", "amber", "blueprint", "mono"])

    def test_list_paths_includes_wallpapers_and_the_login_scene(self):
        scene = self.dir.parent / "blackhole-bar-3440x1440.png"
        scene.write_bytes(b"png")
        rows = self.wp("list", "--paths").stdout.splitlines()
        self.assertEqual(rows, [f"{name}\t{self.dir}/{name}.png"
                                for name in ("wire", "amber", "blueprint", "mono")]
                         + [f"scene\t{scene}"])

    def test_current_defaults_to_wire(self):
        self.assertEqual(self.wp("current").stdout, "wire\n")

    def test_next_and_prev_cycle_and_wrap(self):
        seen = []
        for _ in range(5):
            self.wp("next")
            seen.append(self.wp("current").stdout.strip())
        self.assertEqual(seen, ["amber", "blueprint", "mono", "wire", "amber"])
        self.wp("set", "wire")
        self.assertEqual(self.wp("prev").returncode, 0)
        self.assertEqual(self.wp("current").stdout, "mono\n")

    def test_set_applies_with_feh_and_persists(self):
        result = self.wp("set", "blueprint")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.sb.called(f"feh --no-fehbg --bg-fill {self.dir}/blueprint.png"))
        self.assertEqual(self.state_file.read_text(), "blueprint\n")
        self.assertIn("Wallpaper blueprint", self.sb.called("notify-send")[-1])

    def test_unknown_name_fails_and_keeps_the_choice(self):
        self.wp("set", "mono")
        result = self.wp("set", "nope")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.state_file.read_text(), "mono\n")
        self.assertIn("No wallpaper named nope", self.sb.called("notify-send")[-1])

    def test_a_saved_name_that_vanished_falls_back_to_wire(self):
        self.state_file.parent.mkdir(parents=True)
        self.state_file.write_text("gone\n")
        self.assertEqual(self.wp("current").stdout, "wire\n")
        self.assertEqual(self.wp("next", "--dry-run").stdout.count("state: amber"), 1)

    def test_apply_reapplies_the_saved_choice_quietly(self):
        self.wp("set", "amber")
        self.sb.log.write_text("")
        result = self.wp("apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.sb.calls(), [f"feh --no-fehbg --bg-fill {self.dir}/amber.png"])

    def test_dry_run_prints_the_plan_and_saves_nothing(self):
        result = self.wp("next", "--dry-run")
        self.assertIn(f"+ feh --no-fehbg --bg-fill {self.dir}/amber.png", result.stdout)
        self.assertIn("state: amber", result.stdout)
        self.assertFalse(self.state_file.exists())

    def test_missing_feh_notifies_and_exits_one(self):
        self.sb.remove("feh")
        result = self.wp("next")
        self.assertEqual(result.returncode, 1)
        self.assertIn("feh missing", self.sb.called("notify-send")[-1])
        self.assertFalse(self.state_file.exists())

    def test_wayland_goes_through_hyprpaper(self):
        self.sb.stub("hyprctl", """if [ "$1" = -j ]; then
            echo '[{"name":"eDP-1"},{"name":"DP-2"}]'
        fi""")
        self.sb.stub("pgrep", "exit 0", log=False)
        result = self.wp("set", "amber", env={"CROISSANT_SESSION": "wayland"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(self.sb.called(f"hyprctl hyprpaper wallpaper ,{self.dir}/amber.png,cover"))
        for output in ("eDP-1", "DP-2"):
            self.assertTrue(self.sb.called(f"hyprctl hyprpaper wallpaper {output},{self.dir}/amber.png,cover"))

    def test_wayland_reports_a_hyprpaper_error(self):
        self.sb.stub("hyprctl", """if [ "$1" = -j ]; then
            echo '[{"name":"eDP-1"},{"name":"DP-2"}]'
        elif [ "$2" = wallpaper ]; then
            case "$3" in DP-2,*) echo 'error: bad path' >&2; exit 1;; esac
        fi""")
        self.sb.stub("pgrep", "exit 0", log=False)
        result = self.wp("set", "amber", env={"CROISSANT_SESSION": "wayland"})
        self.assertEqual(result.returncode, 1)
        self.assertFalse(self.state_file.exists())

    def test_empty_directory_is_an_error_not_a_crash(self):
        for path in self.dir.iterdir():
            path.unlink()
        self.assertEqual(self.wp("next").returncode, 1)
        self.assertEqual(self.wp("list").stdout, "")


class ShippedWallpaperTests(unittest.TestCase):
    NAMES = ("wire", "amber", "blueprint", "mono")

    @staticmethod
    def png_size(path):
        header = path.read_bytes()[:24]
        assert header[:8] == b"\x89PNG\r\n\x1a\n", path
        return struct.unpack(">II", header[16:24])

    def test_the_four_wallpapers_exist_at_one_size_and_stay_small(self):
        for name in self.NAMES:
            with self.subTest(name=name):
                path = WALLPAPERS / f"{name}.png"
                self.assertEqual(self.png_size(path), (2560, 1440))
                self.assertLess(path.stat().st_size, 1_500_000)

    def test_variants_differ_from_wire_and_from_each_other(self):
        data = {name: (WALLPAPERS / f"{name}.png").read_bytes() for name in self.NAMES}
        self.assertEqual(len(set(data.values())), len(self.NAMES))


# --- update -----------------------------------------------------------------

class UpdateTests(SandboxTest):
    def fixture(self, os_release, *, reboot=False, modules=None):
        root = self.sb.tmp / "root"
        (root / "etc").mkdir(parents=True, exist_ok=True)
        (root / "etc/os-release").write_text(os_release)
        if reboot:
            (root / "var/run").mkdir(parents=True, exist_ok=True)
            (root / "var/run/reboot-required").write_text("")
        if modules is not None:
            (root / "usr/lib/modules").mkdir(parents=True, exist_ok=True)
            for name in modules:
                (root / "usr/lib/modules" / name).mkdir(exist_ok=True)
        return {"CROISSANT_ROOT": str(root)}

    MINT = 'NAME="Linux Mint"\nID=linuxmint\nID_LIKE="ubuntu debian"\n'
    ARCH = "NAME=Arch Linux\nID=arch\n"

    def test_mint_plan_uses_apt_and_counts_from_the_simulation(self):
        env = self.fixture(self.MINT)
        self.sb.stub("apt-get", "printf 'Inst a\\nInst b\\nConf a\\nInst c\\n'", log=False)
        result = self.sb.run("croissant-update", "--dry-run", env=env)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("family=debian", result.stdout)
        self.assertIn("pending=3", result.stdout)
        self.assertIn("+ sudo apt update && sudo apt full-upgrade", result.stdout)
        self.assertIn("reboot=no", result.stdout)

    def test_arch_plan_uses_pacman_then_the_aur_helper(self):
        env = self.fixture(self.ARCH)
        self.sb.stub("checkupdates", "printf 'a 1 -> 2\\nb 1 -> 2\\n'", log=False)
        self.sb.stub("yay", "printf 'aur 1 -> 2\\n'", log=False)
        result = self.sb.run("croissant-update", "--dry-run", env=env)
        self.assertIn("family=arch", result.stdout)
        self.assertIn("pending=3", result.stdout)
        self.assertLess(result.stdout.index("+ sudo pacman -Syu"), result.stdout.index("+ yay -Sua"))

    def test_flatpak_and_snap_steps_appear_only_when_installed(self):
        env = self.fixture(self.MINT)
        self.sb.stub("apt-get", "true", log=False)
        plain = self.sb.run("croissant-update", "--dry-run", env=env).stdout
        self.assertNotIn("flatpak", plain)
        self.sb.stub("flatpak", "true", log=False)
        self.sb.stub("snap", "true", log=False)
        full = self.sb.run("croissant-update", "--dry-run", env=env).stdout
        self.assertIn("+ flatpak update", full)
        self.assertIn("+ sudo snap refresh", full)

    def test_check_prints_only_the_number(self):
        env = self.fixture(self.ARCH)
        self.sb.stub("checkupdates", "printf 'a\\nb\\n'", log=False)
        result = self.sb.run("croissant-update", "--check", env=env)
        self.assertEqual(result.stdout, "2\n")

    def test_unsupported_system_fails(self):
        env = self.fixture("ID=plan9\n")
        result = self.sb.run("croissant-update", "--check", env=env)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Unsupported", result.stdout)

    def test_reboot_flag_from_the_debian_marker_file(self):
        env = self.fixture(self.MINT, reboot=True)
        self.sb.stub("apt-get", "true", log=False)
        self.assertIn("reboot=required", self.sb.run("croissant-update", "--dry-run", env=env).stdout)

    def test_arch_reboot_when_the_running_kernel_modules_are_gone(self):
        env = self.fixture(self.ARCH, modules=["7.3.0-arch1-1"])
        self.sb.stub("checkupdates", "true", log=False)
        self.sb.stub("uname", "echo 7.2.9-arch1-1", log=False)
        self.assertIn("reboot=required", self.sb.run("croissant-update", "--dry-run", env=env).stdout)
        env = self.fixture(self.ARCH, modules=["7.2.9-arch1-1"])
        self.assertIn("reboot=no", self.sb.run("croissant-update", "--dry-run", env=env).stdout)

    def test_confirmed_run_executes_the_steps_in_order_and_reports_the_reboot(self):
        env = self.fixture(self.MINT, reboot=True)
        self.sb.stub("apt-get", "printf 'Inst a\\n'", log=False)
        self.sb.stub("sudo", 'exec "$@"')
        self.sb.stub("apt")
        result = self.sb.run("croissant-update", "--yes", env=env)
        self.assertEqual(result.returncode, 0, result.stderr)
        steps = [line for line in self.sb.calls() if line.startswith(("sudo", "apt "))]
        self.assertEqual(steps, ["sudo apt update", "apt update", "sudo apt full-upgrade", "apt full-upgrade"])
        self.assertIn("reboot required", result.stdout)
        self.assertIn("Done, reboot required", self.sb.called("notify-send")[-1])

    def test_a_failing_step_stops_and_exits_one_without_rebooting(self):
        env = self.fixture(self.MINT)
        self.sb.stub("apt-get", "true", log=False)
        self.sb.stub("sudo", "exit 1")
        result = self.sb.run("croissant-update", "--yes", env=env)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Update failed", result.stdout)
        self.assertFalse(self.sb.called("reboot"))

    def answer_on_a_terminal(self, answer, env):
        """Run the script with a real pty as its controlling terminal."""
        import pty
        import select
        environment = {"PATH": str(self.sb.bin), "HOME": str(self.sb.home),
                       "STUB_LOG": str(self.sb.log), "NO_COLOR": "1", **env}
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(str(SCRIPTS / "croissant-update"), ["croissant-update"], environment)
        output = b""
        asked = False
        while True:
            ready, _, _ = select.select([fd], [], [], 15)
            if not ready:
                os.kill(pid, 9)
                break
            try:
                chunk = os.read(fd, 4096)
            except OSError:
                break
            if not chunk:
                break
            output += chunk
            if not asked and b"[y/N]" in output:
                asked = True
                os.write(fd, answer.encode() + b"\n")
        _, status = os.waitpid(pid, 0)
        os.close(fd)
        return os.waitstatus_to_exitcode(status), output.decode()

    def test_the_question_gates_the_update(self):
        env = self.fixture(self.MINT)
        self.sb.stub("apt-get", "printf 'Inst a\\n'", log=False)
        self.sb.stub("sudo", 'exec "$@"')
        self.sb.stub("apt")
        code, text = self.answer_on_a_terminal("n", env)
        self.assertEqual(code, 0, text)
        self.assertIn("Update now? [y/N]", text)
        self.assertIn("Cancelled", text)
        self.assertFalse(self.sb.called("sudo"))
        code, text = self.answer_on_a_terminal("y", env)
        self.assertEqual(code, 0, text)
        self.assertTrue(self.sb.called("sudo apt full-upgrade"))
        self.assertIn("no reboot needed", text)

    def test_without_a_terminal_it_refuses_to_guess(self):
        env = self.fixture(self.MINT)
        self.sb.stub("apt-get", "true", log=False)
        # setsid drops the controlling terminal, so /dev/tty cannot be opened.
        result = subprocess.run(
            ["setsid", "--wait", str(SCRIPTS / "croissant-update")],
            capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=30,
            env={"PATH": str(self.sb.bin), "HOME": str(self.sb.home), "NO_COLOR": "1", **env},
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("--yes", result.stdout)


# --- doctor -----------------------------------------------------------------

class DoctorTests(SandboxTest):
    ARCH_CORE = ("Hyprland", "hyprctl", "qs", "rofi", "notify-send", "hyprpaper", "ghostty", "wl-copy")
    MINT_CORE = ("i3", "picom", "rofi", "notify-send", "feh", "ghostty", "xclip")

    def provide(self, names):
        for name in names:
            self.sb.stub(name, 'echo "tool 1.2.3"', log=False)

    def doctor(self, *args, env=None):
        result = self.sb.run("croissant-doctor", "--tsv", *args, env=env)
        rows = [line.split("\t") for line in result.stdout.splitlines()]
        return result, {row[3]: row for row in rows}

    def test_all_core_present_exits_zero_and_reports_versions(self):
        self.provide(self.ARCH_CORE)
        result, rows = self.doctor("--profile", "arch-hyprland")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(rows["rofi"][:3], ["ok", "core", "Core"])
        self.assertEqual(rows["rofi"][4], "1.2.3")

    def test_a_missing_core_piece_fails_the_run(self):
        self.provide(self.MINT_CORE)
        self.sb.remove("feh")
        result, rows = self.doctor("--profile", "mint-xfce")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(rows["feh"][:2], ["miss", "core"])
        self.assertEqual(rows["feh"][4], "apt install feh")

    def test_a_missing_optional_tool_does_not_fail_the_run(self):
        self.provide(self.MINT_CORE)
        result, rows = self.doctor("--profile", "mint-xfce")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(rows["maim"][:2], ["miss", "opt"])

    def test_arch_hints_use_pacman_packages(self):
        self.provide(self.ARCH_CORE)
        _, rows = self.doctor("--profile", "arch-hyprland")
        self.assertEqual(rows["wf-recorder"][4], "pacman -S wf-recorder")
        self.assertEqual(rows["night-light"][4], "pacman -S hyprsunset")

    def test_terminal_is_ghostty(self):
        self.provide(("rofi", "notify-send", "i3", "picom", "feh", "xclip", "ghostty"))
        _, rows = self.doctor("--profile", "mint-xfce")
        self.assertEqual(rows["terminal"][0], "ok")
        self.sb.remove("ghostty")
        result, rows = self.doctor("--profile", "mint-xfce")
        self.assertEqual((result.returncode, rows["terminal"][0]), (1, "miss"))

    def test_running_checks_are_skipped_without_a_session_and_run_with_one(self):
        self.provide(self.MINT_CORE)
        _, rows = self.doctor("--profile", "mint-xfce")
        self.assertNotIn("notifications", rows)
        self.sb.stub("pgrep", "exit 0", log=False)
        self.sb.stub("busctl", "echo 'org.freedesktop.Notifications 1 xfce4-notifyd'", log=False)
        self.sb.stub("i3-msg", "exit 0", log=False)
        result, rows = self.doctor("--profile", "mint-xfce", env={"DISPLAY": ":0"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(rows["notifications"][:2], ["ok", "core"])
        self.assertEqual(rows["quickshell"][1], "opt")

    def test_a_dead_notification_daemon_or_compositor_is_a_core_failure(self):
        self.provide(self.MINT_CORE)
        self.sb.stub("pgrep", "exit 1", log=False)
        self.sb.stub("busctl", "true", log=False)
        self.sb.stub("i3-msg", "exit 1", log=False)
        result, rows = self.doctor("--profile", "mint-xfce", env={"DISPLAY": ":0"})
        self.assertEqual(result.returncode, 1)
        self.assertEqual(rows["notifications"][:2], ["miss", "core"])
        # quickshell stopping must never fail a Mint session.
        self.assertEqual(rows["quickshell"][:2], ["miss", "opt"])

    def test_quickshell_stopped_is_core_on_arch(self):
        self.provide(self.ARCH_CORE)
        self.sb.stub("pgrep", "exit 1", log=False)
        self.sb.stub("busctl", "echo 'org.freedesktop.Notifications 1 x'", log=False)
        self.sb.stub("hyprctl", "exit 0", log=False)
        result, _ = self.doctor("--profile", "arch-hyprland", env={"WAYLAND_DISPLAY": "wayland-1"})
        self.assertEqual(result.returncode, 1)

    def test_the_table_summarises_the_counts(self):
        self.provide(self.MINT_CORE)
        result = self.sb.run("croissant-doctor", "--profile", "mint-xfce")
        self.assertEqual(result.returncode, 0)
        self.assertIn("✔ rofi", result.stdout)
        self.assertIn("✘ maim", result.stdout)
        self.assertRegex(result.stdout, r"\d+ ok · \d+ optional missing · 0 core missing")

    def test_profile_is_detected_from_the_session(self):
        self.provide(self.ARCH_CORE)
        result = self.sb.run("croissant-doctor", env={"WAYLAND_DISPLAY": "wayland-1"})
        self.assertIn("arch-hyprland · Wayland", result.stdout)
        result = self.sb.run("croissant-doctor", env={"DISPLAY": ":0"})
        self.assertIn("mint-xfce · X11", result.stdout)

    def test_unknown_profile_is_rejected(self):
        self.assertEqual(self.sb.run("croissant-doctor", "--profile", "x").returncode, 2)


if __name__ == "__main__":
    unittest.main()
