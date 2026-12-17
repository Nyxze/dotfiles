"""The login scene as a place, not a picture: a black hole in the sky, concrete
monoliths, black water that reflects it, and a low mist, rendered with Cycles.

The black hole itself is the sprite rendered by bh.c (its light is bent properly;
Blender cannot do that), hung in the sky as an emissive plane the way game
skyboxes hang their suns. Everything else is real geometry, so the water really
reflects it and the monoliths really stand against it.

    blender -b -P world.py -- OUT.png SPRITE.png [WIDTH HEIGHT SAMPLES FRAME]
"""
import math
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out, sprite = args[0], args[1]
W = int(args[2]) if len(args) > 2 else 1920
H = int(args[3]) if len(args) > 3 else 804
SAMPLES = int(args[4]) if len(args) > 4 else 48
FRAME = float(args[5]) if len(args) > 5 else 0.0  # 0..1 around the loop

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 6
sc.render.threads_mode = "FIXED"
sc.render.threads = 8
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.resolution_percentage = 100
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Punchy"
sc.view_settings.exposure = 1.1
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_depth = "16"
sc.render.filepath = out


def nodes_of(m):
    m.use_nodes = True
    m.node_tree.nodes.clear()
    return m.node_tree.nodes, m.node_tree.links


# --- World: a near-black sky with a low mist that catches the light -----------
world = bpy.data.worlds.new("w")
sc.world = world
world.use_nodes = True
wn, wl = world.node_tree.nodes, world.node_tree.links
wn["Background"].inputs["Color"].default_value = (0.004, 0.006, 0.010, 1)
geo = wn.new("ShaderNodeNewGeometry")
sep = wn.new("ShaderNodeSeparateXYZ")
wl.new(geo.outputs["Position"], sep.inputs[0])
decay = wn.new("ShaderNodeMath")
decay.operation = "MULTIPLY"
wl.new(sep.outputs[2], decay.inputs[0])
decay.inputs[1].default_value = -0.16
expn = wn.new("ShaderNodeMath")
expn.operation = "EXPONENT"
wl.new(decay.outputs[0], expn.inputs[0])
dens = wn.new("ShaderNodeMath")
dens.operation = "MULTIPLY"
wl.new(expn.outputs[0], dens.inputs[0])
dens.inputs[1].default_value = 0.014
vol = wn.new("ShaderNodeVolumePrincipled")
vol.inputs["Color"].default_value = (0.8, 0.85, 0.95, 1)
vol.inputs["Anisotropy"].default_value = 0.55
wl.new(dens.outputs[0], vol.inputs["Density"])
wo = wn["World Output"]
wl.new(vol.outputs[0], wo.inputs["Volume"])

# --- The black hole sprite, hung in the sky -----------------------------------
bpy.ops.mesh.primitive_plane_add(size=1.0, location=(75, 430, 70), rotation=(math.radians(90), 0, 0))
bh = bpy.context.object
bh.scale = (250, 104.2, 1)
bm = bpy.data.materials.new("bh")
n, l = nodes_of(bm)
tex = n.new("ShaderNodeTexImage")
tex.image = bpy.data.images.load(sprite)
tex.image.colorspace_settings.name = "sRGB"
em = n.new("ShaderNodeEmission")
em.inputs["Strength"].default_value = 5.5
l.new(tex.outputs["Color"], em.inputs["Color"])
o = n.new("ShaderNodeOutputMaterial")
l.new(em.outputs[0], o.inputs["Surface"])
bh.data.materials.append(bm)

# --- Water: black, still, very reflective --------------------------------------
bpy.ops.mesh.primitive_plane_add(size=3000, location=(0, 600, 0))
water = bpy.context.object
wm = bpy.data.materials.new("water")
n, l = nodes_of(wm)
pr = n.new("ShaderNodeBsdfPrincipled")
pr.inputs["Base Color"].default_value = (0.004, 0.006, 0.009, 1)
pr.inputs["Roughness"].default_value = 0.05
pr.inputs["IOR"].default_value = 1.33
tc = n.new("ShaderNodeTexCoord")
mp = n.new("ShaderNodeMapping")
mp.inputs["Scale"].default_value = (0.35, 0.05, 0.35)
mp.inputs["Location"].default_value = (0, FRAME * 2.0, FRAME * 6.0)
l.new(tc.outputs["Object"], mp.inputs["Vector"])
nz = n.new("ShaderNodeTexNoise")
nz.noise_dimensions = "3D"
nz.inputs["Scale"].default_value = 1.2
nz.inputs["Detail"].default_value = 6.0
l.new(mp.outputs[0], nz.inputs["Vector"])
bp = n.new("ShaderNodeBump")
bp.inputs["Strength"].default_value = 0.025
bp.inputs["Distance"].default_value = 1.0
l.new(nz.outputs["Fac"], bp.inputs["Height"])
l.new(bp.outputs["Normal"], pr.inputs["Normal"])
o = n.new("ShaderNodeOutputMaterial")
l.new(pr.outputs[0], o.inputs["Surface"])
water.data.materials.append(wm)

# --- Concrete ------------------------------------------------------------------
cm = bpy.data.materials.new("concrete")
n, l = nodes_of(cm)
pr = n.new("ShaderNodeBsdfPrincipled")
pr.inputs["Base Color"].default_value = (0.22, 0.24, 0.27, 1)
pr.inputs["Roughness"].default_value = 0.78
tc = n.new("ShaderNodeTexCoord")
nz = n.new("ShaderNodeTexNoise")
nz.inputs["Scale"].default_value = 6.0
nz.inputs["Detail"].default_value = 10.0
l.new(tc.outputs["Object"], nz.inputs["Vector"])
bp = n.new("ShaderNodeBump")
bp.inputs["Strength"].default_value = 0.35
l.new(nz.outputs["Fac"], bp.inputs["Height"])
l.new(bp.outputs["Normal"], pr.inputs["Normal"])
o = n.new("ShaderNodeOutputMaterial")
l.new(pr.outputs[0], o.inputs["Surface"])


def slab(name, loc, size):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(loc[0], loc[1], loc[2] + size[2] / 2))
    s = bpy.context.object
    s.name = name
    s.scale = size
    s.data.materials.append(cm)
    return s


slab("a", (-10, 4, 0), (6.5, 5.0, 24))
slab("b", (-2, 50, 0), (5.0, 4.0, 18))
slab("c", (96, 190, 0), (9.0, 7.0, 40))
slab("d", (0, 130, 0), (260, 9.0, 3.0))
slab("e", (40, 90, 0), (7.0, 5.0, 12))

# A long curved wall sweeping across the sky on the left.
bpy.ops.mesh.primitive_cylinder_add(radius=95, depth=6, vertices=192, location=(-95, 120, -8), rotation=(math.radians(90), 0, 0))
ring = bpy.context.object
ring.data.materials.append(cm)
bpy.ops.mesh.primitive_cylinder_add(radius=89, depth=8, vertices=192, location=(-95, 120, -8), rotation=(math.radians(90), 0, 0))
cut = bpy.context.object
bool_ = ring.modifiers.new("cut", "BOOLEAN")
bool_.operation = "DIFFERENCE"
bool_.object = cut
bpy.context.view_layer.objects.active = ring
bpy.ops.object.modifier_apply(modifier="cut")
bpy.data.objects.remove(cut)

# --- Two moons ------------------------------------------------------------------
mm = bpy.data.materials.new("moon")
n, l = nodes_of(mm)
pr = n.new("ShaderNodeBsdfPrincipled")
pr.inputs["Base Color"].default_value = (0.55, 0.58, 0.62, 1)
pr.inputs["Roughness"].default_value = 0.9
nz = n.new("ShaderNodeTexNoise")
nz.inputs["Scale"].default_value = 5.0
nz.inputs["Detail"].default_value = 12.0
tc = n.new("ShaderNodeTexCoord")
l.new(tc.outputs["Object"], nz.inputs["Vector"])
bp = n.new("ShaderNodeBump")
bp.inputs["Strength"].default_value = 0.8
l.new(nz.outputs["Fac"], bp.inputs["Height"])
l.new(bp.outputs["Normal"], pr.inputs["Normal"])
o = n.new("ShaderNodeOutputMaterial")
l.new(pr.outputs[0], o.inputs["Surface"])
for loc, rad in (((-85, 390, 58), 17.0), ((-30, 400, 34), 3.6)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=rad, location=loc, segments=64, ring_count=32)
    m = bpy.context.object
    m.data.materials.append(mm)

# The light the hole gives the moons and the concrete: a sun from its direction.
bpy.ops.object.light_add(type="SUN", location=(50, 430, 62))
sun = bpy.context.object
sun.data.energy = 5.0
sun.data.color = (0.9, 0.94, 1.0)
sun.rotation_euler = (math.radians(100), 0, math.radians(172))

# A faint cold fill from the camera's side, so the concrete shows its grain
# instead of cutting out as flat black.
bpy.ops.object.light_add(type="SUN")
fill = bpy.context.object
fill.data.energy = 1.6
fill.data.color = (0.7, 0.8, 1.0)
fill.rotation_euler = (math.radians(70), 0, math.radians(-20))

# --- Camera: low, near the water, drifting a little around the loop ------------
cam_data = bpy.data.cameras.new("cam")
cam_data.lens = 32
cam = bpy.data.objects.new("cam", cam_data)
cam.location = (math.sin(FRAME * 2 * math.pi) * 1.2, -42, 2.6)
cam.rotation_euler = (math.radians(91.5), 0, math.radians(0))
sc.collection.objects.link(cam)
sc.camera = cam

bpy.ops.render.render(write_still=True)
