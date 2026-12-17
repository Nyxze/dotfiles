# Black hole lock scene

Both profiles display the shared still as the desktop wallpaper. Arch
Quickshell pulls back from the animated close-up to Hyprpaper's centered crop.
The Arch SDDM theme uses the same close-up. On Mint, the i3 lock shortcut and
Endfield's Lock action start XSecureLock with its mpv saver and native password
prompt. Unlocking returns directly to the desktop. If the clip or player is
unavailable, the shortcut uses Xfce's locker.

Build the 36-second loop on either profile with FFmpeg, Pillow, and NumPy.

```sh
./scripts/build-blackhole.sh
```

The build reads the shared wallpaper and writes a close-up JPEG, an MP4, and
its source filename to `${XDG_CONFIG_HOME:-$HOME/.config}/theme/scenes/`.
Set `CROISSANT_SCENES_DIR` to preview the files in a different directory.
Generated scenes stay outside the repository. On Arch, run
`./scripts/install-system.sh` after rendering to supply the SDDM theme.

The near side of the disc flows from right to left. The lensed far side
follows the upper arc in the opposite apparent direction. The motion pass
carries the fine filaments and broad plumes along projected orbits. A slower
change in brightness follows the surrounding gas.

- Watch the outer plumes and the trails under the disc as well as the bright
  rim. The flow should read across the visible gas.
- Check the centered crop with 43:18 and 16:10 displays.
- Test password rejection and unlock on both profiles. Check that the desktop
  shows the still and the video player exits after unlock.
- Check the frame step at the wrap with
  `python3 scripts/blackhole/review.py seam PATH_TO_MP4`.
