import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class ManagedHome(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.base = Path(self.temporary.name)
        self.repo = self.base / "repo"
        self.home = self.base / "home"
        (self.repo / "scripts/lib").mkdir(parents=True)
        (self.repo / "home/common/.config/example").mkdir(parents=True)
        (self.repo / "home/arch-hyprland/.config/example").mkdir(parents=True)
        (self.repo / "home/mint-xfce/.config/example").mkdir(parents=True)
        self.home.mkdir()

        for path in ("apply-config", "capture-config", "scripts/lib/managed-home.sh"):
            destination = self.repo / path
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / path, destination)
            destination.chmod(0o755)

        self.common_file = self.repo / "home/common/.config/example/common"
        self.common_file.write_text("common\n")
        self.profile_file = self.repo / "home/arch-hyprland/.config/example/profile"
        self.profile_file.write_text("profile\n")

    def tearDown(self):
        self.temporary.cleanup()

    def run_command(self, command, *arguments):
        environment = os.environ.copy()
        environment["HOME"] = str(self.home)
        environment["XDG_STATE_HOME"] = str(self.home / ".local/state")
        return subprocess.run(
            [str(self.repo / command), "--profile", "arch-hyprland", *arguments],
            env=environment,
            capture_output=True,
            text=True,
        )

    def test_round_trip_preserves_newer_side(self):
        deployed = self.run_command("apply-config", "example")
        self.assertEqual(deployed.returncode, 0, deployed.stderr)

        live_file = self.home / ".config/example/common"
        live_file.write_text("application\n")
        future = time.time() + 10
        os.utime(live_file, (future, future))

        blocked = self.run_command("apply-config", "example")
        self.assertNotEqual(blocked.returncode, 0)
        self.assertEqual(self.common_file.read_text(), "common\n")

        captured = self.run_command("capture-config", "example")
        self.assertEqual(captured.returncode, 0, captured.stderr)
        self.assertEqual(self.common_file.read_text(), "application\n")

    def test_deploy_rejects_live_change_even_when_source_is_newer(self):
        self.assertEqual(self.run_command("apply-config", "example").returncode, 0)
        live_file = self.home / ".config/example/common"
        live_file.write_text("personal setting\n")
        self.common_file.write_text("new repository default\n")
        future = time.time() + 10
        os.utime(self.common_file, (future, future))

        result = self.run_command("apply-config", "example")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("last synchronized copy", result.stdout)
        self.assertEqual(live_file.read_text(), "personal setting\n")

    def test_deploy_copies_changed_contents_with_matching_size_and_mtime(self):
        self.assertEqual(self.run_command("apply-config", ".config/example/common").returncode, 0)
        live_file = self.home / ".config/example/common"
        synchronized = live_file.stat()
        self.common_file.write_text("update\n")
        os.utime(self.common_file, ns=(synchronized.st_atime_ns, synchronized.st_mtime_ns))

        result = self.run_command("apply-config", ".config/example/common")

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(live_file.read_text(), "update\n")

    def test_deploy_restores_execute_permission_on_an_identical_helper(self):
        self.common_file.chmod(0o755)
        self.assertEqual(self.run_command("apply-config", ".config/example/common").returncode, 0)
        live_file = self.home / ".config/example/common"
        live_file.chmod(0o644)

        plan = self.run_command("apply-config", "--dry-run", ".config/example/common")
        self.assertIn("update .config/example/common", plan.stdout)
        result = self.run_command("apply-config", ".config/example/common")

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue(os.access(live_file, os.X_OK))

    def test_capture_rejects_repository_change_even_when_live_is_newer(self):
        self.assertEqual(self.run_command("apply-config", "example").returncode, 0)
        self.common_file.write_text("repository change\n")
        live_file = self.home / ".config/example/common"
        live_file.write_text("live change\n")
        future = time.time() + 10
        os.utime(live_file, (future, future))

        result = self.run_command("capture-config", "example")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.common_file.read_text(), "repository change\n")

    def test_capture_updates_baseline_for_later_deploy(self):
        self.assertEqual(self.run_command("apply-config", "example").returncode, 0)
        live_file = self.home / ".config/example/common"
        live_file.write_text("captured setting\n")
        self.assertEqual(self.run_command("capture-config", "example").returncode, 0)
        self.common_file.write_text("next repository change\n")

        result = self.run_command("apply-config", "example")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(live_file.read_text(), "next repository change\n")

    def test_exact_path_capture_leaves_other_files_untouched(self):
        self.assertEqual(self.run_command("apply-config", "example").returncode, 0)
        live_common = self.home / ".config/example/common"
        live_profile = self.home / ".config/example/profile"
        live_common.write_text("capture this\n")
        live_profile.write_text("leave this live\n")

        result = self.run_command("capture-config", ".config/example/common")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.common_file.read_text(), "capture this\n")
        self.assertEqual(self.profile_file.read_text(), "profile\n")
        self.assertEqual(live_profile.read_text(), "leave this live\n")

    def test_profile_overlays_common_file(self):
        self.profile_file.unlink()
        profile_override = self.repo / "home/arch-hyprland/.config/example/common"
        profile_override.write_text("profile override\n")

        deployed = self.run_command("apply-config", "example")
        self.assertEqual(deployed.returncode, 0, deployed.stderr)
        self.assertEqual(
            (self.home / ".config/example/common").read_text(), "profile override\n"
        )

    def test_cleanup_removes_only_previously_deployed_files(self):
        deployed = self.run_command("apply-config", "example")
        self.assertEqual(deployed.returncode, 0, deployed.stderr)

        unmanaged = self.home / ".config/example/application-owned"
        unmanaged.write_text("keep\n")
        self.profile_file.unlink()

        deployed = self.run_command("apply-config", "example")
        self.assertEqual(deployed.returncode, 0, deployed.stderr)
        self.assertFalse((self.home / ".config/example/profile").exists())
        self.assertEqual(unmanaged.read_text(), "keep\n")

    def test_unknown_component_fails(self):
        result = self.run_command("apply-config", "missing")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("not managed", result.stdout)

    def test_unknown_filter_blocks_valid_files_before_deploy(self):
        result = self.run_command("apply-config", "example", ".config/example/missing")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.home / ".config/example/common").exists())

    def test_multiple_exact_paths_deploy_together(self):
        result = self.run_command(
            "apply-config", ".config/example/common", ".config/example/profile"
        )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual((self.home / ".config/example/common").read_text(), "common\n")
        self.assertEqual((self.home / ".config/example/profile").read_text(), "profile\n")

    def test_dry_run_reports_paths_without_creating_files_or_state(self):
        result = self.run_command("apply-config", "--dry-run", "example")

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("create .config/example/common", result.stdout)
        self.assertIn("create .config/example/profile", result.stdout)
        self.assertEqual(list(self.home.iterdir()), [])

    def test_dry_run_checks_all_conflicts(self):
        live = self.home / ".config/example"
        live.mkdir(parents=True)
        (live / "common").write_text("personal common setting\n")
        (live / "profile").write_text("personal profile setting\n")

        result = self.run_command("apply-config", "--dry-run", "example")

        self.assertNotEqual(result.returncode, 0)
        self.assertIn(".config/example/common: the destination differs", result.stdout)
        self.assertIn(".config/example/profile: the destination differs", result.stdout)
        self.assertEqual((live / "common").read_text(), "personal common setting\n")
        self.assertEqual((live / "profile").read_text(), "personal profile setting\n")
        self.assertFalse((self.home / ".local/state").exists())

    def ignore(self, *paths):
        (self.repo / "apply-config-ignore").write_text("# app-owned\n" + "\n".join(paths) + "\n")

    def test_ignored_file_is_copied_once_and_then_left_alone(self):
        self.ignore(".config/example/common")
        self.assertEqual(self.run_command("apply-config", "example").returncode, 0)
        live = self.home / ".config/example/common"
        self.assertEqual(live.read_text(), "common\n")

        live.write_text("rewritten by the application\n")
        self.common_file.write_text("new repository version\n")
        result = self.run_command("apply-config", "example")

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(live.read_text(), "rewritten by the application\n")
        state = (self.home / ".local/state/dotfiles/deployed-files/arch-hyprland").read_text()
        self.assertNotIn(".config/example/common", state)
        self.assertIn(".config/example/profile", state)

    def test_ignored_file_dropped_from_old_state_is_not_removed(self):
        self.assertEqual(self.run_command("apply-config", "example").returncode, 0)
        self.ignore(".config/example/common")
        self.common_file.unlink()
        result = self.run_command("apply-config", "example")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue((self.home / ".config/example/common").exists())

    def test_ignored_file_is_not_captured_and_dry_run_skips_it(self):
        self.ignore(".config/example/common")
        self.assertEqual(self.run_command("apply-config", "example").returncode, 0)
        (self.home / ".config/example/common").write_text("application\n")
        dry = self.run_command("apply-config", "--dry-run", "example")
        self.assertEqual(dry.returncode, 0, dry.stdout + dry.stderr)
        self.assertIn("skip .config/example/common", dry.stdout)
        captured = self.run_command("capture-config", "example")
        self.assertEqual(captured.returncode, 0, captured.stdout + captured.stderr)
        self.assertEqual(self.common_file.read_text(), "common\n")

    def test_mint_profile_deploy_is_idempotent(self):
        environment = os.environ.copy()
        environment["HOME"] = str(self.home)
        environment["XDG_STATE_HOME"] = str(self.home / ".local/state")
        command = [str(self.repo / "apply-config"), "--profile", "mint-xfce", "example"]

        first = subprocess.run(command, env=environment, capture_output=True, text=True)
        second = subprocess.run(command, env=environment, capture_output=True, text=True)

        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertEqual(second.returncode, 0, second.stderr)


if __name__ == "__main__":
    unittest.main()
