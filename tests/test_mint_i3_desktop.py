import importlib.machinery
import importlib.util
from pathlib import Path
import unittest


SCRIPT = (
    Path(__file__).resolve().parents[1]
    / "home/mint-xfce/.local/scripts/i3-desktop"
)


def output(name, *, primary=False, active=True):
    return {"name": name, "primary": primary, "active": active}


def node(kind, **properties):
    return {"type": kind, "nodes": [], **properties}


class I3DesktopTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        loader = importlib.machinery.SourceFileLoader("i3_desktop", str(SCRIPT))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        cls.desktop = importlib.util.module_from_spec(spec)
        loader.exec_module(cls.desktop)

    def test_prefers_the_primary_external_output(self):
        monitors = [output("eDP-1"), output("DP-1"), output("DP-2", primary=True)]
        self.assertEqual(self.desktop.workspace_outputs(monitors), {
            0: "eDP-1", 1: "DP-2", 2: "DP-2", 3: "DP-2", 4: "DP-2", 5: "DP-2",
        })

    def test_uses_an_external_output_when_xfce_keeps_the_laptop_primary(self):
        monitors = [output("DP-2", active=False), output("eDP", primary=True), output("HDMI-1")]
        targets = self.desktop.workspace_outputs(monitors)
        self.assertEqual((targets[0], targets[2]), ("eDP", "HDMI-1"))

    def test_uses_the_second_output_for_workspace_zero_without_a_laptop_connector(self):
        monitors = [output("Virtual-1"), output("Virtual-2", primary=True)]
        targets = self.desktop.workspace_outputs(monitors)
        self.assertEqual((targets[0], targets[2]), ("Virtual-1", "Virtual-2"))

    def test_internal_only_and_external_only(self):
        for name in ("eDP-1", "HDMI-1"):
            with self.subTest(name=name):
                self.assertEqual(set(self.desktop.workspace_outputs([output(name)]).values()), {name})

    def test_move_commands_rehome_only_misplaced_workspaces(self):
        workspaces = [
            {"id": 101, "num": 0, "output": "eDP-1"},
            {"id": 102, "num": 2, "output": "eDP-1"},
            {"id": 107, "num": 7, "output": "eDP-1"},
        ]
        targets = self.desktop.workspace_outputs([output("eDP-1"), output("HDMI-1")])
        self.assertEqual(self.desktop.workspace_moves(workspaces, targets), [
            '[con_id=102] move workspace to output "HDMI-1"',
        ])

    def test_shows_workspace_zero_before_rehoming_the_last_numbered_workspace(self):
        workspaces = [
            {"id": 101, "num": 0, "output": "eDP-1", "visible": False},
            {"id": 102, "num": 2, "output": "eDP-1", "visible": True},
        ]
        targets = self.desktop.workspace_outputs([output("eDP-1"), output("HDMI-1")])
        self.assertEqual(self.desktop.prepare_laptop_workspace(workspaces, targets), [
            "workspace number 0",
        ])

    def test_next_split_follows_the_focused_tile_aspect_ratio(self):
        tile = node("con", id=17, window=12, focused=True, rect={"width": 900, "height": 600})
        workspace = node("workspace", num=2, nodes=[tile], layout="splith", fullscreen_mode=1)
        self.assertEqual(self.desktop.tiling_command(workspace), "[con_id=17] split h")
        tile["rect"] = {"width": 450, "height": 600}
        self.assertEqual(self.desktop.tiling_command(workspace), "[con_id=17] split v")

    def test_ignores_tabs_fullscreen_and_floating_windows(self):
        tile = node("con", id=17, window=12, focused=True, rect={"width": 900, "height": 600})
        workspace = node("workspace", num=2, nodes=[tile], layout="tabbed")
        self.assertIsNone(self.desktop.tiling_command(workspace))
        workspace["layout"] = "splith"
        tile["fullscreen_mode"] = 1
        self.assertIsNone(self.desktop.tiling_command(workspace))
        tile["fullscreen_mode"] = 0
        workspace["nodes"] = []
        workspace["floating_nodes"] = [tile]
        self.assertIsNone(self.desktop.tiling_command(workspace))


if __name__ == "__main__":
    unittest.main()
