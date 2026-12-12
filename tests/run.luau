-- tests/run.luau - lune run tests/run.luau
--
-- Finds every *.spec.luau in tests/, requires it, reports. Each spec requires ./harness itself.

local fs = require("@lune/fs")
local process = require("@lune/process")
local T = require("./harness")

local specs = {}
for _, name in ipairs(fs.readDir("tests")) do
	if name:match("%.spec%.luau$") then
		table.insert(specs, name)
	end
end
table.sort(specs)

if #specs == 0 then
	print("no spec files in tests/ yet")
	process.exit(0)
end

for _, name in ipairs(specs) do
	local ok, err = pcall(function()
		require("./" .. name:gsub("%.luau$", ""))
	end)
	if not ok then
		T.fail += 1
		table.insert(T.failures, name .. ": failed to load\n      " .. tostring(err))
	end
end

if not T.report() then
	process.exit(1)
end
