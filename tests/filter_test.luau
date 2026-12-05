--!strict
-- tests/filter_test.luau
-- Verification tests for src/filter.luau

local filter = require("../src/filter")

type Rules = filter.Rules

local function defaultRules(overrides: { [string]: any }?): Rules
	local rules: Rules = {
		remove_single_line = true,
		remove_block = true,
		remove_leveled_block = true,
		remove_directives = false,
		remove_contains = {},
		keep_contains = {},
	}
	if overrides then
		for k, v in overrides do
			(rules :: any)[k] = v
		end
	end
	return rules
end

local passed = 0
local failed = 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print(`[PASS] {name}`)
	else
		failed += 1
		print(`[FAIL] {name}: {err}`)
	end
end

local function assertEq(actual: any, expected: any, label: string?)
	if actual ~= expected then
		error(`{label or "Assertion failed"}:\n  expected: {string.format("%q", tostring(expected))}\n  actual:   {string.format("%q", tostring(actual))}`)
	end
end

-- 1. keep_contains preserves license headers and directives
test("1. keep_contains preserves license headers and --! directives", function()
	local src = table.concat({
		"-- Copyright (c) 2026 Example Corp",
		"-- SPDX-License-Identifier: MIT",
		"--!strict",
		"--!native",
		"-- regular top comment",
		"local x = 1 -- inline regular comment",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			keep_contains = { "Copyright", "SPDX-", "--!" },
		}),
		"remove"
	)
	local expected = table.concat({
		"-- Copyright (c) 2026 Example Corp",
		"-- SPDX-License-Identifier: MIT",
		"--!strict",
		"--!native",
		"local x = 1",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 2, "removed_count")
end)

-- 2. remove_contains takes priority over keep_contains
test("2. remove_contains takes priority over keep_contains", function()
	local src = table.concat({
		"--- Calculates the sum of two numbers.",
		"--- TODO: handle overflow",
		"local function add(a: number, b: number): number",
		"\t-- internal comment",
		"\treturn a + b",
		"end",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			remove_contains = { "TODO" },
			keep_contains = { "---" },
		}),
		"remove"
	)

	local expected = table.concat({
		"--- Calculates the sum of two numbers.",
		"local function add(a: number, b: number): number",
		"\treturn a + b",
		"end",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 2, "removed_count")
end)


-- 3. String literals and interpolated strings safety
test("3. Safely handles string literals and interpolated strings", function()
	local src = table.concat({
		'local url = "http://a.com -- test"',
		"local msg = `val: {x --[[주석]]}`",
		"local raw = `not a -- comment {y -- inline\n}`",
		"",
	}, "\n")

	local res = filter.filter(src, defaultRules(), "keep")
	local expected = table.concat({
		'local url = "http://a.com -- test"',
		"local msg = `val: {x}`",
		"local raw = `not a -- comment {y\n}`",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 2, "removed_count")
end)

-- 4. No trailing whitespace after removing inline comments
test("4. Removes trailing horizontal whitespace before inline comments", function()
	local src = table.concat({
		"local a = 1   -- inline comment",
		"local b = 2\t\t--[[ block inline ]]",
		"local c = 3 --!strict",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			keep_contains = { "--!" },
		}),
		"keep"
	)
	local expected = table.concat({
		"local a = 1",
		"local b = 2",
		"local c = 3 --!strict",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 2, "removed_count")
end)

-- 5. empty_lines modes: keep, remove, collapse
test("5a. empty_lines = 'keep' preserves blank lines and leaves no space-only lines", function()
	local src = table.concat({
		"local a = 1",
		"    -- standalone comment",
		"",
		"",
		"local b = 2",
		"",
	}, "\n")

	local res = filter.filter(src, defaultRules(), "keep")
	local expected = table.concat({
		"local a = 1",
		"",
		"",
		"",
		"local b = 2",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 1, "removed_count")
end)

test("5b. empty_lines = 'remove' strips all empty lines including newly created ones", function()
	local src = table.concat({
		"local a = 1",
		"    -- standalone comment",
		"",
		"",
		"local b = 2",
		"",
	}, "\n")

	local res = filter.filter(src, defaultRules(), "remove")
	local expected = table.concat({
		"local a = 1",
		"local b = 2",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 1, "removed_count")
end)

test("5c. empty_lines = 'collapse' collapses consecutive empty lines to at most 1", function()
	local src = table.concat({
		"local a = 1",
		"    -- standalone comment",
		"",
		"",
		"local b = 2",
		"",
	}, "\n")

	local res = filter.filter(src, defaultRules(), "collapse")
	local expected = table.concat({
		"local a = 1",
		"",
		"local b = 2",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 1, "removed_count")
end)

-- 6. Plain substring matching safety (special characters like ???, ---, [=[, %d+)
test("6. Plain substring matching handles special characters safely", function()
	local src = table.concat({
		"-- selene: allow(unused_variable)",
		"-- stylua: ignore",
		"local unused = 1 -- KEEP_ME",
		"-- ??? unknown behavior",
		"-- DEBUG: 12345",
		"return unused",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			remove_contains = { "???", "DEBUG:" },
			keep_contains = { "selene:", "stylua:", "KEEP_ME" },
		}),
		"remove"
	)

	local expected = table.concat({
		"-- selene: allow(unused_variable)",
		"-- stylua: ignore",
		"local unused = 1 -- KEEP_ME",
		"return unused",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 2, "removed_count")
end)

-- 7. Independent control of remove_block (--[[ ... ]]) vs remove_leveled_block (--[=[ ... ]=])
test("7a. remove_block = false keeps --[[ ... ]] while remove_leveled_block = true strips --[=[ ... ]=]", function()
	local src = table.concat({
		"-- single line",
		"--[[ normal block",
		"comment ]]",
		"--[=[ leveled block 1 ]=]",
		"--[==[ leveled block 2 ]==]",
		"local x = 1",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			remove_single_line = true,
			remove_block = false,
			remove_leveled_block = true,
		}),
		"remove"
	)

	local expected = table.concat({
		"--[[ normal block",
		"comment ]]",
		"local x = 1",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 3, "removed_count")
end)

test("7b. remove_block = true strips --[[ ... ]] while remove_leveled_block = false keeps --[=[ ... ]=]", function()
	local src = table.concat({
		"-- single line",
		"--[[ normal block",
		"comment ]]",
		"--[=[ leveled block 1 ]=]",
		"--[==[ leveled block 2 ]==]",
		"local x = 1",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			remove_single_line = true,
			remove_block = true,
			remove_leveled_block = false,
		}),
		"remove"
	)

	local expected = table.concat({
		"--[=[ leveled block 1 ]=]",
		"--[==[ leveled block 2 ]==]",
		"local x = 1",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 2, "removed_count")
end)

test("7c. remove_single_line = false keeps single-line comments while stripping both block types", function()
	local src = table.concat({
		"-- keep single",
		"--[[ remove block ]]",
		"--[=[ remove leveled ]=]",
		"local x = 1",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			remove_single_line = false,
			remove_block = true,
			remove_leveled_block = true,
		}),
		"remove"
	)

	local expected = table.concat({
		"-- keep single",
		"local x = 1",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 2, "removed_count")
end)

-- 8. remove_directives control and keep_contains override
test("8a. remove_directives = false keeps all --! Luau directives", function()
	local src = table.concat({
		"--!strict",
		"--!nonstrict",
		"--!nocheck",
		"--!native",
		"--!nolint",
		"--!optimize 2",
		"-- regular comment",
		"local x = 1",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			remove_directives = false,
			remove_single_line = true,
		}),
		"remove"
	)

	local expected = table.concat({
		"--!strict",
		"--!nonstrict",
		"--!nocheck",
		"--!native",
		"--!nolint",
		"--!optimize 2",
		"local x = 1",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 1, "removed_count")
end)

test("8b. remove_directives = true strips all --! Luau directives", function()
	local src = table.concat({
		"--!strict",
		"--!native",
		"--!optimize 2",
		"local x = 1",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			remove_directives = true,
		}),
		"remove"
	)

	local expected = table.concat({
		"local x = 1",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 3, "removed_count")
end)

test("8c. remove_directives = true with keep_contains = {'--!strict'} keeps only --!strict", function()
	local src = table.concat({
		"--!strict",
		"--!native",
		"--!optimize 1",
		"-- regular comment",
		"local x = 1",
		"",
	}, "\n")

	local res = filter.filter(
		src,
		defaultRules({
			remove_directives = true,
			keep_contains = { "--!strict" },
		}),
		"remove"
	)

	local expected = table.concat({
		"--!strict",
		"local x = 1",
		"",
	}, "\n")

	assertEq(res.code, expected, "code")
	assertEq(res.removed_count, 3, "removed_count")
end)

print(`\nResults: {passed} passed, {failed} failed`)
if failed > 0 then
	error("Some tests failed")
end
