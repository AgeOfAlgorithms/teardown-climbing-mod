-- Clamber: PRONE (included by main.lua after climb_anim.lua). Double-tap crouch lies you down on your belly; while
-- prone one crouch press gets you up into a crouch, a double press stands you up (the user, 2026-11-30).
--
-- The engine's player is a capsule no script can make lower than a crouch (the player params cover speed, jump, fly and
-- a collision mask, no height). So a prone player's capsule collides with nothing but PRONE_LAYER: a small invisible
-- static plate under the feet, moved by the host every update to the floor under them, and the host moves them itself
-- (walking speed 0, the velocity from the keys) with its own checks for a body PRONE_H high and ~1.8 m long: walls,
-- gaps lower than PRONE_H, edges, steps. So a prone player crawls under anything PRONE_H or higher.
--   Getting up needs room for the capsule the engine will use (its crouch state: held on a keyboard, toggled on a
--   gamepad): a crouch PRONE_CROUCH_H, standing PRONE_STAND_H; without it you stay down ("No room to get up").
--   A floor steeper than PRONE_MAX_SLOPE: prone gives way to the engine's own crouch / stand (if there is room).
--   On the floor the body lies along its slope. Your own view: first person, low (the eye at the head, ~0.3 m up).
--   Everyone sees the crawl: the body tipped onto its belly (the animator root), arms and knees IK'd in the army-crawl
--   rhythm (right arm + left knee, then left arm + right knee), driven by the distance crawled.
-- Registry: climbing.prone.<p> (bool, synced) while p is prone; climbing.noprone (a mode: no prone) and the host's
-- option savegame.mod.noprone; climbing.block.<p> and climbing.off end it; climbing.noanim.<p> leaves the pose alone.

PRONE_LAYER = 8                     -- the plates' collision layer (no other mod here uses 8: 2, 4, 16, 32, 64, 128 are)
PRONE_H = 0.5                       -- m: the room a prone body needs above the floor
PRONE_FRONT, PRONE_BACK, PRONE_SIDE = 0.95, 0.85, 0.3   -- m from the player's point: the head, the feet, each side
PRONE_SPEED, PRONE_SPEED_BACK = 0.9, 0.55                -- m/s: crawling forward; backwards / sideways
PRONE_TAP = 0.35                    -- s: two crouch presses this close are a double tap
PRONE_MAX_SLOPE = 30                -- deg
PRONE_STAND_H, PRONE_CROUCH_H = 1.85, 1.25               -- m: room to stand / crouch when getting up
PRONE_DROP, PRONE_RISE = 0.45, 0.25 -- m: a lower floor than this ahead is an edge, a higher one a step (not crawled)
PRONE_EYE = 0.3                     -- m: the eye over the floor
PRONE_GROUND_UP = 0.3               -- m: the floor rays of the body's frame start this far over the last floor found
PRONE_CAM_CLEAR = 0.18              -- m: your camera stays this far over the floor under it
PRONE_TOOL_FWD, PRONE_TOOL_UP = 0.1, 0.05   -- m: the held tool's origin ahead of / over the right hand's target
PRONE_CAM3_UP, PRONE_CAM3_DIST = 0.45, 2.6   -- m: the third-person camera looks at this far over the feet, from this far back
PRONE_CAM_EASE = 30                 -- 1/s: the camera eased onto the player (physics steps under a faster screen)
PRONE_CYCLE = 1.0                   -- m crawled per full arm cycle (right + left)
PRONE_HEAD_LIFT = {{"neck", 40}, {"head", 35}}            -- deg each tips back: the face looks ahead, not at the floor
PRONE_PROBE = 0.3                  -- m over the feet the floor is looked for from (under a slab just over PRONE_H too)
PRONE_FLOORISH = 0.64               -- a hit this level (normal y; ~50 deg) is a floor to crawl onto, not a wall

CP = {A = {}}

-- ------------------------------------------------------------------ host
local UP = Vec(0, 1, 0)

local function noProne()
	return GetBool("climbing.noprone") or GetBool("savegame.mod.noprone")
end

-- the floor under a point: y, normal (nil: none within reach)
local function floorAt(p, pos, above, reach)
	local hit, d, n = clRay(p, VecAdd(pos, Vec(0, above, 0)), Vec(0, -1, 0), reach, 0)
	if not hit then return nil end
	return pos[2] + above - d, n
end

local function slopeOf(n) return math.deg(math.acos(clClamp(n[2], -1, 1))) end

-- room straight up from the floor at pos, h metres (a capsule-wide sphere)
function clProneRoom(p, pos, h)
	local r = 0.25
	local from = VecAdd(pos, Vec(0, 0.05 + r, 0))
	return not clRay(p, from, UP, math.max(0.01, h - 0.05 - 2 * r), r)
end

-- can the prone body (its point at `from`, facing fwd) move by `step`? -> the floor y and normal there, or nil
local function proneClear(p, from, step, fwd)
	local dest = VecAdd(from, step)
	local gy, n = floorAt(p, dest, PRONE_PROBE, PRONE_PROBE + PRONE_DROP)
	if not gy or gy > from[2] + PRONE_RISE then return nil end
	local len = VecLength(step)
	if len > 1e-5 then
		local dir = VecScale(step, 1 / len)
		local along = VecNormalize(VecSub(dir, VecScale(n, VecDot(dir, n))))          -- (along the floor's plane)
		local right = VecCross(fwd, UP)
		local reach = PRONE_SIDE * math.abs(VecDot(dir, right)) +
			(VecDot(dir, fwd) >= 0 and PRONE_FRONT or PRONE_BACK) * math.abs(VecDot(dir, fwd))
		for _, h in ipairs({0.18, 0.36}) do
			local o = VecAdd(Vec(from[1], from[2], from[3]), VecScale(n, h))
			local hit, _, hn = clRay(p, o, along, reach + len, 0.1)
			if hit and hn[2] < PRONE_FLOORISH then return nil end          -- (a wall; a ramp ahead is crawled onto)
			if hit and slopeOf(hn) > PRONE_MAX_SLOPE + 0.5 then return nil, "steep" end   -- (too steep to lie on)
		end
	end
	-- room overhead along the body (head, middle, feet), each from the floor under it (a ramp under the head): that
	-- floor looked for from no higher than a PRONE_H gap allows
	for _, s in ipairs({PRONE_FRONT - 0.2, 0, -(PRONE_BACK - 0.2)}) do
		local q = VecAdd(dest, VecScale(fwd, s))
		local top = gy + math.min(PRONE_PROBE + 0.58 * math.abs(s), PRONE_H - 0.05)
		local fy = floorAt(p, Vec(q[1], top, q[3]), 0, top - gy + 0.6) or gy
		if clRay(p, Vec(q[1], fy + 0.22, q[3]), UP, PRONE_H - 0.22 - 0.12, 0.12) then return nil end
	end
	return gy, n
end

local function platePlace(pr, pos)
	if pr.plate and IsHandleValid(pr.plate) then SetBodyTransform(pr.plate, Transform(pos)) end
end

-- 1.4 m square: a joined machine's own player trails the host's plate while crawling (0.2 m in two windows on one
-- PC, 0.45 m when stopping; more with real lag) and sank at the edge of a 0.6 m one.
-- (rock, not unphysical: a player stands on no unphysical shape, whatever its layer - probed 2026-12-11,
--  tools/autotest/mp_probe.lua: unphysical fell through on all 8 layers, rock held on all 8)
local function plateSpawn(pos)
	local xml = "<body tags='climbstep'><voxbox tags='invisible unbreakable climbstep' size='14 1 14' " ..
		"pos='-0.7 -0.1 -0.7' material='rock'/></body>"
	local body
	for _, e in ipairs(Spawn(xml, Transform(pos), true) or {}) do
		local t = GetEntityType(e)
		if t == "body" then body = e elseif t == "shape" then SetShapeCollisionFilter(e, PRONE_LAYER, 255) end
	end
	return body
end

local function proneStart(p, m, feet)
	local ok, mask = pcall(GetPlayerParam, "CollisionMask", p)
	m.prone = {mask = ok and tonumber(mask) or 255, plate = plateSpawn(VecAdd(feet, Vec(0, -0.01, 0))), pend = nil}
	m.pos, m.dr = VecCopy(feet), nil                                -- (the drive's path starts here)
	SetPlayerParam("CollisionMask", PRONE_LAYER, p)
	SetPlayerVelocity(Vec(0, 0, 0), p)
	SetBool("climbing.prone." .. p, true, true)
	return true
end

function clProneEnd(p, m)
	local pr = m.prone
	if not pr then return end
	if pr.plate and IsHandleValid(pr.plate) then Delete(pr.plate) end
	SetPlayerParam("CollisionMask", pr.mask, p)
	SetBool("climbing.prone." .. p, false, true)
	m.prone, m.tap, m.pos, m.dr = nil, nil, nil, nil
	m.cool = math.max(m.cool or 0, 0.3)
end

-- getting up: the capsule the engine will use now (its crouch state) must fit; else a notice, still prone
local function tryGetUp(p, m, feet)
	local h = GetPlayerCrouch(p) > 0.5 and PRONE_CROUCH_H or PRONE_STAND_H
	if clProneRoom(p, feet, h) then clProneEnd(p, m); return true end
	local pr = m.prone
	if (pr.msgT or -10) < m.t - 2 then
		pr.msgT = m.t
		ClientCall(p, "client.climbProneMsg", "No room to get up")
	end
	return false
end

-- server.update, per player (not climbing, not blocked). True while prone (the climbing skips this player).
-- k: the keys (readKeys), m.t: the player's clock.
function clProneUpdate(p, m, k, feet, grounded, dt)
	local press = k.crouch and not m.crouchWas
	m.crouchWas = k.crouch
	local pr = m.prone
	if not pr then
		if m.mode or noProne() then m.tap = nil; return false end
		if press then
			if m.tap and m.t - m.tap <= PRONE_TAP and grounded and not IsPointInWater(VecAdd(feet, Vec(0, 0.3, 0))) then
				m.tap = nil
				return proneStart(p, m, feet)
			end
			m.tap = m.t
		end
		return false
	end
	if noProne() or IsPointInWater(VecAdd(feet, Vec(0, 0.3, 0))) then clProneEnd(p, m); return false end
	-- teleported or knocked away (a respawn, another mod, an explosion): no longer lying here
	if m.pos and VecLength(VecSub(feet, m.pos)) > 0.5 then clProneEnd(p, m); return false end
	-- crouch presses: a second within PRONE_TAP = stand up; one alone (when the time is up) = crouch. Either way the
	-- engine's own crouch state then decides (held key / gamepad toggle) - only the room needed differs.
	if press then
		if pr.pend and m.t - pr.pend <= PRONE_TAP then
			pr.pend = nil
			if tryGetUp(p, m, feet) then return false end
		else
			pr.pend = m.t
		end
	elseif pr.pend and m.t - pr.pend > PRONE_TAP then
		pr.pend = nil
		if tryGetUp(p, m, feet) then return false end
	end
	-- the floor here: too steep -> up (if there is room)
	local gy, n = floorAt(p, feet, PRONE_PROBE, PRONE_PROBE + PRONE_DROP)
	if not gy then clProneEnd(p, m); return false end                -- (nothing under you: fall as yourself)
	if slopeOf(n) > PRONE_MAX_SLOPE + 0.5 then
		if tryGetUp(p, m, feet) then return false end
	end
	-- the move: from the keys, relative to the view; blocked moves slide along (forward / sideways parts alone)
	local fwd = clHoriz(TransformToParentVec(GetPlayerTransform(p), Vec(0, 0, -1)))
	local right = VecCross(fwd, UP)
	local f = (k.up and 1 or 0) - (k.down and 1 or 0)
	local s = (k.right and 1 or 0) - (k.left and 1 or 0)
	local step = Vec(0, 0, 0)
	if f ~= 0 or s ~= 0 then
		local w = VecNormalize(VecAdd(VecScale(fwd, f), VecScale(right, s)))
		local sp = (f > 0 and s == 0) and PRONE_SPEED or PRONE_SPEED_BACK
		step = VecScale(w, sp * dt)
	end
	-- the path: m.pos (where the feet should be now; the climbing's drive), moved by the step along the floor
	local at = m.pos or feet
	local ny = gy
	if VecLength(step) > 1e-6 then
		local tries = {step, VecScale(fwd, VecDot(step, fwd)), VecScale(right, VecDot(step, right))}
		local moved, steep = false, false
		for _, st in ipairs(tries) do
			if VecLength(st) > 1e-6 then
				local y, why = proneClear(p, at, st, fwd)
				if y then step, ny, moved = st, y, true; break end
				if why == "steep" then steep = true end
			end
		end
		if not moved then
			step = Vec(0, 0, 0)
			if steep and tryGetUp(p, m, feet) then return false end      -- (crawling into a floor over 30 deg: up)
		end
	end
	local moving = VecLength(step) > 1e-6
	local dest = VecAdd(at, step)
	dest[2] = ny
	-- A still crawler RESTS on the plate (its top at the floor's height, no drive). Until 1.0.11 the drive alone held
	-- them (the velocity cancelling gravity; the plate, unphysical then, carried nobody): in the air for the engine,
	-- and a joined machine lets a player who is in the air and not moving fall on its own screen - lying still, the
	-- host sank 30 m through the ground on the client's, the client 3 m on its own (two windows, 2026-12-11; a user:
	-- "in MP ... they glitch into ground and you cant see them"). Crawling: by velocity (the drive learns and cancels
	-- gravity), the plate 4 cm under the feet (not walked on)
	if not moving then
		platePlace(pr, Vec(dest[1], ny, dest[3]))
		m.pos = VecCopy(dest)
		m.dr = {drift = Vec(0, -GRAVITY_G * dt, 0)}                  -- (crawling again: the drive starts from gravity's pull)
	else
		clDrive(p, m, dest, dt, feet, true)
		platePlace(pr, Vec(dest[1], ny - (moving and 0.04 or 0.01), dest[3]))
	end
	if GetPlayerParam("CollisionMask", p) ~= PRONE_LAYER then SetPlayerParam("CollisionMask", PRONE_LAYER, p) end
	return true
end

-- every update and tick: no walking, no jumping of the engine's own while prone
function clProneHold(p, m)
	if m.prone then
		SetPlayerParam("walkingSpeed", 0, p)
		SetPlayerParam("jumpSpeed", 0, p)
	end
end

function clIsProne(p)
	local m = CM.st[p]
	return m ~= nil and m.prone ~= nil
end

-- ------------------------------------------------------------------ every machine
local function ik(anim, limb, pos, rot, w)
	SetAnimatorTransformIK(anim, limb[1], limb[2], Transform(pos, rot), w, IK_HISTORY, false, true)
end

function client.climbProneMsg(text)
	SetString("hud.notification", text)
end

-- the floor's height under a point near height y (the ray starts PRONE_GROUND_UP over y: under a low ceiling)
local function groundAt(p, x, y, z)
	QueryRequire("physical")
	QueryCollisionMask(CL_RAYMASK)
	clRejectSteps()
	QueryRejectPlayer(p)
	local hit, d, n = QueryRaycast(Vec(x, y + PRONE_GROUND_UP, z), Vec(0, -1, 0), PRONE_GROUND_UP + 0.8, 0)
	if hit and n[2] >= 0.5 then return y + PRONE_GROUND_UP - d, n end
	return nil
end

-- the body's frame on the floor: h (the head's way, along the floor), n (the floor's normal), s (the body's right) and
-- base (the point of the floor line under the feet). The pitch is the line through the floor under the HEAD and under
-- the legs' end (found walking out from the feet in two steps each way, each from the last height), not the floor's
-- normal under the feet alone: at the foot of a slope, a crest or a bump that put the head - and your camera - under
-- the ground (users, 2026-12-10: "proning makes the camera clip through the ground"). The roll is the feet's floor's.
-- Over PRONE_MAX_SLOPE the pitch stays at it
local function proneFrame(p, feet)
	local fwd = clHoriz(TransformToParentVec(GetPlayerTransform(p), Vec(0, 0, -1)))
	local y0, n0 = groundAt(p, feet[1], feet[2], feet[3])
	if not y0 then y0, n0 = feet[2], Vec(0, 1, 0) end
	local function walk(dist)                                        -- (the floor dist along fwd from the feet, in two steps)
		local y = y0
		for i = 1, 2 do
			local k = dist * i / 2
			local gy = groundAt(p, feet[1] + fwd[1] * k, y, feet[3] + fwd[3] * k)
			if not gy then return nil end
			y = gy
		end
		return y
	end
	local yf, yb = walk(PRONE_FRONT - 0.15), walk(-PRONE_BACK)
	local lim = math.tan(math.rad(PRONE_MAX_SLOPE))
	local slope                                                       -- (rise per metre along fwd)
	if yf and yb then slope = (yf - yb) / (PRONE_FRONT - 0.15 + PRONE_BACK)
	elseif yf then slope = (yf - y0) / (PRONE_FRONT - 0.15)
	elseif yb then slope = (y0 - yb) / PRONE_BACK
	else slope = -VecDot(n0, fwd) / math.max(0.5, n0[2]) end
	slope = math.max(-lim, math.min(lim, slope))
	local h = VecNormalize(Vec(fwd[1], slope, fwd[3]))
	-- the line's height under the feet: over all three floors (a crest lifts the body, a dip leaves it bridging)
	local by = y0
	if yf then by = math.max(by, yf - slope * (PRONE_FRONT - 0.15)) end
	if yb then by = math.max(by, yb + slope * PRONE_BACK) end
	local s0 = VecNormalize(VecCross(fwd, UP))
	local roll = math.max(-lim, math.min(lim, -VecDot(n0, s0) / math.max(0.5, n0[2])))
	local s = VecNormalize(Vec(s0[1], roll, s0[3]))
	local n = VecNormalize(VecCross(s, h))
	return h, n, VecNormalize(VecCross(h, n)), Vec(feet[1], by, feet[3])
end

-- client.tick: the crawl's progress (the limbs' rhythm) and your own low first-person view
function clProneClientTick(dt)
	local me = GetLocalPlayer()
	for _, p in ipairs(GetAllPlayers() or {}) do
		local on = GetBool("climbing.prone." .. p)
		local a = CP.A[p]
		if on then
			local feet = GetPlayerTransform(p).pos
			if not a then a = {dist = 0, feet = VecCopy(feet), still = 0}; CP.A[p] = a end
			local mv = VecLength(VecSub(feet, a.feet))
			if mv > 0.5 then mv = 0 end
			a.dist = a.dist + mv
			a.still = mv > 0.15 * dt and 0 or a.still + dt
			a.feet = VecCopy(feet)
		elseif a then
			CP.A[p] = nil
			if a.posed then
				SetString("game.override.animation." .. p, "")
				SetFloat("game.override.animation." .. p .. ".weight", 0)
			end
		end
	end
	-- your own camera while prone: set outright every frame (SetCameraTransform), looking where you look.
	-- First person: at the lying body's head. Third person (the player's own setting, options.game.thirdperson): behind
	-- and over the body, pulled in before anything in the way, your body drawn (the user, 2026-12-01: "I just want to
	-- see what I look like when proning"). A camera OFFSET did not hold: the eye the game reports carries the offset or
	-- not (client.tick runs twice per eye update), it is applied in a frame that turns with the view, and the game's
	-- third-person camera took it too - the user: shaking, through the floor, beside the body, in and out of the walls
	if GetBool("climbing.prone." .. me) then
		local feet = GetPlayerTransform(me).pos
		local h, n, _, base = proneFrame(me, feet)
		local rot = GetPlayerEyeTransform(me).rot
		local look = TransformToParentVec(Transform(Vec(0, 0, 0), rot), Vec(0, 0, -1))
		local head = VecAdd(VecAdd(base, VecScale(h, PRONE_FRONT - 0.15)), VecScale(n, PRONE_EYE))
		local want = head
		local third = GetBool("options.game.thirdperson")
		if CLIMB_TEST and CLIMB_TEST.third ~= nil then third = CLIMB_TEST.third end   -- (a TEST copy never writes the option)
		if third then
			SetBool("game.thirdperson", true)                              -- (a set camera counts as first person: the body hidden)
			local pivot = VecAdd(base, VecScale(n, PRONE_CAM3_UP))
			local back = VecScale(look, -1)
			clRejectSteps()
			QueryRejectPlayer(me)
			local hit, d = QueryRaycast(pivot, back, PRONE_CAM3_DIST + 0.2, 0.15)
			want = VecAdd(pivot, VecScale(back, hit and math.max(0.1, d - 0.2) or PRONE_CAM3_DIST))
		end
		if not third then
			-- (first person: your own body not drawn - with the camera set the game went on drawing it, 297 of 297
			-- frames in the TEST; the user, 2026-12-01: "my face is in the way ... something flickers into view")
			RequestFirstPerson(true)
			SetBool("game.thirdperson", false)
		end
		CP.third = third
		-- (the player moves in physics steps, the screen is drawn more often: eased, or the view judders)
		local c = CP.cam
		if not c or VecLength(VecSub(want, c)) > 1.0 then c = want
		else c = VecLerp(c, want, math.min(1, dt * PRONE_CAM_EASE)) end
		-- (never in the floor: the floor under the camera, looked for from just over it - not from higher, a low
		-- ceiling's underside would count as floor)
		local gy = groundAt(me, c[1], c[2] + 0.08 - PRONE_GROUND_UP, c[3])
		if gy and c[2] < gy + PRONE_CAM_CLEAR then c = Vec(c[1], gy + PRONE_CAM_CLEAR, c[3]) end
		CP.cam = c
		SetCameraTransform(Transform(c, rot))
	else
		CP.cam = nil
	end
end

local function smooth(x) return x * x * (3 - 2 * x) end

-- client.postUpdate: every prone player's body (after the game's locomotion, like the climbing pose)
function clProneClientPostUpdate(dt)
	local me = GetLocalPlayer()
	local fp = not GetBool("game.thirdperson")
	if CP.cam then fp = not CP.third end                           -- (prone yourself: as the camera above decided)
	for p, a in pairs(CP.A) do
		local anim = IsPlayerValid(p) and GetPlayerAnimator(p) or 0
		if anim ~= 0 and not GetBool("climbing.noanim." .. p) and not (p == me and fp) then
			SetString("game.override.animation." .. p, "idle_1")
			SetFloat("game.override.animation." .. p .. ".weight", 1)
			a.posed = true
			local feet = GetPlayerTransform(p).pos
			local h, n, s, fbase = proneFrame(p, feet)
			-- the root tipped onto the belly: the model's up -> h, its front (the player's facing) -> down the normal
			local at = GetAnimatorTransform(anim)
			if at and at.rot then
				local pf = clHoriz(TransformToParentVec(GetPlayerTransform(p), Vec(0, 0, -1)))
				local q1 = QuatAlignXZ(VecCross(UP, VecScale(pf, -1)), VecScale(pf, -1))
				local q2 = QuatAlignXZ(VecCross(h, n), n)
				local d = QuatRotateQuat(q2, Quat(-q1[1], -q1[2], -q1[3], q1[4]))
				local root = Transform(VecAdd(VecSub(fbase, VecScale(h, PRONE_BACK + 0.05)), VecScale(n, 0.16)),
					QuatRotateQuat(d, at.rot))
				-- (the neck and head as they were under the old root, carried over to the new one: root * old^-1 * bone)
				local bones = {}
				for _, b in ipairs(PRONE_HEAD_LIFT) do
					local B = GetBoneWorldTransform(anim, b[1])
					if B and B.rot then
						local r = at.rot
						bones[b[1]] = QuatRotateQuat(root.rot, QuatRotateQuat(Quat(-r[1], -r[2], -r[3], r[4]), B.rot))
					end
				end
				SetAnimatorTransform(anim, root)
				-- the face up off the floor, looking ahead: neck and head tipped back about the body's side axis (the
				-- tip left the face looking straight down; the user, 2026-11-30: "face should be facing forward")
				for _, b in ipairs(PRONE_HEAD_LIFT) do
					local br = bones[b[1]]
					if br then
						local q = QuatAxisAngle(s, b[2])
						local inv = Quat(-br[1], -br[2], -br[3], br[4])
						RotateBone(anim, b[1], QuatRotateQuat(QuatRotateQuat(inv, q), br), 1)
					end
				end
			end
			-- the army crawl: right arm reaches with the left knee drawn up, then the other pair; still: hands ahead
			local ph = (a.dist / PRONE_CYCLE) * 2 * math.pi
			local moving = a.still < 0.15
			local sr = moving and math.sin(ph) or 0
			local lift = moving and math.max(0, math.cos(ph)) or 0
			local base = VecAdd(fbase, VecScale(n, 0.06))
			local function at2(fw, side, up) return VecAdd(VecAdd(VecAdd(base, VecScale(h, fw)), VecScale(s, side)), VecScale(n, up)) end
			local rot = QuatLookAt(Vec(0, 0, 0), h)
			local frot = QuatLookAt(Vec(0, 0, 0), VecScale(n, -1))
			ik(anim, CA_LIMBS[1], at2(PRONE_FRONT - 0.25 + 0.3 * sr, 0.3, 0.06 * lift), rot, 1)                 -- hand_r
			ik(anim, CA_LIMBS[3], at2(PRONE_FRONT - 0.25 - 0.3 * sr, -0.3, 0.06 * (moving and math.max(0, -math.cos(ph)) or 0)), rot, 1) -- hand_l
			local kl, kr = math.max(0, sr), math.max(0, -sr)
			ik(anim, CA_LIMBS[2], at2(-PRONE_BACK + 0.35 * smooth(kl), -(0.14 + 0.22 * kl), 0.02), frot, 1)   -- foot_l
			ik(anim, CA_LIMBS[4], at2(-PRONE_BACK + 0.35 * smooth(kr), 0.14 + 0.22 * kr, 0.02), frot, 1)      -- foot_r
			-- the held tool: in the right hand, flat along the body (the user, 2026-12-10: "shouldn't the weapon/tool be
			-- attached to the hand? When proning, this weapon should lie flat on the ground"). The game places a tool
			-- for a standing player, so it hung upright over the prone body. EVERY held tool, one
			-- rule here (the user: "a more generic solution, not just ad hoc"): mods that animate their own tools stand
			-- back while climbing.prone.<p> is set (the Inventory's melee engine and Tools Pack do)
			local tb = GetToolBody(p)
			if tb and tb ~= 0 then
				local hp = at2(PRONE_FRONT - 0.25 + 0.3 * sr + PRONE_TOOL_FWD, 0.3, 0.06 * lift + PRONE_TOOL_UP)
				SetBodyTransform(tb, Transform(hp, QuatRotateQuat(QuatAxisAngle(h, -90), rot)))
			end
		end
	end
end
