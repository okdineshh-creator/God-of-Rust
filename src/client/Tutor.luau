--!strict
-- The lesson card: bottom centre, above the posture bar. A key cap for the
-- current input, a verb and one plain line. The server decides lessons
-- (Lesson events: Show, Done, Missed); a few client-only hints use the same
-- card once per session. One card at a time, queued with a short gap, never
-- during a cutscene, brawl or end screen. While a lesson's slow motion runs,
-- a soft dark vignette closes in from the screen edges.
--
-- Built once; every animation is driven from Tutor.step with no allocation.

local UserInputService = game:GetService("UserInputService")

local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local Tutor = {}

type Card = { action: string, verb: string, line: string }

local CARDS: { [string]: Card } = {
	-- Server lessons.
	Deflect = { action = "Guard", verb = "DEFLECT", line = "Press guard the moment the blade lands." },
	Evade = { action = "Dodge", verb = "EVADE", line = "Red sign. It cannot be guarded. Step out of it." },
	Heel = { action = "Dodge", verb = "EVADE", line = "The kick breaks your guard. Evade it." },
	Reap = { action = "Dodge", verb = "EVADE", line = "The pike reaches everywhere. Evade as it sweeps." },
	-- Client hints.
	Focus = { action = "Focus", verb = "FOCUS", line = "Fix your eyes on him. Keep him in front of you." },
	Guard = { action = "Guard", verb = "DEFLECT", line = "Blocking fills your posture. Deflect instead." },
	Flask = { action = "Flask", verb = "DRINK", line = "Drink. You carry three." },
	Critical = { action = "Crit", verb = "KILLING BLOW", line = "He is open. Strike the killing blow." },
	Broken = { action = "Dodge", verb = "RECOVER", line = "Your guard is gone. Evade, and strike to recover." },
	Turned = { action = "Guard", verb = "DEFLECT", line = "He turned your blade. His answer comes now." },
}

local KEYS: { [string]: { string } } = {
	-- keyboard and mouse, gamepad, touch (the touch buttons' own names)
	Guard = { "RMB", "L1", "GUARD" },
	Dodge = { "SPACE", "B", "DODGE" },
	Focus = { "Q", "R3", "LOCK" },
	Flask = { "R", "X", "FLASK" },
	Crit = { "F", "Y", "CRIT" },
}

local SLIDE_IN, SLIDE_OUT = 0.22, 0.2
local HINT_TIME = 4.2 -- seconds a client hint holds
local LESSON_MAX = 9 -- a server lesson card never outstays this without a verdict
local GAP = 0.45 -- seconds between two cards
local QUEUE_LIFE = 8 -- a queued card older than this is dropped
local SLOW_GUARD = 6 -- seconds a lesson slow vignette may wait for the slow

type Entry = { id: string, lesson: boolean, at: number }
type Current = { id: string, lesson: boolean, phase: string, t: number, appear: number }

local card: CanvasGroup? = nil
local keyText: TextLabel? = nil
local keyStroke: UIStroke? = nil
local verbText: TextLabel? = nil
local lineText: TextLabel? = nil
local tick: Frame? = nil
local veil: UIStyle.Vignette? = nil
local baseLift = 72

local queue: { Entry } = {}
local current: Current? = nil
local used: { [string]: boolean } = {}
local overrideAction: { [string]: string } = {} -- the server's `action` for a lesson, if sent
local gap = 0
local clock = 0
local blocked = false
local slowArmed, slowSeen, slowDeadline = false, false, 0
local slowOn, slowUntil = false, 0 -- the server's "Lesson" TimeScale entry, when seen
local veilLevel = 0

local function keyFor(action: string): string
	local set = KEYS[action]
	if not set then
		return action
	end
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Gamepad then set[2] elseif input == Enum.PreferredInput.Touch then set[3] else set[1]
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.TextStrokeColor3 = UIStyle.Soot
	t.TextStrokeTransparency = 0.55
	t.TextColor3 = UIStyle.Bone
	for k, v in props do
		(t :: any)[k] = v
	end
	t.Parent = parent
	return t
end

function Tutor.init(gui: ScreenGui)
	if card then
		return
	end
	veil = UIStyle.vignette(gui, "LessonVeil", UIStyle.Soot, 0.32, 0)

	local c = Instance.new("CanvasGroup")
	c.Name = "Lesson"
	c.AnchorPoint = Vector2.new(0.5, 1)
	c.Size = UDim2.fromOffset(520, 72)
	c.Position = UDim2.new(0.5, 0, 1, -baseLift)
	c.BackgroundColor3 = UIStyle.Soot
	c.BackgroundTransparency = 0.18
	c.GroupTransparency = 1
	c.Visible = false
	c.ZIndex = 7
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = c
	local edge = Instance.new("UIStroke")
	edge.Color, edge.Thickness, edge.Transparency = UIStyle.Brass, 1, 0.25
	edge.Parent = c
	local s = Instance.new("UIScale")
	s.Parent = c

	-- Key cap.
	local cap = Instance.new("Frame")
	cap.Name = "Key"
	cap.AnchorPoint = Vector2.new(0, 0.5)
	cap.Position = UDim2.new(0, 14, 0.5, 0)
	cap.Size = UDim2.fromOffset(78, 46)
	cap.BackgroundColor3 = Color3.fromRGB(34, 28, 24)
	cap.BorderSizePixel = 0
	cap.Parent = c
	local capCorner = Instance.new("UICorner")
	capCorner.CornerRadius = UDim.new(0, 6)
	capCorner.Parent = cap
	local capStroke = Instance.new("UIStroke")
	capStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	capStroke.Color, capStroke.Thickness = UIStyle.Bone, 1.5
	capStroke.Parent = cap
	keyStroke = capStroke
	local capText = text(cap, {
		Size = UDim2.new(1, -10, 1, -12),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		FontFace = UIStyle.label(Enum.FontWeight.Bold),
		TextScaled = true,
		TextColor3 = UIStyle.Bone,
	})
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize, limit.MinTextSize = 18, 10
	limit.Parent = capText
	keyText = capText

	-- A success tick drawn over the key cap (two bars, no glyph).
	local t = Instance.new("Frame")
	t.Name = "Tick"
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Visible = false
	t.Parent = cap
	local function leg(w: number, h: number, x: number, y: number, r: number)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.new(0.5, x, 0.5, y)
		f.Size = UDim2.fromOffset(w, h)
		f.Rotation = r
		f.BackgroundColor3 = UIStyle.Ember
		f.BorderSizePixel = 0
		f.Parent = t
	end
	leg(5, 14, -7, 4, -45)
	leg(5, 28, 5, -1, 38)
	tick = t

	verbText = text(c, {
		Position = UDim2.fromOffset(108, 8),
		Size = UDim2.new(1, -122, 0, 28),
		FontFace = UIStyle.title(Enum.FontWeight.Bold),
		TextSize = 26,
		TextColor3 = UIStyle.Ember,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local line = text(c, {
		Position = UDim2.fromOffset(108, 38),
		Size = UDim2.new(1, -122, 0, 24),
		FontFace = UIStyle.label(),
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local lineLimit = Instance.new("UITextSizeConstraint")
	lineLimit.MaxTextSize, lineLimit.MinTextSize = 16, UIStyle.MinText - 2
	lineLimit.Parent = line
	lineText = line

	c.Parent = gui
	card = c

	-- Readable on a phone: never shrink below 0.8.
	local function fit()
		local size = gui.AbsoluteSize
		local value = math.clamp(math.min(size.X / 925, size.Y / 525), 0.8, 1.15)
		s.Scale = value
		baseLift = 72 * value
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		local now = current
		if now and keyText then
			(keyText :: TextLabel).Text = keyFor(overrideAction[now.id] or CARDS[now.id].action)
		end
	end)
end

local function fill(id: string, action: string?)
	local def = CARDS[id]
	local key = keyText :: TextLabel
	key.Text = keyFor(action or def.action)
	key.Visible = true
	local mark = tick :: Frame
	mark.Visible = false
	local stroke = keyStroke :: UIStroke
	stroke.Color = UIStyle.Bone
	local verb, line = verbText :: TextLabel, lineText :: TextLabel
	verb.Text = def.verb
	line.Text = def.line
end

local function start(entry: Entry)
	current = { id = entry.id, lesson = entry.lesson, phase = "in", t = 0, appear = 0 }
	fill(entry.id, overrideAction[entry.id])
	local c = card :: CanvasGroup
	c.GroupTransparency = 1
	c.Visible = true
end

local function hide()
	current = nil
	local c = card
	if c then
		c.Visible = false
		c.GroupTransparency = 1
	end
end

local function enqueue(id: string, lesson: boolean, front: boolean)
	for i = #queue, 1, -1 do
		if queue[i].id == id then
			table.remove(queue, i)
		end
	end
	local entry: Entry = { id = id, lesson = lesson, at = clock }
	if front then
		table.insert(queue, 1, entry)
	else
		table.insert(queue, entry)
	end
end

-- A server Lesson event: { id, state = "Show" | "Done" | "Missed", action?, slow }.
function Tutor.lesson(d: { [string]: any })
	if not card then
		return
	end
	local id = d.id
	if typeof(id) ~= "string" or not CARDS[id] then
		return
	end
	if d.action == "Guard" or d.action == "Dodge" then
		overrideAction[id] = d.action
	end
	local now = current
	if d.state == "Show" then
		if d.slow == true then
			slowArmed, slowSeen, slowDeadline = true, false, clock + SLOW_GUARD
		end
		if now and now.id == id then
			if now.phase == "out" or now.phase == "in" then
				now.phase = "in"
			else
				now.phase, now.t = "hold", 0
			end
			fill(id, overrideAction[id])
			return
		end
		if now then
			now.phase = "out" -- a lesson outranks whatever card is up
			gap = 0
		end
		enqueue(id, true, true)
	elseif d.state == "Done" or d.state == "Missed" then
		slowArmed = false
		local done = d.state == "Done"
		Effects.play(if done then "Tick" else "Miss")
		if now and now.id == id and now.phase ~= "out" then
			now.phase, now.t = if done then "done" else "missed", 0
			local key, mark, stroke = keyText :: TextLabel, tick :: Frame, keyStroke :: UIStroke
			if done then
				key.Visible = false
				mark.Visible = true
				stroke.Color = UIStyle.Ember
			else
				stroke.Color = UIStyle.Blood
			end
		else
			for i = #queue, 1, -1 do
				if queue[i].id == id then
					table.remove(queue, i)
				end
			end
		end
	end
end

-- A client-only hint, once per session. Returns true when it was queued.
function Tutor.hint(id: string): boolean
	if not card or used[id] or not CARDS[id] then
		return false
	end
	used[id] = true
	enqueue(id, false, false)
	return true
end

-- Debug: show any card now, ignoring the once-per-session rule.
function Tutor.show(id: string)
	if not card or not CARDS[id] then
		return
	end
	if current then
		(current :: Current).phase = "out"
		gap = 0
	end
	enqueue(id, false, true)
end

function Tutor.used(id: string): boolean
	return used[id] == true
end

-- The server's lesson slow (its TimeScale id "Lesson") began or ended.
function Tutor.setSlow(on: boolean, duration: number?)
	slowOn = on
	slowUntil = clock + (duration or 3) + 0.1
	if not on then
		slowArmed = false
	end
end

-- No cards (cutscene, brawl, end screen). Hides the one up at once.
function Tutor.setBlocked(on: boolean)
	if on == blocked then
		return
	end
	blocked = on
	if on and current then
		hide()
	end
end

-- Death, reset: drop the card, the queue and the slow vignette.
function Tutor.clear()
	table.clear(queue)
	hide()
	slowArmed, slowSeen, slowOn = false, false, false
	veilLevel = 0
	if veil then
		(veil :: UIStyle.Vignette).set(0)
	end
	gap = 0
end

local function ease(x: number): number
	return 1 - (1 - x) * (1 - x)
end

-- Every frame: real seconds and the fight's time scale.
function Tutor.step(dt: number, timeScale: number)
	local c = card
	if not c then
		return
	end
	clock += dt

	-- The lesson's slow motion vignette, for exactly as long as the slow.
	if slowArmed then
		if timeScale < 0.95 then
			slowSeen = true
		elseif slowSeen or clock > slowDeadline then
			slowArmed = false
		end
	end
	if slowOn and clock > slowUntil then
		slowOn = false
	end
	local want = if (slowArmed or slowOn) and timeScale < 0.95 and not blocked then 0.85 else 0
	if veilLevel ~= want then
		local rate = if want > veilLevel then 5 else 3.5
		veilLevel = if want > veilLevel then math.min(want, veilLevel + dt * rate) else math.max(want, veilLevel - dt * rate)
		local v = veil :: UIStyle.Vignette
		v.set(veilLevel)
	end

	local now = current
	if not now then
		if blocked then
			return
		end
		gap -= dt
		if gap > 0 then
			return
		end
		while #queue > 0 do
			local entry = table.remove(queue, 1) :: Entry
			if clock - entry.at <= QUEUE_LIFE then
				start(entry)
				break
			end
		end
		return
	end

	local shake = 0
	if now.phase == "in" then
		now.appear = math.min(1, now.appear + dt / SLIDE_IN)
		if now.appear >= 1 then
			now.phase, now.t = "hold", 0
		end
	elseif now.phase == "hold" then
		now.t += dt
		if now.t >= (if now.lesson then LESSON_MAX else HINT_TIME) then
			now.phase = "out"
		end
	elseif now.phase == "done" then
		now.appear = math.min(1, now.appear + dt / SLIDE_IN)
		now.t += dt
		if now.t >= 0.6 then
			now.phase = "out"
		end
	elseif now.phase == "missed" then
		now.appear = math.min(1, now.appear + dt / SLIDE_IN)
		now.t += dt
		shake = math.sin(now.t * 70) * 9 * math.max(0, 1 - now.t / 0.4)
		if now.t >= 0.5 then
			now.phase = "out"
		end
	else -- out
		now.appear = math.max(0, now.appear - dt / SLIDE_OUT)
		if now.appear <= 0 then
			hide()
			gap = if #queue > 0 and queue[1].lesson then 0.1 else GAP
			return
		end
	end
	local a = ease(now.appear)
	c.GroupTransparency = 1 - a
	c.Position = UDim2.new(0.5, shake, 1, -baseLift + (1 - a) * 34)
end

return Tutor
