--!strict
-- Every boss in Part 1, by id, and the order they are fought in.

local Types = require(script.Parent.Types)
local Grell = require(script.Parent.Grell)
local Vane = require(script.Parent.Vane)

export type Definition = Types.Definition

local Catalog = {}

Catalog.First = "Grell"

Catalog.ById = {
	Grell = Grell,
	Vane = Vane,
} :: { [string]: Types.Definition }

function Catalog.get(id: string): Types.Definition?
	return Catalog.ById[id]
end

return Catalog
