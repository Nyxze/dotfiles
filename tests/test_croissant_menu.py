import importlib.machinery
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import sys
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "home/common/.local/scripts/croissant-menu"
SIDEBAR = ROOT / "home/common/.config/quickshell/croissant/panels/Sidebar.qml"


def load():
    loader = importlib.machinery.SourceFileLoader("croissant_menu", str(SCRIPT))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


class FakeEnv:
    """Scripted rofi: `picks` are labels to choose (None = Esc), in order."""

    def __init__(self, menu, picks, state=None, wayland=True):
        self.menu = menu
        self.picks = list(picks)
        self.state = state or {}
        self.wayland = wayland
        self.session = "wayland" if wayland else "x11"
        self.shown = []
        self.spawned = []
        self.notices = []

    def capture(self, argv):
        return self.state.get(tuple(argv))

    def notify(self, text):
        self.notices.append(text)

    def spawn(self, argv, delay=0.0):
        self.spawned.append(argv)

    def run_and_wait(self, argv):
        self.spawned.append(list(argv))
        if argv[:2] == ("croissant-wallpaper", "set"):
            self.state[("croissant-wallpaper", "current")] = argv[2]

    def qs(self):
        return "qs"

    def terminal(self, argv):
        return ["term", *argv]

    def drun(self):
        return ["rofi", "-show", "drun"]

    def choose(self, rows, crumb, prompt, selected=None, urgent=(), active=()):
        self.shown.append((crumb, prompt, rows, tuple(urgent), tuple(active)))
        pick = self.picks.pop(0)
        if pick is None:
            return None
        labels = [re.sub(r"<[^>]+>", "", row).strip() for row in rows]
        return next(i for i, label in enumerate(labels) if pick in label)


class MenuTree(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.menu = load()

    def test_top_level_is_the_documented_order(self):
        labels = [item.label for item in self.menu.TREE["main"].items]
        self.assertEqual(labels, ["Apps", "Capture", "Style", "Setup", "System", "Update", "About"])

    def test_every_submenu_target_exists_and_ids_are_unique(self):
        for menu_id, menu in self.menu.TREE.items():
            ids = [item.id for item in menu.items]
            self.assertEqual(len(ids), len(set(ids)), menu_id)
            for item in menu.items:
                if item.act.kind == "menu":
                    self.assertIn(item.act.args[0], self.menu.TREE)

    def test_only_known_action_kinds(self):
        known = {"menu", "run", "term", "qs", "session", "drun", "back"}
        for menu in self.menu.TREE.values():
            for item in menu.items:
                self.assertIn(item.act.kind, known)

    def test_setup_opens_real_sidebar_pages(self):
        pages = set(re.findall(r'key:\s*"(\w+)"', SIDEBAR.read_text()))
        for item in self.menu.TREE["setup"].items:
            if item.act.kind == "qs":
                self.assertIn(item.act.args[2], pages)

    def test_destructive_system_actions_need_confirmation(self):
        items = {item.id: item for item in self.menu.TREE["system"].items}
        for name in ("logout", "restart", "shutdown"):
            self.assertTrue(items[name].confirm, name)
        for name in ("lock", "suspend"):
            self.assertFalse(items[name].confirm, name)

    def test_print_dumps_the_tree_without_running_anything(self):
        done = subprocess.run([sys.executable, str(SCRIPT), "--print"], capture_output=True, text=True, check=True)
        tree = json.loads(done.stdout)
        self.assertEqual(set(tree), set(self.menu.TREE))
        record = next(i for i in tree["capture"]["items"] if i["id"] == "record")
        self.assertEqual(record["probe"]["argv"], ["croissant-record", "status"])

    def test_unknown_submenu_is_rejected(self):
        done = subprocess.run([sys.executable, str(SCRIPT), "nope"], capture_output=True, text=True)
        self.assertNotEqual(done.returncode, 0)


class MenuBehaviour(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.menu = load()

    def run_menu(self, picks, **kwargs):
        env = FakeEnv(self.menu, picks, **kwargs)
        self.menu.navigate(env)
        return env

    def test_selecting_a_leaf_runs_it_and_closes(self):
        env = self.run_menu(["Capture", "Screenshot region"])
        self.assertEqual(env.spawned, [["croissant-capture", "region"]])

    def test_breadcrumb_is_the_path(self):
        env = self.run_menu(["Capture", None, None])
        self.assertEqual([(c, p) for c, p, *_ in env.shown], [("", "Menu"), ("Menu", "Capture"), ("", "Menu")])
        self.assertEqual(env.spawned, [])

    def test_escape_at_the_top_closes_without_acting(self):
        env = self.run_menu([None])
        self.assertEqual(env.spawned, [])

    def test_record_label_follows_the_real_state(self):
        probe = ("croissant-record", "status")
        idle = self.run_menu(["Capture", "Record screen"], state={probe: "idle"})
        self.assertEqual(idle.spawned, [["croissant-record", "toggle"]])
        live = self.run_menu(["Capture", "Stop recording"], state={probe: "recording"})
        self.assertEqual(live.spawned, [["croissant-record", "toggle"]])
        rows, urgent = live.shown[1][2], live.shown[1][3]
        self.assertTrue(any("Stop recording" in row for row in rows))
        self.assertEqual(len(urgent), 1)

    def test_night_light_shows_its_state(self):
        env = self.run_menu(["Style", None, None], state={("croissant-nightlight", "status"): "on"})
        _, _, rows, urgent, active = env.shown[1]
        night = next(i for i, row in enumerate(rows) if "Night light" in row)
        self.assertIn("on", rows[night])
        self.assertEqual(active, (night,))

    def test_wallpaper_list_comes_from_the_command_and_marks_the_current_one(self):
        state = {("croissant-wallpaper", "list", "--paths"):
                 "wire\t/wallpapers/wire.png\namber\t/wallpapers/amber.png\nmono\t/wallpapers/mono.png",
                 ("croissant-wallpaper", "current"): "amber"}
        env = self.run_menu(["Style", "Choose wallpaper", "mono", "wire", None, None, None], state=state)
        self.assertEqual(env.spawned, [["croissant-wallpaper", "set", "mono"],
                                       ["croissant-wallpaper", "set", "wire"]])
        rows, active = env.shown[2][2], env.shown[2][4]
        self.assertEqual(len(rows), 3)
        self.assertEqual(active, (1,))
        self.assertIn("\0icon\x1f/wallpapers/amber.png", rows[1])
        self.assertIn("current", rows[1])
        self.assertEqual(env.shown[3][4], (2,))
        self.assertEqual(env.shown[4][4], (0,))
        self.assertEqual(env.shown[5][1], "Style")

    def test_wallpaper_cycle_stays_in_style(self):
        env = self.run_menu(["Style", "Next wallpaper", "Previous wallpaper", None, None])
        self.assertEqual(env.spawned, [["croissant-wallpaper", "next"],
                                       ["croissant-wallpaper", "prev"]])
        self.assertEqual([shown[1] for shown in env.shown], ["Menu", "Style", "Style", "Style", "Menu"])

    def test_wallpaper_rows_use_the_gallery_rofi_layout(self):
        env = self.menu.Env()
        with patch.object(self.menu.shutil, "which", return_value="/usr/bin/rofi"), \
             patch.object(self.menu.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, "0", "")) as call:
            row = "scene\0icon\x1f/wallpapers/scene.png"
            self.assertEqual(env.choose([row], "Menu › Style", "Wallpaper", selected=0, active=[0]), 0)
            args, kwargs = call.call_args
            self.assertIn("-show-icons", args[0])
            self.assertIn(self.menu.GALLERY_THEME, args[0])
            self.assertEqual(kwargs["input"], row)

    def test_restart_asks_first_and_cancel_runs_nothing(self):
        env = self.run_menu(["System", "Restart", "Cancel", None, None])
        self.assertEqual(env.spawned, [])
        self.assertEqual(env.shown[2][1], "Restart?")
        self.assertEqual(env.shown[2][0], "Menu › System")
        self.assertTrue(env.shown[2][2][0].endswith("Cancel"))  # the safe row is first

    def test_restart_runs_only_after_confirmation(self):
        env = self.run_menu(["System", "Restart", "Yes, restart"])
        self.assertEqual(env.spawned, [["systemctl", "reboot"]])

    def test_escape_leaves_the_confirmation_without_acting(self):
        env = self.run_menu(["System", "Shut down", None, None, None])
        self.assertEqual(env.spawned, [])

    def test_lock_and_logout_use_the_session_commands(self):
        wayland = self.run_menu(["System", "Log out", "Yes, log out"])
        self.assertEqual(wayland.spawned, [["uwsm", "stop"]])
        x11 = self.run_menu(["System", "Log out", "Yes, log out"], wayland=False)
        self.assertEqual(x11.spawned, [["xfce4-session-logout", "--logout"]])
        lock = self.run_menu(["System", "Lock"], wayland=False)
        self.assertEqual(lock.spawned, [["xflock4"]])

    def test_setup_pages_call_the_quickshell_ipc(self):
        env = self.run_menu(["Setup", "Bluetooth"])
        self.assertEqual(env.spawned, [["qs", "-c", "croissant", "ipc", "call", "sidebar", "page", "bluetooth"]])

    def test_about_and_update_open_in_a_terminal(self):
        self.assertEqual(self.run_menu(["About"]).spawned, [["term", "croissant-about"]])
        self.assertEqual(self.run_menu(["Update"]).spawned, [["term", "croissant-update", "--hold"]])

    def test_terminal_command_waits_once(self):
        env = self.menu.Env()
        env.which = lambda name: "/bin/" + name if name == "ghostty" else None
        about = env.terminal(["croissant-about"])
        self.assertIn("read -r _", about[-1])
        self.assertIn("--title=croissant-about", about)
        self.assertNotIn("read -r _", env.terminal(["croissant-update", "--hold"])[-1])

    def test_a_missing_list_command_is_reported_and_closes_the_level(self):
        env = self.run_menu(["Style", "Choose wallpaper", None, None])
        self.assertTrue(env.notices)

    def test_rows_are_escaped_for_markup(self):
        rows, _, _ = self.menu.render(FakeEnv(self.menu, []), self.menu.Menu("x", (
            self.menu.Item("a", "R&D <b>", "G", self.menu.run("x")),)))
        self.assertIn("R&amp;D &lt;b&gt;", rows[0])


if __name__ == "__main__":
    unittest.main()
