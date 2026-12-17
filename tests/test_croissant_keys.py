import importlib.machinery
import importlib.util
from pathlib import Path
import subprocess
import sys
import unittest


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "home/common/.local/scripts/croissant-keys"
I3_CONFIG = ROOT / "home/mint-xfce/.config/i3/config"
HYPR_BINDS = ROOT / "home/arch-hyprland/.config/hypr/keybinds.lua"

I3 = """
set $mod Mod4
bindsym $mod+q kill

## Apps
#: Terminal
bindsym $mod+Return exec --no-startup-id foot
# a plain comment is not a description
#: Focus window
bindsym $mod+h focus left
bindsym $mod+Left focus left

## Workspaces
#: Go to workspace
bindsym $mod+1 workspace 1
bindsym $mod+2 workspace 2
bindsym $mod+3 workspace 3

#: -
bindsym $mod+x exec secret

bindsym --release Ctrl+Mod1+Delete exec xfce4-session-logout

mode "resize" {
    bindsym h resize shrink width 10 px
}
"""

LUA = '''
local mod = "SUPER"
local bin = "/x"
-- ## Apps
hl.bind(mod .. " + Return", hl.dsp.exec_cmd("uwsm app -- ghostty")) -- Terminal
hl.bind(mod .. " + B", hl.dsp.exec_cmd("brave --ozone-platform=wayland")) -- Browser
hl.bind(mod .. " + SHIFT + K", hl.dsp.exec_cmd(bin .. "/keys"))
for i = 1, 5 do
    hl.bind(mod .. " + " .. i, hl.dsp.focus({ workspace = i }))
end
-- @key SUPER+1-5 | Go to workspace

-- ## System
--: Exit
hl.bind("CTRL + ALT + Delete", hl.dsp.exit())
hl.bind("Print", hl.dsp.exec_cmd("grim x")) -- Screenshot
--: -
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
'''


def load():
    loader = importlib.machinery.SourceFileLoader("croissant_keys", str(SCRIPT))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


class Humanise(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.keys = load()

    def test_modifiers_are_named_and_ordered(self):
        v = {"$mod": "Mod4"}
        self.assertEqual(self.keys.humanise(["$mod", "Shift", "n"], v), "SUPER+SHIFT+N")
        self.assertEqual(self.keys.humanise(["Shift", "Mod1", "Ctrl", "$mod", "x"], v), "SUPER+CTRL+ALT+SHIFT+X")

    def test_special_keys(self):
        self.assertEqual(self.keys.humanise(["Mod4", "Return"]), "SUPER+ENTER")
        self.assertEqual(self.keys.humanise(["XF86AudioMute"]), "MUTE")
        self.assertEqual(self.keys.humanise(["Mod4", "mouse:272"]), "SUPER+MOUSE L")

    def test_a_modifier_name_as_the_key_is_a_key(self):
        self.assertEqual(self.keys.humanise(["SUPER", "Super_L"]), "SUPER+SUPER_L")


class ParseI3(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.keys = load()
        cls.found = cls.keys.parse_i3(I3)

    def test_description_applies_to_the_block_below_it(self):
        focus = [b for b in self.found if b.description == "Focus window"]
        self.assertEqual([b.keys for b in focus], ["SUPER+H", "SUPER+←"])

    def test_sections_follow_the_headers(self):
        by_key = {b.keys: b.section for b in self.found}
        self.assertEqual(by_key["SUPER+ENTER"], "Apps")
        self.assertEqual(by_key["SUPER+1"], "Workspaces")
        self.assertEqual(by_key["SUPER+Q"], "Other")

    def test_unannotated_binding_shows_its_command(self):
        quit_ = next(b for b in self.found if b.keys == "SUPER+Q")
        self.assertEqual(quit_.description, "kill")
        self.assertEqual(next(b for b in self.found if b.keys == "CTRL+ALT+DEL").description, "xfce4-session-logout")

    def test_hidden_and_mode_bindings_are_skipped(self):
        keys = [b.keys for b in self.found]
        self.assertNotIn("SUPER+X", keys)
        self.assertNotIn("H", keys)

    def test_a_blank_line_ends_a_description(self):
        self.assertNotEqual(next(b for b in self.found if b.keys == "CTRL+ALT+DEL").description, "Go to workspace")


class ParseLua(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.keys = load()
        cls.found = cls.keys.parse_lua(LUA)

    def test_trailing_comment_is_the_description_even_with_dashes_in_strings(self):
        by_key = {b.keys: b for b in self.found}
        self.assertEqual(by_key["SUPER+ENTER"].description, "Terminal")
        self.assertEqual(by_key["SUPER+B"].description, "Browser")  # the "--ozone" in the command is not a comment

    def test_variables_are_resolved(self):
        by_key = {b.keys: b for b in self.found}
        self.assertIn("SUPER+SHIFT+K", by_key)  # names resolve through local variables
        self.assertEqual(by_key["SUPER+SHIFT+K"].command, "/x/keys")

    def test_loop_bindings_use_the_explicit_key_entry(self):
        entries = [b for b in self.found if b.description == "Go to workspace"]
        self.assertEqual([b.keys for b in entries], ["SUPER+1-5"])

    def test_dynamic_binds_without_an_entry_are_skipped(self):
        self.assertFalse([b for b in self.found if b.keys.endswith("+I")])

    def test_preceding_description_hiding_and_sections(self):
        by_key = {b.keys: b for b in self.found}
        self.assertEqual(by_key["CTRL+ALT+DEL"].description, "Exit")
        self.assertEqual(by_key["CTRL+ALT+DEL"].section, "System")
        self.assertEqual(by_key["PRINT"].description, "Screenshot")
        self.assertNotIn("SUPER+MOUSE L", by_key)


class Presentation(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.keys = load()

    def test_compress_folds_numbered_and_letter_runs(self):
        c = self.keys.compress
        self.assertEqual(c(["SUPER+1", "SUPER+2", "SUPER+3", "SUPER+4"]), "SUPER+1-4")
        self.assertEqual(c(["SUPER+H", "SUPER+J"]), "SUPER+HJ")
        self.assertEqual(c(["SUPER+H", "SUPER+←"]), "SUPER+H / SUPER+←")
        self.assertEqual(c(["SUPER+D", "SUPER+CTRL+C"]), "SUPER+D / SUPER+CTRL+C")

    def test_same_description_shares_a_row_and_other_goes_last(self):
        sections = self.keys.group(self.keys.parse_i3(I3))
        self.assertEqual([name for name, _ in sections], ["Apps", "Workspaces", "Other"])
        apps = dict((text, keys) for keys, text in sections[0][1])
        self.assertEqual(apps["Focus window"], "SUPER+H / SUPER+←")
        workspaces = dict((text, keys) for keys, text in sections[1][1])
        self.assertEqual(workspaces["Go to workspace"], "SUPER+1-3")

    def test_plain_rendering_aligns_the_description_column(self):
        text = self.keys.render_text(self.keys.group(self.keys.parse_i3(I3)))
        self.assertIn("APPS\n", text)
        rows = [l for l in text.splitlines() if "Terminal" in l or "Focus window" in l]
        self.assertEqual(len({l.index("Terminal") if "Terminal" in l else l.index("Focus window") for l in rows}), 1)

    def test_rofi_rows_have_nonselectable_headers_and_escaped_text(self):
        sections = [("A&B", [("SUPER+X", "Fish <&> chips")])]
        rows = self.keys.render_rows(sections)
        self.assertIn("\0nonselectable\x1ftrue", rows[0])
        self.assertIn("A&amp;B", rows[0])
        self.assertIn("Fish &lt;&amp;&gt; chips", rows[1])


class ShippedConfigs(unittest.TestCase):
    """The real configs must parse into annotated, conflict-free cheatsheets."""

    @classmethod
    def setUpClass(cls):
        cls.keys = load()

    def check(self, path):
        found = self.keys.parse_file(str(path))
        self.assertGreater(len(found), 30)
        sections = [name for name, _ in self.keys.group(found)]
        self.assertNotIn("Other", sections, "every shipped binding should be annotated")
        wanted = {"SUPER+ALT+SPACE": "System menu", "PRINT": "Screenshot region",
                  "SHIFT+PRINT": "Screenshot screen", "ALT+PRINT": "Record screen"}
        by_key = {b.keys: b.description for b in found}
        for keys, text in wanted.items():
            self.assertEqual(by_key.get(keys), text, keys)

    def test_i3_config(self):
        self.check(I3_CONFIG)

    def test_hyprland_binds(self):
        self.check(HYPR_BINDS)

    def test_no_duplicate_chords_in_one_profile(self):
        for path in (I3_CONFIG, HYPR_BINDS):
            found = [b.keys for b in self.keys.parse_file(str(path)) if "-" not in b.keys.split("+")[-1]]
            dupes = {k for k in found if found.count(k) > 1}
            self.assertFalse(dupes, f"{path.name}: {dupes}")

    def test_cli_print(self):
        done = subprocess.run([sys.executable, str(SCRIPT), "--print", "--source", str(I3_CONFIG)],
                              capture_output=True, text=True, check=True)
        self.assertRegex(done.stdout, r"SUPER\+ALT\+SPACE\s+System menu")

    def test_cli_reports_a_missing_source(self):
        done = subprocess.run([sys.executable, str(SCRIPT), "--print", "--source", "/nonexistent"],
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 1)


if __name__ == "__main__":
    unittest.main()
