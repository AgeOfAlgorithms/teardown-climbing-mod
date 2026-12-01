-- Clamber's options (Mod Manager). In multiplayer the host's setting counts for everyone.
-- savegame.mod.mantleheight (float, metres): the highest ledge a player pulls themselves onto; unset = 1.4 (the
-- default), from 0.6 (knee height) up to 1.8 (head height). climb_move.lua reads it (clMantleRise).
-- savegame.mod.anywall (bool): Spiderman mode, every static wall climbable (climb_world.lua clClimbable).
-- savegame.mod.noladders (bool): ladders placed from the spawn menu are taken away at once (climb_world.lua refused).
-- savegame.mod.noprone (bool): no prone (double-tap crouch; climb_prone.lua).

local HEIGHTS = {0.6, 0.8, 1.0, 1.2, 1.4, 1.6, 1.8}
local NOTES = {"knee", "", "waist", "", "chest (default)", "", "head"}

-- a title, two buttons (the second one sets the key true) and a line under them; the cursor ends under the line
local function toggleRow(title, key, labels, note)
	UiColor(1, 1, 1)
	UiFont("regular.ttf", 28)
	UiText(title)
	UiTranslate(0, 52)
	local on = GetBool(key)
	for i, label in ipairs(labels) do
		UiPush()
		UiTranslate((i - 1.5) * 170, 0)
		if (i == 2) == on then UiColor(0.75, 0.9, 1) else UiColor(0.55, 0.55, 0.55) end
		UiFont("bold.ttf", 32)
		if UiTextButton(label, 150, 46) then SetBool(key, i == 2) end
		UiPop()
	end
	UiTranslate(0, 46)
	UiFont("regular.ttf", 21)
	UiColor(0.7, 0.7, 0.7)
	UiText(note)
	UiTranslate(0, 64)
end

function draw()
	local h = GetFloat("savegame.mod.mantleheight")
	local cur = 5                                             -- (unset: the default, 1.4)
	if h > 0 then
		cur = 1
		for i, v in ipairs(HEIGHTS) do
			if h >= v - 0.01 then cur = i end
		end
	end
	UiTranslate(UiCenter(), 90)
	UiAlign("center middle")
	UiFont("bold.ttf", 48)
	UiText("Clamber")
	UiTranslate(0, 75)
	UiFont("regular.ttf", 28)
	UiText("Mantle height: the highest ledge you pull yourself onto (from your feet)")
	UiTranslate(0, 58)
	for i, v in ipairs(HEIGHTS) do
		UiPush()
		UiTranslate((i - (#HEIGHTS + 1) / 2) * 150, 0)
		if i == cur then UiColor(0.75, 0.9, 1) else UiColor(0.55, 0.55, 0.55) end
		UiFont("bold.ttf", 32)
		if UiTextButton(string.format("%.1f m", v), 130, 46) then SetFloat("savegame.mod.mantleheight", v) end
		UiTranslate(0, 40)
		UiFont("regular.ttf", 20)
		UiText(NOTES[i])
		UiPop()
	end
	UiTranslate(0, 100)
	-- Spiderman mode (savegame.mod.anywall): every wall climbable, not only ladders and what a map marks
	toggleRow("Spiderman mode: climb any wall", "savegame.mod.anywall", {"Off", "On"},
		"Jump at a wall (or press interact at it) to grab it. Loose objects, vehicles and doors are never climbed.")
	-- savegame.mod.noladders: nobody can place ladders from the spawn menu
	toggleRow("Ladders in the spawn menu", "savegame.mod.noladders", {"Allowed", "Off"},
		"Off: a ladder placed from the spawn menu disappears at once. Ladders already there and the map's own stay.")
	-- savegame.mod.noprone: lying down (double-tap crouch)
	toggleRow("Prone: double-tap crouch to lie down and crawl", "savegame.mod.noprone", {"On", "Off"},
		"Crawl under anything half a metre high. Crouch once to get up into a crouch, twice to stand up.")
	UiColor(0.7, 0.7, 0.7)
	UiFont("regular.ttf", 21)
	UiText("In multiplayer the host's settings count for everyone.")
	UiTranslate(0, 62)
	UiColor(1, 1, 1)
	UiFont("bold.ttf", 32)
	if UiTextButton("Close", 200, 50) then Menu() end
end
