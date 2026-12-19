# Network diagnostics

`netdiag` inspects the active connection and measures network latency on Linux.
It uses Python 3, `ip` and `ping`. Install `iw` for wireless driver details and
NetworkManager for the nearby Wi-Fi table. The command runs without root and
does not change network settings or initiate Wi-Fi scans.

```bash
netdiag                         # interfaces, routes and Wi-Fi status
netdiag wifi                    # Wi-Fi details and neighboring channels
netdiag test                    # compare loopback and the default gateway
netdiag test server.local       # also measure a specific target
netdiag test --steam            # find the Steam Remote Play host in its log
netdiag steam                   # summarize the Steam client log
netdiag test --duration 60      # take a longer latency sample
```

The gateway comes from the kernel routing table. When a host is supplied, the
test follows its route and reports the associated interface and gateway when
available. `netdiag test --steam` reads `/tmp/streaming_client.log` by default.
Both Steam commands accept `--log PATH` for a different log location.

## Diagnose lag

1. Run `netdiag status` to identify the interface, gateway, and wireless
   channel. On Wi-Fi, note the signal in dBm, negotiated link bitrate, channel
   width, access point mode, power saving, and channel utilization. The nearby
   Wi-Fi list uses NetworkManager's last scan. The AP utilization is its own
   reported busy airtime from the cached beacon, which can include other
   networks and its own traffic.
2. Run `netdiag test --steam` while a Remote Play session is active, or use
   `netdiag test HOST` for another application. The probes run concurrently
   so shared latency spikes can be identified. The table shows packet loss,
   mean latency, 95th percentile, maximum latency and replies above 100 ms.
3. Repeat with the application stopped. If gateway latency remains high,
   investigate the local connection. A stable loopback with simultaneous
   gateway and target spikes narrows the problem to the common network path.
   If only the target has spikes, investigate that route or the target.
4. Change one variable at a time, such as Wi-Fi band, channel, channel width,
   or access point Wi-Fi standard. Repeat the same test under comparable load
   and compare the results. Keep the setting that gives repeatably low latency.

## Interpret the measurements

| Observation | Meaning |
| --- | --- |
| Stable loopback, unstable gateway | The local network path is suspect. Check the client driver, radio and router. |
| Stable gateway, unstable target | Investigate the target or the rest of the route. |
| High maximum with low average | Short stalls may affect live audio or video even when most probes are fast. |
| High AP busy airtime | The channel may be congested. Consider overlapping networks and channel width. |
| Increasing interface drops or UDP receive errors | Investigate the client's receive path or socket buffers. |
| Steam video sequence gaps or frame resets | Streaming data is missing or the client is resetting video frames. |
| Steam video overflows | The video queue exceeded its latency budget and needed resynchronization. |

The latency interpretation uses 10 ms at the 95th percentile for loopback,
20 ms for the local gateway or target, and 100 ms for individual spikes as
diagnostic heuristics. A distant internet target can naturally exceed 20 ms.
ICMP can be filtered or deprioritized. A successful ping can still arrive too
late for real-time streaming, so a zero packet-loss result can coexist with
poor streaming quality.

The interface counters and UDP error deltas cover all traffic on the interface
or host. Steam events counted by `test --steam` come from entries appended
during the measurement. If the log restarts, repeat the test in a stable session.

## Linux commands behind the tool

| Command | What it shows |
| --- | --- |
| `ip -br addr` | Interfaces and IP addresses |
| `ip route` | Routing table and default gateway |
| `ip -s link` | Interface packet and error counters |
| `iw dev` | Wireless interfaces |
| `iw dev IFACE info` | Current channel, width and frequency |
| `iw dev IFACE link` | Current AP, signal and negotiated bitrate |
| `iw dev IFACE station dump` | Wireless retry, failure and receive-drop counters |
| `iw dev IFACE get power_save` | Wi-Fi power saving |
| `iw dev IFACE scan dump -b` | Cached AP information and beacon fields |
| `nmcli device wifi list --rescan no` | Cached neighboring networks |
| `ping -n -i 0.2 -c 150 HOST` | A 30-second latency and packet-loss sample |
| `nstat -az` | Kernel network and UDP error counters |

Replace `IFACE` and `HOST` with an interface name and host from the status
report. Link bitrate is the negotiated radio rate. Actual traffic throughput
appears in the test's interface byte-counter measurements.
