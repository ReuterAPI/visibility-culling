-- tests/harness.luau - assertions and the tally.

local M = {
	pass = 0,
	fail = 0,
	skipped = 0,
	failures = {},
	pendings = {},
}

function M.test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		M.pass += 1
	else
		M.fail += 1
		table.insert(M.failures, string.format("%s\n      %s", name, tostring(err)))
	end
end

function M.pending(name, why)
	M.skipped += 1
	table.insert(M.pendings, string.format("%s - %s", name, why))
end

function M.eq(actual, expected, what)
	if actual ~= expected then
		error(
			string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)),
			2
		)
	end
end

function M.near(actual, expected, tolerance, what)
	if math.abs(actual - expected) > (tolerance or 1e-6) then
		error(
			string.format(
				"%s: expected %.6f +/- %s, got %.6f",
				what or "value",
				expected,
				tostring(tolerance),
				actual
			),
			2
		)
	end
end

function M.truthy(value, what)
	if not value then
		error(string.format("%s: expected truthy, got %s", what or "value", tostring(value)), 2)
	end
end

function M.falsy(value, what)
	if value then
		error(string.format("%s: expected falsy, got %s", what or "value", tostring(value)), 2)
	end
end

function M.gt(actual, floor, what)
	if not (actual > floor) then
		error(
			string.format("%s: expected > %s, got %s", what or "value", tostring(floor), tostring(actual)),
			2
		)
	end
end

function M.lte(actual, ceiling, what)
	if not (actual <= ceiling) then
		error(
			string.format("%s: expected <= %s, got %s", what or "value", tostring(ceiling), tostring(actual)),
			2
		)
	end
end

function M.contains(list, needle, what)
	for _, v in ipairs(list) do
		if v == needle then
			return
		end
	end
	error(string.format("%s: expected %s in the list", what or "list", tostring(needle)), 2)
end

function M.excludes(list, needle, what)
	for _, v in ipairs(list) do
		if v == needle then
			error(string.format("%s: expected %s NOT in the list", what or "list", tostring(needle)), 2)
		end
	end
end

function M.report()
	print(string.format("\n%d passed, %d failed, %d pending", M.pass, M.fail, M.skipped))
	for _, p in ipairs(M.pendings) do
		print("  PENDING  " .. p)
	end
	for _, f in ipairs(M.failures) do
		print("  FAIL  " .. f)
	end
	return M.fail == 0
end

return M
