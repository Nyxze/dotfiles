"""Convert the 16-bit PNG baked by gas.py to a raw float32 square (0..1)."""
import sys

import numpy as np
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src)
a = np.asarray(im).astype(np.float32)
a /= 65535.0 if a.max() > 255 else 255.0
if a.ndim == 3:
    a = a[..., 0]
a.astype("<f4").tofile(dst)
print(a.shape, float(a.min()), float(a.max()), float(a.mean()))
