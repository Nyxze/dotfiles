# Black hole panorama

The lock screen crops the active Hyprpaper image on each output. The camera
preset applies to the wallpaper filenames in
`home/common/.config/theme/blackhole-camera.json`. The pullback ends at the
same centered cover crop as Hyprpaper. Other wallpapers fade in after
authentication.

Build the panoramic still and optional loop from a 3440 × 1440 wallpaper.

```sh
CROISSANT_SCENES_DIR=/tmp/croissant-scenes ./scripts/build-blackhole.sh \
    --wallpaper "$HOME/.config/theme/blackhole-bar-3440x1440.png"
python3 scripts/blackhole/review.py seam /tmp/croissant-scenes/blackhole-panorama.mp4
```

The build produces a quality-96 JPEG, a 3440 × 1440 MP4, and the source filename.
The camera uses a 1.15× crop. The motion pass is rendered at 2064 × 864 in a
separate crop around the accretion disc, then composited onto the full-resolution
panorama with feathered edges. The architecture and sky retain their detail.
Output goes to `~/.config/theme/scenes/` by default. The repository ships a seed
render; local renders take precedence. Without the loop the lock screen uses
the wallpaper directly for the camera movement.

The close-up shows the near side of the disc flowing from right to left.
The lensed far side follows the upper arc in the opposite apparent direction.
The motion pass carries the fine filaments and broad plumes along projected
orbits. A slower change in brightness follows the surrounding gas. The dark
shadow and the camera framing stay fixed.

- [NASA's fixed-camera simulation and diagrams](https://svs.gsfc.nasa.gov/13326/)
- [The *Interstellar* team's account of their accretion-disc render](https://authors.library.caltech.edu/records/njdcq-95891)

- Check the close-up in 43:18 and 16:10. The photon ring and tilted disc should
  read clearly, with enough dark space behind the clock.
- Watch the outer plumes and the trails under the disc as well as the bright
  rim. The flow should read across the visible gas.
- Compare the first video frame and the close-up. The photon ring should stay
  fixed across the loop, and the frame step at the wrap should be barely
  visible at 100%.
- Record the unlock in the Arch VM. Check that the plate clears before the
  view pulls back, and that the image stays aligned when the desktop appears.
