--!strict
-- The lessons the duel teaches (Combat v07, section 1.5). Pure logic: which
-- lesson is due, and what a resolved lesson hit means. The duel (server/Duel)
-- forces the attack, runs the slow and sends the Lesson events.
--
-- A lesson is due from the At-th attack its boss starts in its phase
-- (counted from the moment its After lesson was done, if it has one) and
-- stays due, one forced attack after another, until it is Done. A slow lesson
-- that is missed counts a try; after Config.Lessons.Tries it is marked Done.
-- The book of lessons lives for the play session and survives retries.

local Lessons = {}

export type Action = "Guard" | "Dodge"

export type Lesson = {
	Id: string,
	Boss: string,
	Phase: string,
	Attack: string, -- the attack forced while the lesson is due
	At: number, -- due from this attack of the phase (1 = his first)
	After: string?, -- only once this lesson is Done; At then counts from that moment
	Action: Action?, -- the press the slow assists (nil: no assist)
	Slow: boolean, -- the fight slows as the hit closes in
}

export type Entry = {
	done: boolean,
	tries: number,
	anchor: number, -- phase attack count when the After lesson was done
}

export type Book = { [string]: Entry }

-- How the lesson hit was resolved: a deflect verdict, a dodge, out of reach
-- ("Away"), or never resolved at all ("Void": a phase gate, a death, a reset).
export type Result = "Perfect" | "Block" | "Hit" | "Dodged" | "Away" | "Void"

Lessons.List = {
	{ Id = "Deflect", Boss = "Grell", Phase = "Duel", Attack = "GuardChop", At = 1, Action = "Guard", Slow = true },
	{ Id = "Evade", Boss = "Grell", Phase = "Duel", Attack = "Shove", At = 2, After = "Deflect", Action = "Dodge", Slow = true },
	{ Id = "Heel", Boss = "Vane", Phase = "Comeback", Attack = "IronHeel", At = 1, Action = "Dodge", Slow = true },
	{ Id = "Reap", Boss = "Vane", Phase = "LastToll", Attack = "PikeReap", At = 1, Action = "Dodge", Slow = true },
	-- v08: the triple thrust is to be evaded, not guarded (its first thrust is slowed).
	{ Id = "Thrusts", Boss = "Vane", Phase = "LastToll", Attack = "PikeTriple", At = 2, After = "Reap", Action = "Dodge", Slow = true },
} :: { Lesson }

local byId: { [string]: Lesson } = {}
for _, lesson in Lessons.List do
	byId[lesson.Id] = lesson
end
Lessons.ById = byId

function Lessons.newBook(): Book
	local book: Book = {}
	for _, lesson in Lessons.List do
		book[lesson.Id] = { done = false, tries = 0, anchor = 0 }
	end
	return book
end

-- Every lesson back to the start, or all of them marked Done.
function Lessons.setAll(book: Book, done: boolean)
	for _, entry in book do
		entry.done = done
		entry.tries = 0
		entry.anchor = 0
	end
end

-- The lesson due for the next attack, if any. `phaseAttacks` is the number of
-- attacks the boss has started in this phase so far.
function Lessons.due(book: Book, bossId: string, phaseId: string, phaseAttacks: number): Lesson?
	for _, lesson in Lessons.List do
		local entry = book[lesson.Id]
		if entry and not entry.done and lesson.Boss == bossId and lesson.Phase == phaseId then
			local after = lesson.After
			local ready = true
			if after then
				local before = book[after]
				ready = before ~= nil and before.done
			end
			if ready then
				if phaseAttacks < entry.anchor then
					entry.anchor = 0 -- the phase started over (a retry)
				end
				if phaseAttacks - entry.anchor + 1 >= lesson.At then
					return lesson
				end
			end
		end
	end
	return nil
end

-- Did the player do what the lesson asked?
function Lessons.passed(lesson: Lesson, result: Result): boolean
	if lesson.Action == "Guard" then
		return result == "Perfect"
	elseif lesson.Action == "Dodge" then
		return result == "Dodged"
	end
	-- No assist (the heel): anything but being hit counts.
	return result == "Dodged" or result == "Away"
end

-- Record a resolved lesson hit. Returns the state to send ("Done" or
-- "Missed"). `tries` is Config.Lessons.Tries; `phaseAttacks` anchors the
-- lessons that wait on this one.
function Lessons.settle(book: Book, lesson: Lesson, result: Result, tries: number, phaseAttacks: number): "Done" | "Missed"
	local entry = book[lesson.Id]
	if not entry then
		return "Missed"
	end
	if Lessons.passed(lesson, result) then
		entry.done = true
		for _, other in Lessons.List do
			if other.After == lesson.Id then
				local waiting = book[other.Id]
				if waiting then
					waiting.anchor = phaseAttacks
				end
			end
		end
		return "Done"
	end
	if result == "Void" or (lesson.Slow and result == "Away") then
		return "Missed" -- never really tried: it simply comes again
	end
	if not lesson.Slow then
		entry.done = true -- shown once
		return "Missed"
	end
	entry.tries += 1
	if entry.tries >= tries then
		entry.done = true
	end
	return "Missed"
end

-- "Done" or "Pending:<tries>" per lesson, for the debug snapshot.
function Lessons.describe(book: Book): { [string]: string }
	local out: { [string]: string } = {}
	for id, entry in book do
		out[id] = if entry.done then "Done" else ("Pending:" .. entry.tries)
	end
	return out
end

return Lessons
