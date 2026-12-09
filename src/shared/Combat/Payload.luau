--!strict
-- Remote payload checks. Pure logic. Every value a client sends is hostile
-- until one of these has looked at it: wrong types, NaN, infinities and
-- out-of-range numbers all come back as nil.

local Payload = {}

-- A finite number inside [min, max], else nil.
function Payload.number(value: unknown, min: number, max: number): number?
	if typeof(value) ~= "number" then
		return nil
	end
	local n = value :: number
	if n ~= n or n < min or n > max then
		return nil
	end
	return n
end

-- A whole number inside [min, max], else nil.
function Payload.integer(value: unknown, min: number, max: number): number?
	local n = Payload.number(value, min, max)
	if n == nil or n ~= math.floor(n) then
		return nil
	end
	return n
end

-- Any finite number, clamped into [min, max]; nil when it is not a number.
function Payload.clamped(value: unknown, min: number, max: number): number?
	if typeof(value) ~= "number" then
		return nil
	end
	local n = value :: number
	if n ~= n then
		return nil
	end
	return math.clamp(n, min, max)
end

function Payload.boolean(value: unknown): boolean?
	if typeof(value) ~= "boolean" then
		return nil
	end
	return value :: boolean
end

-- A string that is one of the allowed names, else nil.
function Payload.enum(value: unknown, allowed: { [string]: boolean }): string?
	if typeof(value) ~= "string" then
		return nil
	end
	local s = value :: string
	if #s > 32 or not allowed[s] then
		return nil
	end
	return s
end

-- A table to read fields from, else nil. Fields still need their own checks.
function Payload.fields(value: unknown): { [string]: unknown }?
	if typeof(value) ~= "table" then
		return nil
	end
	return value :: { [string]: unknown }
end

return Payload
