--!nocheck
-- Unit test runner for the pure combat logic. Run from the repo root:
--     lune run tests/run.luau
-- (Lune: https://github.com/lune-org/lune). No Roblox needed.
--
-- The game modules use Roblox-style requires (require(script.Parent.X)), so
-- this runner builds a small stand-in instance tree over src/shared and loads
-- each module with a `script` that points into it. Only modules that touch
-- no Roblox API at require time can be loaded this way; that is the rule for
-- everything under src/shared/Combat and src/shared/Bosses.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local ROOT = "src/shared"

type Node = { [string]: any }

local function newNode(name: string, parent: Node?, path: string?): Node
	local children: { [string]: Node } = {}
	local node: Node = {}
	local data = { Name = name, Parent = parent, _path = path, _children = children, _loaded = false, _value = nil }
	local methods = {}
	function methods.FindFirstChild(_, childName: string)
		return children[childName]
	end
	function methods.WaitForChild(_, childName: string)
		local child = children[childName]
		assert(child, ("%s has no child %s"):format(name, childName))
		return child
	end
	function methods.IsA(_, className: string)
		return className == (if path then "ModuleScript" else "Folder")
	end
	function methods.GetFullName()
		return (if parent then parent:GetFullName() .. "." else "") .. name
	end
	setmetatable(node, {
		__index = function(_, key)
			if data[key] ~= nil then
				return data[key]
			end
			if methods[key] then
				return methods[key]
			end
			local child = children[key]
			if child == nil then
				error(("%s has no child '%s'"):format(name, tostring(key)), 2)
			end
			return child
		end,
		__newindex = function(_, key, value)
			data[key] = value
		end,
	})
	return node
end

local function build(dir: string, node: Node)
	for _, entry in fs.readDir(dir) do
		local full = dir .. "/" .. entry
		if fs.isDir(full) then
			local child = newNode(entry, node, nil)
			node._children[entry] = child
			build(full, child)
		elseif entry:match("%.luau$") then
			local moduleName = entry:gsub("%.luau$", "")
			node._children[moduleName] = newNode(moduleName, node, full)
		end
	end
end

local shared = newNode("Shared", nil, nil)
build(ROOT, shared)

local function requireNode(node: Node): any
	assert(type(node) == "table" and node._path, "require: not a module: " .. tostring(node))
	if node._loaded then
		return node._value
	end
	local source = fs.readFile(node._path)
	local chunk = luau.load(source, {
		debugName = node._path,
		environment = { script = node, require = requireNode },
	})
	node._value = chunk()
	node._loaded = true
	return node._value
end

-- load("Combat/MashMeter") -> the module's return value
local function load(path: string): any
	local node = shared
	for part in path:gmatch("[^/]+") do
		node = node:WaitForChild(part)
	end
	return requireNode(node)
end

-- Tiny assertion kit ----------------------------------------------------------
local passed, failed = 0, 0
local failures: { string } = {}
local current = ""

local T = {}

function T.test(name: string, fn: () -> ())
	current = name
	local ok, err = xpcall(fn, function(message)
		return debug.traceback(tostring(message), 2)
	end)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(failures, ("FAIL  %s\n      %s"):format(name, tostring(err):gsub("\n", "\n      ")))
	end
end

function T.ok(value: any, message: string?)
	if not value then
		error(message or "expected a truthy value", 2)
	end
end

function T.eq(actual: any, expected: any, message: string?)
	if actual ~= expected then
		error(("%sexpected %s, got %s"):format(if message then message .. ": " else "", tostring(expected), tostring(actual)), 2)
	end
end

function T.near(actual: number, expected: number, epsilon: number?, message: string?)
	local eps = epsilon or 1e-6
	if math.abs(actual - expected) > eps then
		error(("%sexpected %s +- %s, got %s"):format(if message then message .. ": " else "", tostring(expected), tostring(eps), tostring(actual)), 2)
	end
end

function T.empty(list: { any }, message: string?)
	if #list > 0 then
		local parts = {}
		for _, item in list do
			table.insert(parts, tostring(item))
		end
		error((message or "expected an empty list") .. ": " .. table.concat(parts, "; "), 2)
	end
end

-- Specs -----------------------------------------------------------------------
local specs = {}
for _, entry in fs.readDir("tests/specs") do
	if entry:match("%.spec%.luau$") then
		table.insert(specs, entry)
	end
end
table.sort(specs)

for _, entry in specs do
	local before = failed
	local source = fs.readFile("tests/specs/" .. entry)
	local chunk = luau.load(source, { debugName = "tests/specs/" .. entry })
	local spec = chunk()
	local ok, err = pcall(spec, T, load)
	if not ok then
		failed += 1
		table.insert(failures, ("FAIL  %s (spec crashed after '%s')\n      %s"):format(entry, current, tostring(err)))
	end
	print(("%s %s"):format(if failed == before then "ok  " else "FAIL", entry))
end

print("")
for _, failure in failures do
	print(failure)
end
print(("%d passed, %d failed"):format(passed, failed))
process.exit(if failed > 0 then 1 else 0)
