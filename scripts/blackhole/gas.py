"""Bake the accretion disc's gas as a density texture with Blender (Cycles).

A flat plane seen from above, shaded with domain-warped noise in orbital
coordinates, so the gas streaks along the orbit and curls into soft smoke
instead of hair. The result is a square float image (0 = vacuum, 1 = dense gas)
that scripts/blackhole/bh.c maps onto the disc along the bent light paths.

    blender -b -P gas.py -- OUT.f32 [SIZE] [SEED]
"""
import math
import struct
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = args[0] if args else "gas.f32"
size = int(args[1]) if len(args) > 1 else 4096
seed = float(args[2]) if len(args) > 2 else 11.0
HALF = 22.0  # disc radius in the renderer's units: the plane covers [-HALF, HALF]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 4
scene.cycles.use_denoising = False
scene.render.threads_mode = "FIXED"
scene.render.threads = 8
scene.render.resolution_x = scene.render.resolution_y = size
scene.render.resolution_percentage = 100
scene.render.filter_size = 0.01
scene.view_settings.view_transform = "Raw"
scene.view_settings.look = "None"
scene.display_settings.display_device = "sRGB"
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "BW"
scene.render.image_settings.color_depth = "16"
scene.render.filepath = out + ".png"

cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = 2 * HALF
cam = bpy.data.objects.new("cam", cam_data)
cam.location = (0, 0, 10)
scene.collection.objects.link(cam)
scene.camera = cam

bpy.ops.mesh.primitive_plane_add(size=2 * HALF, location=(0, 0, 0))
plane = bpy.context.object
mat = bpy.data.materials.new("gas")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
N = nt.nodes.new
L = nt.links.new


def node(kind, **kw):
    n = N(kind)
    for k, v in kw.items():
        setattr(n, k, v)
    return n


def math_(op, a=None, b=None, clamp=False):
    n = node("ShaderNodeMath", operation=op, use_clamp=clamp)
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            L(v, n.inputs[i])
    return n.outputs[0]


tc = node("ShaderNodeTexCoord")
sep = node("ShaderNodeSeparateXYZ")
L(tc.outputs["Object"], sep.inputs[0])
x, y = sep.outputs[0], sep.outputs[1]
r = math_("SQRT", math_("ADD", math_("MULTIPLY", x, x), math_("MULTIPLY", y, y)))
r = math_("MAXIMUM", r, 0.001)
phi = math_("ARCTAN2", y, x)
# A gentle logarithmic spiral: the gas does not move on perfect circles.
phi = math_("ADD", phi, math_("MULTIPLY", math_("LOGARITHM", r, 2.718282), 0.55))


def combine(a, b, c):
    n = node("ShaderNodeCombineXYZ")
    for i, v in enumerate((a, b, c)):
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            L(v, n.inputs[i])
    return n.outputs[0]


A, B = 3.0, 0.8  # angular and radial frequency: streaks lie along the orbit
v0 = combine(math_("MULTIPLY", math_("COSINE", phi), A), math_("MULTIPLY", math_("SINE", phi), A), math_("MULTIPLY", r, B))


def noise(vec, scale, detail, rough, dist=0.0, w=0.0):
    n = node("ShaderNodeTexNoise", noise_dimensions="4D", normalize=True)
    n.inputs["W"].default_value = w
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    n.inputs["Distortion"].default_value = dist
    L(vec, n.inputs["Vector"])
    return n


def vsub_half(col):
    n = node("ShaderNodeVectorMath", operation="SUBTRACT")
    L(col, n.inputs[0])
    n.inputs[1].default_value = (0.5, 0.5, 0.5)
    return n.outputs[0]


def vadd(a, b, k=1.0):
    s = node("ShaderNodeVectorMath", operation="SCALE")
    L(b, s.inputs[0])
    s.inputs["Scale"].default_value = k
    n = node("ShaderNodeVectorMath", operation="ADD")
    L(a, n.inputs[0])
    L(s.outputs[0], n.inputs[1])
    return n.outputs[0]


# Domain warping twice: the way smoke folds over itself.
w1 = noise(v0, 0.5, 2.0, 0.5, w=seed)
v1 = vadd(v0, vsub_half(w1.outputs["Color"]), 1.8)
w2 = noise(v1, 0.7, 3.0, 0.5, w=seed + 3.1)
v2 = vadd(v0, vsub_half(w2.outputs["Color"]), 2.4)
body = noise(v2, 0.8, 7.0, 0.5, dist=0.15, w=seed + 7.3)

ramp = node("ShaderNodeValToRGB")
ramp.color_ramp.interpolation = "B_SPLINE"
el = ramp.color_ramp.elements
el[0].position, el[0].color = 0.30, (0, 0, 0, 1)
el[1].position, el[1].color = 0.80, (1, 1, 1, 1)
mid = el.new(0.52)
mid.color = (0.18, 0.18, 0.18, 1)
L(body.outputs["Fac"], ramp.inputs["Fac"])

emit = node("ShaderNodeEmission")
L(ramp.outputs["Color"], emit.inputs["Color"])
emit.inputs["Strength"].default_value = 1.0
outn = node("ShaderNodeOutputMaterial")
L(emit.outputs[0], outn.inputs["Surface"])
plane.data.materials.append(mat)

bpy.ops.render.render(write_still=True)

# gas-to-f32.py turns the 16-bit PNG into the float file the renderer reads.
