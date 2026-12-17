import importlib.machinery
import importlib.util
from pathlib import Path
from unittest import mock
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "home/mint-xfce/.local/scripts/i3-displays"


class DisplayRoleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        loader = importlib.machinery.SourceFileLoader("i3_displays", str(SCRIPT))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        cls.displays = importlib.util.module_from_spec(spec)
        loader.exec_module(cls.displays)

    def test_the_laptop_connector_is_the_internal_screen(self):
        self.assertEqual(self.displays.roles(["DP-2", "eDP-1"]), ("eDP-1", "DP-2"))

    def test_without_a_laptop_connector_the_first_output_stands_in(self):
        self.assertEqual(self.displays.roles(["Virtual-1", "Virtual-2"]), ("Virtual-1", "Virtual-2"))

    def test_a_single_screen_has_no_external(self):
        self.assertEqual(self.displays.roles(["HDMI-1"]), (None, "HDMI-1"))
        with mock.patch.object(self.displays, "connected", return_value=["HDMI-1"]):
            self.assertEqual(self.displays.apply("extend"), 1)


if __name__ == "__main__":
    unittest.main()
