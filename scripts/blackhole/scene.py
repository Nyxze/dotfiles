"""A black hole built the way Blender artists build it, rendered with Cycles.

No ray bending here: the lensing is the well-known stagecraft trick. A volumetric
accretion disc lies in the equatorial plane; a second, camera-facing disc of the
same gas supplies the arc that light would bend over and under the hole; a thin
emissive ring marks the photon sphere, and a black sphere is the shadow.

    blender -b -P scene.py -- OUT.png [WIDTH HEIGHT SAMPLES SEED FRAME]
"""
import math
import sys

import bpy

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = args[0] if args else "scene.png"
W = int(args[1]) if len(args) > 1 else 1920
H = int(args[2]) if len(args) > 2 else 804
SAMPLES = int(args[3]) if len(args) > 3 else 64
SEED = float(args[4]) if len(args) > 4 else 23.0
FRAME = float(args[5]) if len(args) > 5 else 0.0  # 0..1, one orbit of the gas per loop

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True
sc.cycles.volume_bounces = 0
sc.cycles.volume_step_rate = 1.0
sc.render.threads_mode = "FIXED"
sc.render.threads = 8
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.resolution_percentage = 100
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Punchy"
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_depth = "16"
sc.render.filepath = out

world = bpy.data.worlds.new("w")
sc.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.002, 0.003, 0.005, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0


def mat_nodes(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.clear()
    return m, m.node_tree.nodes, m.node_tree.links


def gas_material(name, rin, rout, thick, strength, doppler, spin):
    m, N, L = mat_nodes(name)

    def node(kind, **kw):
        n = N.new(kind)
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
                L.new(v, n.inputs[i])
        return n.outputs[0]

    def combine(a, b, c):
        n = node("ShaderNodeCombineXYZ")
        for i, v in enumerate((a, b, c)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                L.new(v, n.inputs[i])
        return n.outputs[0]

    def noise(vec, scale, detail, rough, dist=0.0, w=0.0):
        n = node("ShaderNodeTexNoise", noise_dimensions="4D", normalize=True)
        n.inputs["W"].default_value = w
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = dist
        L.new(vec, n.inputs["Vector"])
        return n

    def vadd(a, col, k):
        sub = node("ShaderNodeVectorMath", operation="SUBTRACT")
        L.new(col, sub.inputs[0])
        sub.inputs[1].default_value = (0.5, 0.5, 0.5)
        s = node("ShaderNodeVectorMath", operation="SCALE")
        L.new(sub.outputs[0], s.inputs[0])
        s.inputs["Scale"].default_value = k
        n = node("ShaderNodeVectorMath", operation="ADD")
        L.new(a, n.inputs[0])
        L.new(s.outputs[0], n.inputs[1])
        return n.outputs[0]

    tc = node("ShaderNodeTexCoord")
    sep = node("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs[0])
    x, y, z = sep.outputs[0], sep.outputs[1], sep.outputs[2]
    r = math_("MAXIMUM", math_("SQRT", math_("ADD", math_("MULTIPLY", x, x), math_("MULTIPLY", y, y))), 0.001)
    phi = math_("ARCTAN2", y, x)
    # The gas turns: a differential rotation, whole turns per loop so it closes.
    turn = math_("MULTIPLY", math_("POWER", math_("DIVIDE", r, rin), -1.5), 2 * math.pi * spin * FRAME)
    phi = math_("SUBTRACT", math_("ADD", phi, math_("MULTIPLY", math_("LOGARITHM", r, 2.718282), 0.5)), turn)
    v0 = combine(math_("MULTIPLY", math_("COSINE", phi), 3.6), math_("MULTIPLY", math_("SINE", phi), 3.6), math_("MULTIPLY", r, 1.25))
    w1 = noise(v0, 0.55, 2.0, 0.5, w=SEED)
    v1 = vadd(v0, w1.outputs["Color"], 1.8)
    w2 = noise(v1, 0.8, 3.0, 0.5, w=SEED + 3.1)
    v2 = vadd(v0, w2.outputs["Color"], 2.4)
    body = noise(v2, 0.9, 9.0, 0.52, dist=0.2, w=SEED + 7.3)
    ramp = node("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "B_SPLINE"
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.34, (0, 0, 0, 1)
    e[1].position, e[1].color = 0.74, (1, 1, 1, 1)
    L.new(body.outputs["Fac"], ramp.inputs["Fac"])
    # Radial profile: sharp inner edge, long fade outwards.
    inner = math_("SMOOTH_MINIMUM", 1.0, 1.0) if False else None
    edge_in = node("ShaderNodeMapRange", clamp=True)
    L.new(r, edge_in.inputs["Value"])
    edge_in.inputs["From Min"].default_value, edge_in.inputs["From Max"].default_value = rin, rin + 0.35
    fade = node("ShaderNodeMapRange", clamp=True)
    L.new(r, fade.inputs["Value"])
    fade.inputs["From Min"].default_value, fade.inputs["From Max"].default_value = rin, rout
    fade.inputs["To Min"].default_value, fade.inputs["To Max"].default_value = 1.0, 0.0
    fade_curve = math_("POWER", fade.outputs["Result"], 1.7)
    prof = math_("MULTIPLY", edge_in.outputs["Result"], fade_curve)
    hz = math_("ADD", thick, math_("MULTIPLY", r, thick * 0.35))
    vert = math_("EXPONENT", math_("MULTIPLY", math_("POWER", math_("DIVIDE", z, hz), 2.0), -1.0))
    dens = math_("MULTIPLY", math_("MULTIPLY", ramp.outputs["Color"].node.outputs[0] if False else ramp.outputs[0], prof), vert)
    # Doppler: the side turning towards us is brighter.
    dop = math_("MAXIMUM", math_("ADD", 1.0, math_("MULTIPLY", math_("DIVIDE", x, r), -doppler)), 0.15)
    glow = math_("MULTIPLY", math_("MULTIPLY", dens, math_("POWER", math_("DIVIDE", rin, r), 1.8)), dop)

    pv = node("ShaderNodeVolumePrincipled")
    pv.inputs["Color"].default_value = (0.9, 0.93, 1.0, 1)
    pv.inputs["Emission Color"].default_value = (0.92, 0.95, 1.0, 1)
    L.new(math_("MULTIPLY", dens, 0.9), pv.inputs["Density"])
    L.new(math_("MULTIPLY", glow, strength), pv.inputs["Emission Strength"])
    outn = node("ShaderNodeOutputMaterial")
    L.new(pv.outputs[0], outn.inputs["Volume"])
    return m


def disc_object(name, radius, depth, mat, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=96, location=(0, 0, 0), rotation=rot)
    o = bpy.context.object
    o.name = name
    o.data.materials.append(mat)
    return o


# The equatorial disc and the camera-facing arc of the same gas.
main = disc_object("disc", 9.0, 2.0, gas_material("disc", 2.4, 10.0, 0.035, 14.0, 0.6, 3))
halo = disc_object("halo", 3.2, 2.0, gas_material("halo", 1.06, 3.2, 0.07, 9.0, 0.55, 3), rot=(math.radians(90), 0, 0))

# The shadow, and a thin ring on the photon sphere.
bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, segments=96, ring_count=48)
hole = bpy.context.object
hm, hn, hl = mat_nodes("hole")
emit = hn.new("ShaderNodeEmission")
emit.inputs["Color"].default_value = (0, 0, 0, 1)
ho = hn.new("ShaderNodeOutputMaterial")
hl.new(emit.outputs[0], ho.inputs["Surface"])
hole.data.materials.append(hm)

bpy.ops.mesh.primitive_torus_add(major_radius=1.045, minor_radius=0.012, major_segments=128, minor_segments=12, rotation=(math.radians(90), 0, 0))
ring = bpy.context.object
rm, rn, rl = mat_nodes("ring")
re = rn.new("ShaderNodeEmission")
re.inputs["Color"].default_value = (1.0, 0.98, 0.95, 1)
re.inputs["Strength"].default_value = 9.0
ro = rn.new("ShaderNodeOutputMaterial")
rl.new(re.outputs[0], ro.inputs["Surface"])
ring.data.materials.append(rm)

# Camera: a little above the disc plane, rolled so the disc runs corner to corner.
cam_data = bpy.data.cameras.new("cam")
cam_data.lens = 55
cam = bpy.data.objects.new("cam", cam_data)
cam.location = (0, -17, 2.3)
sc.collection.objects.link(cam)
target = bpy.data.objects.new("t", None)
sc.collection.objects.link(target)
con = cam.constraints.new("TRACK_TO")
con.target = target
con.track_axis, con.up_axis = "TRACK_NEGATIVE_Z", "UP_Y"
sc.camera = cam
cam.rotation_mode = "XYZ"
for o in (main, halo, hole, ring):
    o.rotation_mode = "XYZ"
# Rolling the whole stage is simpler than rolling the camera under a constraint.
roll = bpy.data.objects.new("roll", None)
sc.collection.objects.link(roll)
for o in (main, halo, hole, ring):
    o.parent = roll
roll.rotation_euler = (0, math.radians(-17), 0)

bpy.ops.render.render(write_still=True)
