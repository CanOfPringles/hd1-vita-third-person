-- Offline test for the [TPV] changes: runs camera_manager.lua and
-- input_component.lua against small stand-ins for the Bitsquid engine API.
-- usage (from mod/src): luajit ../../tools/test_tpv.lua

local unpack = unpack or table.unpack
local failures = 0

local function check(cond, msg)
	if cond then
		print("  ok   " .. msg)
	else
		print("  FAIL " .. msg)
		failures = failures + 1
	end
end

-- Vector3 ------------------------------------------------------------------
local V = {}
V.__index = V

local function vec(x, y, z)
	return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V)
end

V.__add = function(a, b) return vec(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return vec(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__unm = function(a) return vec(-a.x, -a.y, -a.z) end
V.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	return vec(a.x * b, a.y * b, a.z * b)
end
V.__div = function(a, b) return vec(a.x / b, a.y / b, a.z / b) end

Vector3 = setmetatable({}, { __call = function(_, x, y, z) return vec(x, y, z) end })
Vector3.zero = function() return vec(0, 0, 0) end
Vector3.up = function() return vec(0, 0, 1) end
Vector3.dot = function(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
Vector3.length = function(a) return math.sqrt(Vector3.dot(a, a)) end
Vector3.length_squared = function(a) return Vector3.dot(a, a) end
Vector3.normalize = function(a)
	local l = Vector3.length(a)
	return l > 0 and a / l or vec()
end
Vector3.distance = function(a, b) return Vector3.length(a - b) end
Vector3.distance_squared = function(a, b) return Vector3.length_squared(a - b) end
Vector3.lerp = function(a, b, t) return a + (b - a) * t end
Vector3.equal = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end

-- Quaternion ---------------------------------------------------------------
local function quat(x, y, z, w) return { x = x, y = y, z = z, w = w, __q = true } end

local function qmul(a, b)
	return quat(
		a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
		a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
		a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
		a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
end

Quaternion = setmetatable({}, {
	__call = function(_, axis, angle)
		local n = Vector3.normalize(axis)
		local s = math.sin(angle / 2)
		return quat(n.x * s, n.y * s, n.z * s, math.cos(angle / 2))
	end
})
Quaternion.identity = function() return quat(0, 0, 0, 1) end
Quaternion.multiply = qmul
Quaternion.rotate = function(q, v)
	local p = qmul(qmul(q, quat(v.x, v.y, v.z, 0)), quat(-q.x, -q.y, -q.z, q.w))
	return vec(p.x, p.y, p.z)
end
Quaternion.forward = function(q) return Quaternion.rotate(q, vec(0, 1, 0)) end
Quaternion.right = function(q) return Quaternion.rotate(q, vec(1, 0, 0)) end
Quaternion.up = function(q) return Quaternion.rotate(q, vec(0, 0, 1)) end
Quaternion.lerp = function(a, b, t)
	local d = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w
	local s = d < 0 and -1 or 1
	local q = quat(a.x + (s * b.x - a.x) * t, a.y + (s * b.y - a.y) * t, a.z + (s * b.z - a.z) * t, a.w + (s * b.w - a.w) * t)
	local l = math.sqrt(q.x ^ 2 + q.y ^ 2 + q.z ^ 2 + q.w ^ 2)
	return quat(q.x / l, q.y / l, q.z / l, q.w / l)
end

Vector3Aux = {
	box = function(t, v) t = t or {}; t.x, t.y, t.z = v.x, v.y, v.z; return t end,
	unbox = function(t) return vec(t.x, t.y, t.z) end
}
QuaternionAux = {
	box = function(t, q) t = t or {}; t[1], t[2], t[3], t[4] = q.x, q.y, q.z, q.w; return t end,
	unbox = function(t) return quat(t[1], t[2], t[3], t[4]) end
}
Matrix4x4 = { from_quaternion_position = function(q, p) return { q = q, p = p } end, identity = function() return {} end }

math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
math.lerp = function(a, b, t) return a + (b - a) * t end
table.clone = function(a, b)
	local dst, src = {}, a
	if b ~= nil then dst, src = a, b end
	for k, v in pairs(src) do dst[k] = v end
	return dst
end
SaveManager = { get = function() return nil end }

-- Engine objects -------------------------------------------------------------
IS_PSVITA, IS_PS3, IS_PS4, IS_DEV = true, false, false, false
Profiler = { start = function() end, stop = function() end }
package.preload["foundation/lua/util/camera_shaker"] = function() end
CameraShaker = function() return { destroy_object = function() end, has_shakes = function() return false end } end
Debug = { console = { register_plugin = function() end }, drawer = function() return {} end }
Application = { resolution = function() return 960, 544 end }
TimpaniWorld = { LISTENER_3D = 1, set_listeners = function() end, set_listener_mode = function() end, set_listener = function(_, _, pose) LAST_LISTENER = pose end }
ScatterSystem = { make_observer = function() return 1 end, move_observer = function() end, destroy_observer = function() end }
SKY_RECTS = {}
Gui = { rect_3d = function(gui, tm, pos, layer, size, color) SKY_RECTS[#SKY_RECTS + 1] = { tm = tm, pos = pos, layer = layer, size = size, color = color } end }
Color = function(a, r, g, b) return { a = a, r = r, g = g, b = b } end
Vector2 = Vector2 or function(x, y) return { x = x, y = y } end
World = {
	create_world_gui = function() return { gui = true } end,
	destroy_gui = function() end,
	scatter_system = function() return {} end,
	timpani_world = function() return {} end,
	physics_world = function() return {} end,
	update_unit = function() end,
	are_particles_playing = function() return false end
}

FLOOR_CASTS = {}
local pending_ray
RAY_FILTERS = {}
PhysicsWorld = {
	make_raycast = function(pw, cb, mode, key, filter)
		if filter == "ai_feeler" then error("unknown filter (test)") end -- unknown names are skipped
		RAY_FILTERS[#RAY_FILTERS + 1] = filter
		return { cast = function(self, from, dir, len) local r = { cb = cb, from = from, dir = dir, len = len }; if dir.z < -0.99 then FLOOR_CASTS[#FLOOR_CASTS + 1] = r else pending_ray = r end end }
	end
}
CHAR = { current_state = "idle" }
EntityAux = { state = function(u, k) return SLAVE_CHAR or CHAR end, state_master = function(u, k) return CHAR end }
CharacterStateCutscene, CharacterStateExtract, CharacterStateSleep, CharacterStateDead = "cutscene", "extract", "sleep", "dead"
LoadoutSettings = { get_upgraded_settings = function(u) return { vehicle_info = { vehicle_type = u.vehicle_type } } end }

local cam_state = {}
Camera = {
	set_local_position = function(c, u, p) cam_state.pos = p end,
	set_local_rotation = function(c, u, q) cam_state.rot = q end,
	set_vertical_fov = function(c, f) cam_state.fov = f end,
	far_range = function(c) return 1000 end,
	set_far_range = function(c, r) cam_state.far = r end,
	world_to_screen = function(c, p) return vec(480, 10, 272) end,
	screen_to_world = function(c, p) return vec(0, 0, 0) end
}

local unit_pos = vec(10, 20, 0)
local hero = { name = "hero" }
Unit = {
	alive = function(u) return u ~= nil and not u.dead end,
	world_position = function(u) return u.pos or unit_pos end,
	world_rotation = function(u) return u.rot or HERO_ROT or Quaternion.identity() end
}

local viewport = {
	camera_unit = {},
	get_camera = function() return {} end,
	get_world_proxy = function() return { get_world = function() return {} end, is_active = function() return true end } end,
	is_active = function() return true end,
	-- real camera projection (update's API): used only when third person is off
	world_to_viewport = function(self, p) VIEWPORT_CALLS = (VIEWPORT_CALLS or 0) + 1; return vec(480, 10, 272) end,
	screen_to_world = function(self, v) return vec(0, 0, 0) end
}

-- Load the modified camera manager ------------------------------------------
dofile("lua/managers/camera_manager.lua")

print("camera_manager")
CameraManager.TPV.spawn_hold = 0 -- tested separately below
CameraManager:init(viewport, 68, 10, nil, -45, nil)
CameraManager:set_state("follow")
CameraManager:add_target(hero)

local dt = 1 / 30

-- top-down before any local input
for i = 1, 30 do CameraManager:update(dt) end
check(CameraManager.tp_weight == 0, "stays top-down until the local helldiver registers")
local top_pos = cam_state.pos
check(top_pos.z > 5, string.format("top-down camera is high above the ground (z=%.1f)", top_pos.z))

-- local helldiver registers every frame, right stick pushed right
for i = 1, 90 do
	CameraManager:tp_register(hero, i <= 15 and vec(1, 0, 0) or vec(0, 0, 0))
	CameraManager:update(dt)
	if pending_ray and i % 2 == 0 then pending_ray.cb(false); pending_ray = nil end
end
check(CameraManager.tp_weight == 1, "blends fully into third person")
check(CameraManager:tp_is_active(), "tp_is_active() is true")
local yaw = CameraManager.tp_yaw
check(yaw < math.rad(-45) - 1, string.format("right stick right turns the view clockwise (yaw %.0f deg)", math.deg(yaw)))

local pivot = unit_pos + vec(0, 0, CameraManager.TPV.height)
local d = Vector3.distance(cam_state.pos, pivot)
check(math.abs(d - math.sqrt(4.2 ^ 2 + 0.75 ^ 2)) < 0.3, string.format("camera sits ~4.3 m from the pivot (%.2f)", d))

local fwd = Quaternion.forward(cam_state.rot)
local to_pivot = Vector3.normalize(pivot - cam_state.pos)
check(Vector3.dot(fwd, to_pivot) > 0.95, "camera looks at the helldiver")
check(RAY_FILTERS[1] == "player_mover" and #RAY_FILTERS == 7 and RAY_FILTERS[7] == "player_mover", "wall rays + 4 ship floor rays use the player_mover filter")
check(math.abs(cam_state.fov - math.rad(62)) < 0.01, "third-person fov applied")
check(cam_state.far == 60, "view distance capped at 60 m in third person")
cam_state.far = 999
CameraManager:tp_register(hero, vec())
CameraManager:update(dt)
check(cam_state.far == 60, "view distance cap is re-applied every frame")

-- sky + fog: every rect is drawn for both world-gui plane conventions; in each
-- convention exactly one of the pair faces the camera and the other lies in a
-- plane through the eye (covers nothing)
do
	SKY_RECTS = {}
	CameraManager:tp_register(hero, vec())
	CameraManager:update(dt)
	local eye, crot = cam_state.pos, cam_state.rot
	local cfwd = Quaternion.forward(crot)
	local function corners(r, conv)
		local q = r.tm.q
		local ax = Quaternion.rotate(q, vec(1, 0, 0))
		local ay = conv == "A" and Quaternion.rotate(q, vec(0, 0, 1)) or Quaternion.rotate(q, vec(0, 1, 0))
		local o = r.tm.p + ax * r.pos.x + ay * r.pos.y
		return o, ax, ay
	end
	local good = #SKY_RECTS > 0 and #SKY_RECTS % 2 == 0
	for i = 1, #SKY_RECTS, 2 do
		for _, conv in ipairs({ "A", "B" }) do
			local facing, edge = 0, 0
			for j = i, i + 1 do
				local o, ax, ay = corners(SKY_RECTS[j], conv)
				local n = vec(ax.y * ay.z - ax.z * ay.y, ax.z * ay.x - ax.x * ay.z, ax.x * ay.y - ax.y * ay.x)
				if math.abs(Vector3.dot(Vector3.normalize(n), cfwd)) > 0.999 then facing = facing + 1 end
				if math.abs(Vector3.dot(n, eye - o)) < 1e-6 then edge = edge + 1 end
			end
			if facing ~= 1 or edge ~= 1 then good = false end
		end
	end
	check(good, string.format("sky/fog rects: one camera-facing, one edge-on in either convention (%d rects)", #SKY_RECTS))
	local TPV = CameraManager.TPV
	local function by_layer(lo, hi) local r = {}; for _, x in ipairs(SKY_RECTS) do if x.layer >= lo and x.layer <= hi then r[#r + 1] = x end end; return r end
	local function screen_y(x) -- plane offset y of a rect's centre, view-up positive
		local c = x.tm.p + Quaternion.rotate(x.tm.q, vec(1, 0, 0)) * (x.pos.x + x.size.x / 2)
		return Vector3.dot(c - eye, Quaternion.up(crot)) + x.pos.y + x.size.y / 2
	end
	local sky_r = by_layer(0, 0)
	local sky = sky_r[1]
	local nb = TPV.sky_bands
	local d = Vector3.dot(sky.tm.p - eye, cfwd)
	check(math.abs(d - 59.5) < 0.01 and sky.color.a == 255, string.format("opaque sky just inside the view distance (%.1f m)", d))
	check(#sky_r == nb * 2 and nb == 40, "40 sky bands")
	local top = sky_r[nb * 2 - 1]
	check(-sky.pos.y >= d * math.tan(cam_state.fov / 2) and top.pos.y + top.size.y >= d * math.tan(cam_state.fov / 2), "sky covers the whole view vertically")
	check(top.color.b < sky.color.b, "sky gets darker towards the top")
	check(math.abs(sky_r[3].pos.y - sky.pos.y - sky.size.y / 1.05) < 0.01, "sky bands sit edge to edge")

	-- fog: layers 3+, from 36 m, solid below the horizon, fading out above it
	local fog_r = by_layer(3, 99)
	check(#fog_r > 0 and fog_r[1].color.a == TPV.fog_alpha, "fog layers drawn over the sky")
	local near_d = 1e9
	for _, x in ipairs(fog_r) do near_d = math.min(near_d, Vector3.dot(x.tm.p - eye, cfwd)) end
	check(math.abs(near_d - 36) < 0.01, string.format("nearest fog layer at 36 m (%.1f)", near_d))
	local highest, max_a_top = -1e9, 0
	local tan_v = math.tan(cam_state.fov / 2)
	for _, x in ipairs(fog_r) do
		local fd = Vector3.dot(x.tm.p - eye, cfwd)
		local top_y = (x.pos.y + x.size.y) / fd -- tan of angle above view centre
		highest = math.max(highest, top_y)
	end
	-- camera pitched down 10 deg: horizon is 10 deg above centre; fog ends near 10+12 = 22 deg
	check(highest < math.tan(math.rad(23)) and highest > math.tan(math.rad(20)), string.format("fog stops ~12 deg above the horizon (%.1f deg above centre)", math.deg(math.atan(highest))))
	local fades = 0
	for _, x in ipairs(fog_r) do if x.color.a < TPV.fog_alpha then fades = fades + 1 end end
	check(fades > 0, "fog has a soft top edge")

	-- sun (day, default when the level is unknown): bright disc + glow
	local sun_r = by_layer(2, 2)
	check(#sun_r == 0, "sun not drawn while it is out of view (facing east, sun SSE)")
	local saved_yaw = CameraManager.tp_yaw
	CameraManager.tp_yaw = CameraManager.follow_spin - math.rad(160) -- face the sun
	SKY_RECTS = {}
	CameraManager:tp_register(hero, vec())
	CameraManager:update(dt)
	eye, crot = cam_state.pos, cam_state.rot
	sun_r = by_layer(2, 2)
	local glow_r = by_layer(1, 1)
	check(#sun_r == 28 and sun_r[1].color.a == 255 and #glow_r > 0 and glow_r[1].color.a < 60, "day: sun disc with a soft glow")
	local sun_y = screen_y(sun_r[14])
	check(sun_y > 0, "the sun is above the view centre")
	CameraManager.tp_yaw = saved_yaw

	-- night: stars instead of the sun, fixed in the world
	CameraManager.generated_level = { environment_name = "desert", time_of_day = "night" }
	SKY_RECTS = {}
	CameraManager:tp_register(hero, vec())
	CameraManager:update(dt)
	local stars = by_layer(1, 2)
	check(#stars > 10 and #by_layer(2, 2) == 0, string.format("night: stars and no sun (%d star rects)", #stars))
	local s1 = stars[1]
	local px = Vector3.dot(s1.tm.p - eye, Quaternion.right(crot)) + s1.pos.x
	check(s1.size.x < 0.5, "stars are tiny")
	CameraManager.generated_level = nil
	SKY_RECTS = {}
	CameraManager:tp_register(hero, vec())
	CameraManager:update(dt)
	local s2 = by_layer(1, 2)
	CameraManager.generated_level = { environment_name = "desert", time_of_day = "night" }
	SKY_RECTS = {}
	CameraManager:tp_register(hero, vec())
	CameraManager:update(dt)
	local s3 = by_layer(1, 2)
	check(#s3 == #stars and s3[1].pos.x == stars[1].pos.x, "same stars in the same place every frame")

	-- per-mission palette: desert at dusk
	CameraManager.generated_level = { environment_name = "desert", time_of_day = "dusk" }
	SKY_RECTS = {}
	CameraManager:tp_register(hero, vec())
	CameraManager:update(dt)
	local f2 = by_layer(3, 99)[1]
	check(f2 and f2.color.r == math.floor(222 * 0.85) and f2.color.g == math.floor(150 * 0.68), "desert dusk: red fog tinted for dusk")
	check(f2 and f2.color.r > f2.color.b, "desert fog is warmer than blue")
	CameraManager.generated_level = { environment_name = "unknown_env", time_of_day = "day" }
	SKY_RECTS = {}
	CameraManager:tp_register(hero, vec())
	CameraManager:update(dt)
	check(by_layer(3, 99)[1].color.r == TPV.sky_horizon[1], "unknown environment: default colours")	CameraManager.generated_level = nil
end

local view_flat = Quaternion.rotate(Quaternion(Vector3.up(), CameraManager:tp_input_yaw()), vec(0, 1, 0))
local fwd_flat = Vector3.normalize(vec(fwd.x, fwd.y, 0))
check(Vector3.dot(view_flat, fwd_flat) > 0.999, "stick 'up' maps to where the camera faces")

-- gameplay view is still the top-down one
local inside = CameraManager:is_position_inside_frustum(unit_pos, 0.1, 0.1, 0.1, 0.1)
check(inside, "helldiver counts as on-screen in the gameplay view")
local far = unit_pos + view_flat * 60
check(not CameraManager:is_position_inside_frustum(far, 0, 0, 0, 0), "a point 60 m ahead is off-screen for gameplay rules")
local sp = CameraManager:tp_gameplay_world_to_screen(unit_pos)
local back = CameraManager:tp_gameplay_screen_to_world(sp)
check(Vector3.distance(back, unit_pos) < 0.01, "gameplay projection round-trips")
local outside = CameraManager:get_closest_position_outside_frustum(unit_pos, 0)
check(Vector3.distance(outside, unit_pos) > 3, "closest off-screen point is pushed away from the helldiver")
check(LAST_LISTENER and Vector3.distance(LAST_LISTENER.p, pivot) < 0.5, "audio listener at the helldiver's head")

-- camera collision: wall 1.5 m behind the pivot
for i = 1, 20 do
	CameraManager:tp_register(hero, vec(0, 0, 0))
	CameraManager:update(dt)
	if pending_ray then pending_ray.cb(true, vec(), 1.1); pending_ray = nil end
end
d = Vector3.distance(cam_state.pos, pivot)
check(d < 1.6, string.format("camera pulls in in front of a wall (%.2f m)", d))

-- input stops (death, menus): falls back to top-down
for i = 1, 90 do CameraManager:update(dt) end
check(CameraManager.tp_weight == 0 and not CameraManager:tp_is_active(), "falls back to top-down without local input")
check(cam_state.pos.z > 5, "camera returns overhead")
check(cam_state.far == 1000, "original view distance restored for top-down")

-- unit destroyed while registered
CameraManager:tp_register(hero, vec())
hero.dead = true
CameraManager:update(dt)
check(CameraManager.tp_unit == nil, "forgets a destroyed helldiver")
hero.dead = false

-- non-follow states are never overridden
CameraManager:set_state("static")
for i = 1, 60 do CameraManager:tp_register(hero, vec()); CameraManager:update(dt) end
check(CameraManager.tp_weight == 0, "static/cutscene camera left alone")
VIEWPORT_CALLS = 0
CameraManager:is_position_inside_frustum(unit_pos, 0, 0, 0, 0)
check(VIEWPORT_CALLS == 1, "with third person off, screen checks use the game's own projection")

-- the ship (state_menu uses "follow_menu" and passes the players list)
local players = { { player_go = { owned = function() return true end, get = function(_, k) return hero end } } }
CameraManager:set_state("follow_menu")
for i = 1, 60 do CameraManager:tp_register(hero, vec()); CameraManager:update(dt, players) end
check(CameraManager.tp_weight == 1, "third person also works on the ship")
local ship_d = Vector3.distance(cam_state.pos, unit_pos + vec(0, 0, CameraManager.TPV.height))
check(ship_d < 3.3, string.format("camera sits closer on the ship (%.2f m)", ship_d))
check(cam_state.far == 1000, "no view distance cap on the ship (planets visible)")
-- ship floor probe: 4 points along the arm, the camera stops before the first
-- point with no floor under it (the glass / space)
local function ship_frames(answer)
	local last
	for i = 1, 40 do
		CameraManager:tp_register(hero, vec()); CameraManager:update(dt, players)
		for idx, r in ipairs(FLOOR_CASTS) do last = r; r.cb(answer(r)) end
		FLOOR_CASTS = {}
	end
	return Vector3.distance(cam_state.pos, unit_pos + vec(0, 0, CameraManager.TPV.height)), last
end
local head = unit_pos + vec(0, 0, CameraManager.TPV.height)
local d_edge = ship_frames(function(r) return Vector3.distance(r.from, head) < 2 end)
check(d_edge > 1.3 and d_edge < 1.7, string.format("floor ends 2 m out: camera stops at the last floor point (%.2f m)", d_edge))
local d_none = ship_frames(function() return false end)
check(d_none < 0.8, string.format("no floor at all: camera pulls right in (%.2f m)", d_none))
local d_full, last = ship_frames(function() return true end)
check(d_full > 2.8, string.format("floor everywhere: full distance (%.2f m)", d_full))
check(last and last.len == 5, "floor probes look 5 m down")
local d_again = ship_frames(function(r) return Vector3.distance(r.from, head) < 2 end)
check(math.abs(d_again - d_edge) < 0.05, "stable at the floor edge (no jitter)")
FLOOR_CASTS = {}CameraManager.TPV.in_ship = false
for i = 1, 60 do CameraManager:tp_register(hero, vec()); CameraManager:update(dt, players) end
check(CameraManager.tp_weight == 0, "ship third person can be switched off (TPV.in_ship)")
CameraManager.TPV.in_ship = true
-- opening a ship menu stops local input -> original ship framing
for i = 1, 30 do CameraManager:tp_register(hero, vec()); CameraManager:update(dt, players) end
for i = 1, 90 do CameraManager:update(dt, players) end
check(CameraManager.tp_weight == 0, "ship menus get the original camera back")
CameraManager:set_state("follow")

-- a new helldiver (hellpod drop) stays top-down for spawn_hold seconds
CameraManager.TPV.spawn_hold = 3.5
local hero2 = { name = "hero2" }
for i = 1, 90 do CameraManager:tp_register(hero2, vec()); CameraManager:update(dt) end
check(CameraManager.tp_weight == 0, "top-down while a new helldiver drops in")
for i = 1, 45 do CameraManager:tp_register(hero2, vec()); CameraManager:update(dt) end
check(CameraManager.tp_weight == 1, "third person once the drop is over")
CameraManager.TPV.spawn_hold = 0
for i = 1, 30 do CameraManager:tp_register(hero, vec()); CameraManager:update(dt) end

-- hellpod landing / cutscene: input still arrives but the camera stays top-down
for i = 1, 60 do CameraManager:tp_register(hero, vec(), "off"); CameraManager:update(dt) end
check(CameraManager.tp_weight == 0, "top-down while in the hellpod")
for i = 1, 60 do CameraManager:tp_register(hero, vec()); CameraManager:update(dt) end
check(CameraManager.tp_weight == 1, "third person after climbing out")

-- Input component -----------------------------------------------------------
print("input_component")
BaseComponent = { init = function() end, destroy = function() end }
function class(name, base) local c = {}; _G[name] = c; return c end
TempTableFactory = { get = function() return {} end }
dofile("lua/components/input_component.lua")

local comp = setmetatable({ commands = {} }, { __index = InputComponent })
function comp:queue_command_master(unit, target, name, data) self.commands[#self.commands + 1] = { target, name, data } end

local input = {
	is_active = true, move = vec(0, 1, 0), aim = vec(0, 0, 0), fire_button = 0, throw = 0, stratagems_button = 0,
	map_zoom = vec(), map_pan = vec()
}
local ctx = { state = { input_data = input, has_focus = true, was_active = true, output_table = {}, tmp_filter_output = {}, pad_number = 1 } }

local function run_input()
	comp.commands = {}
	comp:update_masters({ [hero] = ctx }, dt)
	CameraManager:update(dt)
	local out = {}
	for _, c in ipairs(comp.commands) do out[c[2]] = c[3] end
	return out
end

for i = 1, 40 do run_input() end
check(CameraManager:tp_is_active(), "input component registers the helldiver with the camera")

local out = run_input()
local mv = Vector3Aux.unbox(out.set_movement)
local view = Quaternion.rotate(Quaternion(Vector3.up(), CameraManager.tp_yaw), vec(0, 1, 0))
check(Vector3.dot(Vector3.normalize(mv), view) > 0.999, "left stick up runs toward the camera's facing")
check(Vector3.length(Vector3Aux.unbox(out.input.aim)) == 0, "not aiming while just running")

CharacterComponent = { get_hud_state = function() return "map" end }
out = run_input()
mv = Vector3Aux.unbox(out.set_movement)
local map_up = Quaternion.rotate(Quaternion(Vector3.up(), CameraManager.follow_spin), vec(0, 1, 0))
check(Vector3.dot(Vector3.normalize(mv), map_up) > 0.999, "map open: left stick pans north-up, not by facing")
CharacterComponent = { get_hud_state = function() return "default" end }
out = run_input()
mv = Vector3Aux.unbox(out.set_movement)
check(Vector3.dot(Vector3.normalize(mv), view) > 0.999, "map closed: movement follows the camera again")

HERO_ROT = Quaternion(Vector3.up(), CameraManager.tp_yaw) -- already facing the view
input.fire_button = 1
out = run_input()
local aim = Vector3Aux.unbox(out.input.aim)
check(Vector3.dot(aim, view) > 0.999, "firing aims straight down the view")
input.fire_button = 0
for i = 1, 6 do out = run_input() end
check(Vector3.length(Vector3Aux.unbox(out.input.aim)) > 0, "keeps aiming briefly after releasing fire")
for i = 1, 10 do out = run_input() end
check(Vector3.length(Vector3Aux.unbox(out.input.aim)) == 0, "stops aiming after the hold time")
HERO_ROT = nil

-- fire is held back until the helldiver faces the view
local view_yaw = CameraManager.tp_yaw
HERO_ROT = Quaternion(Vector3.up(), view_yaw + math.pi) -- facing the camera
input.fire_button = 1
out = run_input()
check(out.input.fire == false and Vector3.length(Vector3Aux.unbox(out.input.aim)) > 0, "R turns the helldiver but holds fire while facing away")
HERO_ROT = Quaternion(Vector3.up(), view_yaw + 1.5)
out = run_input()
check(out.input.fire == false, "still holding fire mid-turn")
HERO_ROT = Quaternion(Vector3.up(), view_yaw + 0.1)
out = run_input()
check(out.input.fire == true, "fires once facing the view")
HERO_ROT = Quaternion(Vector3.up(), view_yaw + 1.0)
out = run_input()
check(out.input.fire == true, "keeps firing for the rest of the press")
input.fire_button = 0
for i = 1, 20 do run_input() end
-- turn that never progresses (vehicle, downed): fires anyway after a moment
HERO_ROT = Quaternion(Vector3.up(), view_yaw + 2.5)
input.fire_button = 1
local fired_at
for i = 1, 30 do
	out = run_input()
	if out.input.fire and not fired_at then fired_at = i end
end
check(fired_at and fired_at * dt <= 0.3, string.format("stalled turn fires anyway (after %.2f s)", (fired_at or 99) * dt))
input.fire_button = 0
HERO_ROT = nil
for i = 1, 20 do run_input() end

input.throw = 1
out = run_input()
check(Vector3.dot(Vector3Aux.unbox(out.input.aim), view) > 0.99, "grenade throws go where you look")
input.throw = 0
for i = 1, 20 do run_input() end

input.stratagems_button = 1
input.move = vec(0, 0, 0)
for i = 1, 20 do out = run_input() end
check(Vector3.length(Vector3Aux.unbox(out.input.aim)) == 0, "holding L standing still doesn't aim (stratagem menu can open)")
input.stratagems_button = 0
input.move = vec(0, 1, 0)
for i = 1, 20 do run_input() end

-- a quick tap of R while facing away: turn, then one shot
HERO_ROT = Quaternion(Vector3.up(), CameraManager.tp_yaw + math.pi)
input.fire_button = 1
out = run_input()
check(out.input.fire == false, "tap: no shot while facing away")
input.fire_button = 0
out = run_input()
check(out.input.fire == false and Vector3.length(Vector3Aux.unbox(out.input.aim)) > 0, "tap released early: still turning, shot kept")
HERO_ROT = Quaternion(Vector3.up(), CameraManager.tp_yaw)
out = run_input()
check(out.input.fire == true, "tap: fires once facing the view")
out = run_input()
check(out.input.fire == false, "tap: only one shot")
HERO_ROT = nil
for i = 1, 20 do run_input() end

-- hellpod: the character's intro state turns third person off
CHAR.current_state = "cutscene"
for i = 1, 40 do run_input() end
check(not CameraManager:tp_is_active() and CameraManager.tp_weight == 0, "input component keeps the camera top-down in the hellpod")
CHAR.current_state = "idle"
for i = 1, 40 do run_input() end
check(CameraManager:tp_is_active(), "and switches to third person after")

-- mech: camera follows the mech, the stick turns the mech, no fire wait
local mech = { vehicle_type = "exosuit", pos = unit_pos + vec(2, 0, 0), rot = Quaternion(Vector3.up(), 1.0) }
CHAR.current_seat_unit = mech
for i = 1, 90 do out = run_input() end
local mech_yaw_ok = math.abs(CameraManager.tp_yaw - 1.0) < 0.01
check(mech_yaw_ok, string.format("mech camera swings behind the mech (yaw %.2f)", CameraManager.tp_yaw))
local md = Vector3.distance(cam_state.pos, mech.pos + vec(0, 0, CameraManager.TPV.mech_height))
check(math.abs(md - math.sqrt(8 ^ 2 + 0.4 ^ 2)) < 0.3, string.format("mech camera is higher and farther back (%.2f m)", md))
local mech_fwd = Quaternion.rotate(mech.rot, vec(0, 1, 0))
check(Vector3.dot(Vector3Aux.unbox(out.input.aim), mech_fwd) > 0.999, "mech aims straight ahead with the stick centred")
input.aim = vec(1, 0, 0)
out = run_input()
local a = Vector3Aux.unbox(out.input.aim)
check(Vector3.dot(a, mech_fwd) < 0.5 and mech_fwd.x * a.y - mech_fwd.y * a.x < 0, "right stick right turns the mech right")
input.aim = vec(0, 0, 0)
input.fire_button = 1
out = run_input()
check(out.input.fire == true, "mech fires immediately")
input.fire_button = 0
CHAR.current_seat_unit = nil
for i = 1, 30 do run_input() end

-- right stick turns the camera through the input component
local yaw_before = CameraManager.tp_yaw
input.aim = vec(1, 0, 0)
for i = 1, 10 do out = run_input() end
input.aim = vec(0, 0, 0)
check(CameraManager.tp_yaw < yaw_before - 0.3, "right stick turns the camera")
check(Vector3.length(Vector3Aux.unbox(out.input.aim)) == 0, "looking around doesn't force aiming (aim_on_look off)")

-- HUD markers behind the camera are sent off-screen (third person only)
do
	print("screen fix")
	CameraManager:set_state("follow")
	for i = 1, 60 do CameraManager:tp_register(hero, vec()); CameraManager:update(dt) end
	local eye = cam_state.pos
	local f = Quaternion.forward(cam_state.rot)
	local front = Camera.world_to_screen({}, eye + f * 10)
	local behind = Camera.world_to_screen({}, eye - f * 10)
	check(front.x == 480, "points in front of the camera project normally")
	check(behind.x < -1000, "points behind the camera go off-screen")
	CameraManager.tp_weight_saved = CameraManager.tp_weight
	CameraManager.tp_weight = 0
	check(Camera.world_to_screen({}, eye - f * 10).x == 480, "top-down: projection untouched")
	CameraManager.tp_weight = CameraManager.tp_weight_saved
end

-- jump pack: the pivot rises with the jump arc
do
	print("jump pack")
	CharacterStateJump = "jump"
	local function pivot_z()
		CameraManager:tp_register(hero, vec()); CameraManager:update(dt)
		return Vector3Aux.unbox(CameraManager.tp_pivot).z
	end
	for i = 1, 20 do pivot_z() end
	local ground = pivot_z()
	SLAVE_CHAR = { current_state = "replicated" } -- jump info only on the master copy
	CHAR.current_state, CHAR.jump_state, CHAR.jump_timer = "jump", 4, 0.7
	local top
	for i = 1, 20 do top = pivot_z() end
	check(top - ground > 1.8 and top - ground < 2.2, string.format("mid-jump: camera rises with the helldiver, half the arc (+%.1f m)", top - ground))
	check(CameraManager.tp_arm > 6.35, string.format("mid-jump: camera pulls back (%.1f m)", CameraManager.tp_arm))
	CHAR.current_state, CHAR.jump_state, CHAR.jump_timer = "idle", nil, nil
	for i = 1, 40 do top = pivot_z() end
	check(math.abs(top - ground) < 0.05, "after landing: back to normal height")
	SLAVE_CHAR = nil
end

-- level haze: read from the viewport's shading environment
do
	print("level haze")
	local env = newproxy(false)
	ShadingEnvironment = { vector3 = function(e, name) if e ~= env or name ~= "fog_color" then error("bad") end; return vec(0.9, 0.45, 0.3) end }
	viewport.shading_env_data = { current = env, other = 5 }
	viewport.unrelated = newproxy(false)
	CameraManager.generated_level = { environment_name = "desert", time_of_day = "day" }
	CameraManager.tp_haze_level = false
	SKY_RECTS = {}
	local function fog_now()
		SKY_RECTS = {}
		CameraManager:tp_register(hero, vec()); CameraManager:update(dt)
		local fog
		for _, x in ipairs(SKY_RECTS) do if x.layer >= 3 then fog = x end end
		return fog
	end
	local first = fog_now()
	check(CameraManager.tp_haze_info == "found viewport.shading_env_data.current", "finds the shading environment ("..tostring(CameraManager.tp_haze_info)..")")
	-- desert palette horizon is 222,150,130; the level haze is 229,114,76
	check(first and first.color.r < 229 and first.color.g > 140, string.format("first frame starts from the palette, no snap (%d,%d,%d)", first.color.r, first.color.g, first.color.b))
	local mid
	for i = 1, 14 do mid = fog_now() end
	check(mid.color.g < first.color.g and mid.color.g > 114, string.format("eases towards the level haze (%d,%d,%d)", mid.color.r, mid.color.g, mid.color.b))
	local fog
	for i = 1, 150 do fog = fog_now() end
	check(fog and fog.color.r == math.floor(0.9 * 255) and fog.color.g == math.floor(0.45 * 255), string.format("settles on the level's own haze colour (%d,%d,%d)", fog.color.r, fog.color.g, fog.color.b))
	ShadingEnvironment.vector3 = function() return vec(1.8, 0.9, 0.6) end
	CameraManager.tp_haze_timer = 0
	CameraManager:tp_register(hero, vec()); CameraManager:update(dt)
	check(CameraManager.tp_haze_rgb[1] == 255 and CameraManager.tp_haze_rgb[2] == 127, "bright (HDR) haze keeps its hue")
	-- an object that refuses fog_color: the readout says what it is and why
	viewport.shading_env_data = nil
	viewport.shading_environment = newproxy(false)
	ShadingEnvironment.vector3 = function(e, name) if name == "sun_color" then return vec(1, 1, 1) end; error("Could not find variable: " .. name) end
	CameraManager.tp_haze_level = false
	CameraManager:tp_register(hero, vec()); CameraManager:update(dt)
	local line = CameraManager.tp_haze_keys and CameraManager.tp_haze_keys[1] or ""
	check(CameraManager.tp_haze_info == "not found" and line:find("shading_environment %[userdata%]") and line:find("Could not find variable") and line:find("sun_color=ok") and line:find("fog_color=x"), "readout explains a failed read: " .. line)
	-- as on the Vita: type() names the engine object "shading_environment"
	local real_type = type
	local env2 = newproxy(false)
	type = function(v) if v == env2 then return "shading_environment" end return real_type(v) end
	viewport.shading_environment = env2
	viewport.shading_environment_path = "env_forest/shading_environment_03"
	ShadingEnvironment.vector3 = function(e, name) if e == env2 and name == "fog_color" then return vec(0.5, 0.6, 0.4) end; error("Could not find variable: " .. name) end
	CameraManager.tp_haze_level = false
	CameraManager:tp_register(hero, vec()); CameraManager:update(dt)
	type = real_type
	check(CameraManager.tp_haze_info == "found viewport.shading_environment" and CameraManager.tp_haze_rgb and CameraManager.tp_haze_rgb[2] == math.floor(0.6 * 255), "finds the environment when type() reports it by name (" .. tostring(CameraManager.tp_haze_info) .. ")")
	viewport.shading_environment_path = nil
	viewport.shading_environment = nil
	ShadingEnvironment = nil
	CameraManager.generated_level = nil
	CameraManager.tp_haze_level = false
	CameraManager:tp_register(hero, vec()); CameraManager:update(dt)
	check(CameraManager.tp_haze_rgb == nil and CameraManager.tp_haze_info == "no ShadingEnvironment API", "no API: falls back to the palette")
end

-- compass strip (drawn with the game's HdGui class)
do
	print("compass")
	local texts = {}
	local fonts_mock = {
		body_large = { font = "fonts/handel_normal", font_size = 18, material = "handel_normal" },
		heading = { font = "fonts/insignia_headliner", font_size = 32, material = "insignia_headliner" }
	}
	FontSettings = { fonts = fonts_mock }
	WorldManager = { has_gui = function() return true end }
	HdGui = function(world, name, mats)
		HDGUI_ARGS = { world = world, name = name, mats = mats }
		local g = { fonts = {} }
		function g:add_fonts(f) for k, v in pairs(f) do self.fonts[k] = v end end
		function g:set_current_font(n) self.current_font = self.fonts[n] end
		function g:rect() end
		function g:text(t, p, c, font) texts[#texts + 1] = { t = t, x = p.x, y = p.y, a = c.a, font = font } end
		function g:get_text_extents(t) return #t * 10 end
		function g:destroy() end
		return g
	end
	local function find(t) for _, e in ipairs(texts) do if e.t == t then return e end end end
	local spin = CameraManager.follow_spin
	CameraManager:tp_draw_compass(spin, 1)
	check(HDGUI_ARGS and HDGUI_ARGS.world == "game_world" and HDGUI_ARGS.mats[1] == "hud/hud", "compass uses the HUD's world and materials")
	local n = find("N")
	check(n and math.abs(n.x + 5 - 640) < 0.01, "facing map-up: N is centred")
	check(n and n.font == "fonts/insignia_headliner", "cardinal letters use the HUD heading font")
	check(find("S") == nil, "S (behind) is not shown")
	texts = {}
	CameraManager:tp_draw_compass(spin - math.rad(90), 1)
	local e, w = find("E"), find("N")
	check(e and math.abs(e.x + 5 - 640) < 0.01, "turned right 90 deg: E is centred")
	check(w and w.x < 640, "turned right: N moves to the left")
	texts = {}
	CameraManager:tp_register(hero, vec())
	CameraManager:update(dt)
	check(#texts > 0, "compass is drawn every frame in third person")
end

print(failures == 0 and "ALL PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
