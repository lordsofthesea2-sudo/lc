--!nonstrict
-- config.lua
-- Build-dependent values live here and nowhere else.
-- Provenance tag format: [kind | build | source | verified-live]
-- Tiers:
--   confirmed = read from a dump of the running build and checked live
--   derived   = computed from a confirmed structure
--   unknown   = no input supplied; the feature that needs it is gated at runtime
--
-- Nothing in this file was guessed into a real value. Every slot that is still
-- empty is empty on purpose and has a resolver or a capture step behind it.

local Config = {}

Config.meta = {
	-- [unknown | no dump supplied | filled from game.PlaceId at runtime]
	placeId    = 0,
	buildStamp = "unresolved",
	dumpDate   = "",
}

Config.remote = {
	-- Exact instance name of the remote the game uses for NPC / quest traffic.
	-- [unknown | no remote dump supplied | Resolver + Capture fill this]
	explicitName = "",

	-- Optional name hints for the resolver. Left empty so the resolver ranks
	-- real observed traffic instead of trusting a name that may not exist on
	-- this build. Add exact strings here only after you have seen them.
	-- [hypothesis | operator must confirm against the running build]
	nameHints = {},

	containerName = "ReplicatedStorage",

	-- Argument tuple the game expects to accept a quest, as captured.
	-- [unknown | Capture writes this after one manual quest accept]
	questArgs = nil,

	-- Which index of questArgs carries the quest name and the level.
	-- 0 means unset. [unknown | read off the capture dump]
	questArgSlots = { questName = 0, level = 0 },
}

Config.world = {
	-- Folder holding live mob models. [unknown | Resolver scans Workspace]
	mobFolderName = "",

	-- Plausibility bounds for any position read or written.
	-- [derived | generic Roblox float sanity, not a measurement of this map]
	posAbsLimit = 30000,
	minMobs     = 1,
	maxScan     = 400,
	rescanAfter = 5.0,
}

-- questId -> { minLevel = n, maxLevel = n, mobName = "", npcCFrame = CFrame|nil }
-- [unknown | no quest dump supplied | Capture appends entries you confirm]
Config.quests = {}

Config.defaults = {
	farm = {
		mode           = "nearest", -- "nearest" | "quest"
		manualLevel    = 1,
		heightOffset   = 18,
		distanceOffset = 0,
		reacquireAfter = 4.0,
		attackInterval = 0.12,
		hitboxEnabled  = false,
		hitboxSize     = 30,
		respawnWait    = 1.5,
		tickBudget     = 1 / 60,
		maxRange       = 2500,
	},
	move = {
		holdCFrame   = true,
		platform     = false,
		zeroVelocity = true,
	},
	misc = {
		antiAfk     = true,
		captureHook = false,
		verbose     = false,
	},
	cfg = {
		fileName = "olliE_bf_autofarm.json",
	},
}

Config.ui = {
	toggleKey = Enum.KeyCode.Insert,
	farmKey   = Enum.KeyCode.F,
	unloadKey = Enum.KeyCode.End,

	accent = Color3.fromRGB(235, 130, 60),
	bg     = Color3.fromRGB(16, 16, 18),
	panel  = Color3.fromRGB(26, 26, 30),
	row    = Color3.fromRGB(34, 34, 39),
	text   = Color3.fromRGB(228, 228, 232),
	dim    = Color3.fromRGB(140, 140, 150),
	ok     = Color3.fromRGB(110, 200, 120),
	bad    = Color3.fromRGB(215, 95, 95),

	-- Desktop panel is fixed; touch panel is derived from the viewport every
	-- time the screen size changes, so a rotation or a split view cannot leave
	-- the panel half off the display.
	size = Vector2.new(540, 360),

	touch = {
		widthFrac  = 0.94,
		heightFrac = 0.80,
		minSize    = Vector2.new(280, 240),
		maxSize    = Vector2.new(560, 470),
		scale      = 1.28, -- row heights and text on a phone
		stripWidth = 86,
		fabSize    = 52,
		fabInset   = Vector2.new(14, 96),
		dragSlop   = 8, -- px of movement before a tap counts as a drag
	},
}

return Config
