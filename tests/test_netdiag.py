import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[1] / "home/common/.local/scripts/netdiag"


class NetdiagTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.directory = Path(self.tmp.name)
        self.env = dict(os.environ, PATH=str(self.directory))
        self.stub("ip", '''
import json, sys
args = sys.argv[1:]
if "get" in args:
    print(json.dumps([{"dev": "testwifi", "dst": args[-1]}]))
elif "default" in args:
    print(json.dumps([] if "-6" in args else [{"dev": "testwifi", "gateway": "10.20.30.1"}]))
else:
    print(json.dumps([{ "ifname": "testwifi", "operstate": "UP", "addr_info": [{"local": "10.20.30.9", "prefixlen": 24}]}]))
''')
        self.stub("ping", '''
import sys
target = sys.argv[-1]
times = [1, 2, 3, 4, 200] if target != "127.0.0.1" else [0.1] * 5
for i, elapsed in enumerate(times, 1):
    print(f"64 bytes from {target}: icmp_seq={i} ttl=64 time={elapsed} ms")
print("5 packets transmitted, 5 received, 0% packet loss")
''')
        self.stub("iw", '''
import sys
args = sys.argv[1:]
if args == ["dev"]:
    print("phy#0\\n\\tInterface testwifi\\n\\t\\ttype managed")
elif "info" in args:
    print("Interface testwifi\\n\\tchannel 44 (5220 MHz), width: 80 MHz, center1: 5210 MHz")
elif "link" in args:
    print("Connected to 00:11:22:33:44:55\\n\\tSSID: Example\\n\\tfreq: 5220.0\\n\\tsignal: -47 dBm\\n\\trx bitrate: 600 MBit/s")
elif "get" in args:
    print("Power save: off")
elif "station" in args:
    print("\\ttx retries: 17\\n\\ttx failed: 1\\n\\trx drop misc: 3")
elif "scan" in args:
    print("BSS 00:11:22:33:44:55(on testwifi) -- associated\\nInformation elements from Probe Response frame:\\nchannel utilisation: 2/255\\nInformation elements from Beacon frame:\\nstation count: 4\\nchannel utilisation: 128/255\\nHE Operation:")
''')
        self.stub("nmcli", 'print("IN-USE  CHAN  FREQ      SIGNAL\\n*       44    5220 MHz  80\\n        40    5200 MHz  65")')

    def stub(self, name, source):
        path = self.directory / name
        path.write_text(f"#!{sys.executable}\n{source}\n")
        path.chmod(0o755)

    def run_cli(self, *args):
        return subprocess.run([sys.executable, str(SCRIPT), *args], env=self.env,
                              capture_output=True, text=True, timeout=10)

    def test_status_reports_channel_and_associated_beacon(self):
        result = self.run_cli("status")
        self.assertEqual(result.returncode, 0, result.stderr)
        for expected in ("10.20.30.1", "testwifi", "channel 44", "80 MHz", "-47 dBm", "5 GHz", "50.2%", "Wi-Fi 6", "40    5200 MHz"):
            self.assertIn(expected, result.stdout)

    def test_test_discovers_gateway_and_compares_host(self):
        result = self.run_cli("test", "10.20.30.88", "--duration", "1")
        self.assertEqual(result.returncode, 0, result.stderr)
        for expected in ("127.0.0.1", "10.20.30.1", "10.20.30.88", "200.0", "local network path", "UDP"):
            self.assertIn(expected, result.stdout)

    def test_steam_log_discovers_host_and_counts_events(self):
        log = self.directory / "stream.log"
        log.write_text("Connecting to server at 10.20.30.87:27031 using direct UDP\n"
                       "Video overflow (150ms queued)\n"
                       "Marking frame 2 complete with status k_EStreamFrameResultDroppedReset\n")
        result = self.run_cli("steam", "--log", str(log))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("10.20.30.87", result.stdout)
        self.assertIn("Video overflows: 1", result.stdout)
        result = self.run_cli("test", "--steam", "--log", str(log), "--duration", "1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("10.20.30.87", result.stdout)
        self.assertIn("Video overflows: 0", result.stdout)

    def test_unreachable_gateway_is_reported_without_crashing(self):
        self.stub("ping", 'print("5 packets transmitted, 0 received, 100% packet loss")\nraise SystemExit(1)')
        result = self.run_cli("test", "--duration", "1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("100.0%", result.stdout)

    def test_invalid_duration_is_usage_error(self):
        self.assertEqual(self.run_cli("test", "--duration", "0").returncode, 2)

    def test_scoped_ipv6_target(self):
        result = self.run_cli("test", "fe80::1%lo", "--duration", "1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("fe80::1%lo", result.stdout)
        self.assertIn("IPv6", result.stdout)

    def test_status_works_without_optional_wireless_command(self):
        (self.directory / "iw").unlink()
        result = self.run_cli("status")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("No wireless interface detected", result.stdout)
        self.assertIn("10.20.30.1", result.stdout)

    def test_missing_ping_reports_required_dependency(self):
        (self.directory / "ping").unlink()
        result = self.run_cli("test", "--duration", "1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Required command ping is missing", result.stderr)


if __name__ == "__main__":
    unittest.main()
