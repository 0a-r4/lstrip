--!strict
-- tests/config_test.luau
-- Verification tests for src/config.luau and src/toml.luau

local fs = require("@std/fs")

local config = require("../src/config")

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
		error(
			`{label or "Assertion failed"}:\n  expected: {string.format("%q", tostring(expected))}\n  actual:   {string.format("%q", tostring(actual))}`
		)
	end
end

local function assertArrayEq(actual: { string }, expected: { string }, label: string?)
	assertEq(#actual, #expected, `{label or "array"} length`)
	for i = 1, #expected do
		assertEq(actual[i], expected[i], `{label or "array"}[{i}]`)
	end
end

local function assertThrows(fn: () -> (), label: string?)
	local ok = pcall(fn)
	if ok then
		error(`{label or "Expected error"}: function succeeded unexpectedly`)
	end
end

-- 1. getDefaultTemplate & loadConfig via @std/fs
test("1. getDefaultTemplate() produces valid TOML loadable via loadConfig()", function()
	local tmpl = config.getDefaultTemplate()
	local tmpPath = "tests/.tmp_lstrip_test.toml"
	fs.writeStringToFile(tmpPath, tmpl)

	local ok, resultOrErr = pcall(function()
		local cfg = config.loadConfig(tmpPath)
		assertEq(cfg.src_dir, "src", "src_dir")
		assertEq(cfg.out_dir, "dist", "out_dir")
		assertEq(cfg.clean_out_dir, true, "clean_out_dir")
		assertEq(cfg.empty_lines, "collapse", "empty_lines")
		assertArrayEq(cfg.include, { "**" }, "include")
		assertArrayEq(cfg.exclude, { "Packages/**", "DevPackages/**", "**/*.spec.luau" }, "exclude")
		assertEq(cfg.rules.remove_single_line, true, "rules.remove_single_line")
		assertEq(cfg.rules.remove_block, true, "rules.remove_block")
		assertEq(cfg.rules.remove_leveled_block, true, "rules.remove_leveled_block")
		assertEq(cfg.rules.remove_directives, false, "rules.remove_directives")
		assertArrayEq(cfg.rules.remove_contains, { "TODO", "FIXME", "DEBUG", "TEMP" }, "rules.remove_contains")
		assertArrayEq(
			cfg.rules.keep_contains,
			{
				"---",
				"selene:",
				"stylua:",
				"Copyright",
				"License",
				"SPDX-",
				"KEEP",
			},
			"rules.keep_contains"
		)
		assertEq(#cfg.overrides, 0, "default template overrides count")
	end)

	if fs.exists(tmpPath) then
		fs.remove(tmpPath)
	end

	if not ok then
		error(resultOrErr)
	end

	assertThrows(function()
		config.loadConfig("tests/.nonexistent_lstrip.toml")
	end, "missing config file")
end)

-- 2. Missing keys fallback to spec defaults & empty_lines validation
test("2. Missing keys in TOML fall back to specification defaults", function()
	local emptyCfg = config.parseConfigString("")
	assertEq(emptyCfg.src_dir, "src", "default src_dir")
	assertEq(emptyCfg.out_dir, "dist", "default out_dir")
	assertEq(emptyCfg.clean_out_dir, true, "default clean_out_dir")
	assertEq(emptyCfg.empty_lines, "collapse", "default empty_lines")
	assertArrayEq(emptyCfg.include, { "**" }, "default include")
	assertArrayEq(emptyCfg.exclude, {}, "default exclude")
	assertEq(emptyCfg.rules.remove_single_line, true, "default remove_single_line")
	assertEq(emptyCfg.rules.remove_block, true, "default remove_block")
	assertEq(emptyCfg.rules.remove_leveled_block, true, "default remove_leveled_block")
	assertEq(emptyCfg.rules.remove_directives, false, "default remove_directives")
	assertArrayEq(emptyCfg.rules.remove_contains, {}, "default remove_contains")
	assertArrayEq(emptyCfg.rules.keep_contains, {}, "default keep_contains")
	assertEq(#emptyCfg.overrides, 0, "default overrides")

	local partialCfg = config.parseConfigString([[
out_dir = "build"
empty_lines = "remove"

[rules]
remove_single_line = false
keep_contains = ["KEEP"]
]])
	assertEq(partialCfg.src_dir, "src", "partial src_dir fallback")
	assertEq(partialCfg.out_dir, "build", "partial out_dir")
	assertEq(partialCfg.empty_lines, "remove", "partial empty_lines")
	assertEq(partialCfg.rules.remove_single_line, false, "partial remove_single_line")
	assertEq(partialCfg.rules.remove_block, true, "partial remove_block fallback")
	assertArrayEq(partialCfg.rules.keep_contains, { "KEEP" }, "partial keep_contains")
	assertArrayEq(partialCfg.rules.remove_contains, {}, "partial remove_contains fallback")

	assertThrows(function()
		config.parseConfigString('empty_lines = "invalid"')
	end, "invalid root empty_lines")

	assertThrows(function()
		config.parseConfigString([=[
[[overrides]]
path = "src/**"
empty_lines = "bad_mode"
]=])
	end, "invalid override empty_lines")
end)

-- 3. Glob matching boundary cases
test("3. matchGlob() handles *, **, ?, and path separator normalization", function()
	-- * matches within a single directory only
	assertEq(config.matchGlob("src/init.luau", "src/*.luau"), true, "src/*.luau matches direct child")
	assertEq(config.matchGlob("src/sub/init.luau", "src/*.luau"), false, "src/*.luau does not match nested")

	-- ** matches zero or more directories
	assertEq(config.matchGlob("src/init.luau", "src/**/*.luau"), true, "src/**/*.luau matches 0 nested dirs")
	assertEq(config.matchGlob("src/sub/init.luau", "src/**/*.luau"), true, "src/**/*.luau matches 1 nested dir")
	assertEq(config.matchGlob("src/a/b/c.luau", "src/**/*.luau"), true, "src/**/*.luau matches deep nested dirs")
	assertEq(config.matchGlob("other/init.luau", "src/**/*.luau"), false, "src/**/*.luau does not match other root")

	-- **/*.spec.luau
	assertEq(config.matchGlob("foo.spec.luau", "**/*.spec.luau"), true, "**/*.spec.luau matches root file")
	assertEq(config.matchGlob("src/foo.spec.luau", "**/*.spec.luau"), true, "**/*.spec.luau matches nested file")
	assertEq(config.matchGlob("src/a/b/foo.spec.luau", "**/*.spec.luau"), true, "**/*.spec.luau matches deep file")
	assertEq(config.matchGlob("src/foo.luau", "**/*.spec.luau"), false, "**/*.spec.luau rejects non-spec")

	-- Prefix boundary & **
	assertEq(config.matchGlob("Packages/Roact/init.luau", "Packages/**"), true, "Packages/** matches inside")
	assertEq(config.matchGlob("PackagesExtra/init.luau", "Packages/**"), false, "Packages/** rejects sibling prefix")

	-- ? single-character wildcard
	assertEq(config.matchGlob("src/a.luau", "src/?.luau"), true, "? matches 1 char")
	assertEq(config.matchGlob("src/ab.luau", "src/?.luau"), false, "? rejects 2 chars")
	assertEq(config.matchGlob("src/a/b.luau", "src/?.luau"), false, "? does not cross /")

	-- Windows backslash and ./ normalization
	assertEq(config.matchGlob("src\\Client\\UI.luau", "src/Client/**"), true, "backslash path matches forward pattern")
	assertEq(config.matchGlob("./src/init.luau", "src/*.luau"), true, "./ prefix normalized")
end)

-- 4. [[overrides]] single/array path matching and sequential merge priority
test("4. [[overrides]] supports single/array path and sequential merge priority", function()
	local cfg = config.parseConfigString([=[
empty_lines = "collapse"

[rules]
remove_single_line = false
remove_block = true
remove_leveled_block = true
keep_contains = ["KEEP", "NOTE"]

[[overrides]]
path = "src/Client/**"
remove_leveled_block = false
empty_lines = "remove"

[[overrides]]
path = [
    "src/Client/Special.luau",
    "src/Shared/Internal/**",
]
remove_single_line = true
keep_contains = []
]=])

	-- Client general file: matches override 1 only
	local clientAction = config.resolveFileAction(cfg, "src/Client/App.luau")
	assertEq(clientAction.action, "process", "client action")
	if clientAction.action == "process" then
		assertEq(clientAction.rules.remove_single_line, false, "client inherits remove_single_line")
		assertEq(clientAction.rules.remove_block, true, "client inherits remove_block")
		assertEq(clientAction.rules.remove_leveled_block, false, "client override 1 remove_leveled_block")
		assertEq(clientAction.empty_lines, "remove", "client override 1 empty_lines")
		assertArrayEq(clientAction.rules.keep_contains, { "KEEP", "NOTE" }, "client inherits keep_contains")
	end

	-- Client/Special.luau: matches override 1 THEN override 2 sequentially
	local specialAction = config.resolveFileAction(cfg, "src/Client/Special.luau")
	assertEq(specialAction.action, "process", "special action")
	if specialAction.action == "process" then
		assertEq(specialAction.rules.remove_leveled_block, false, "special keeps override 1 remove_leveled_block")
		assertEq(specialAction.empty_lines, "remove", "special keeps override 1 empty_lines")
		assertEq(specialAction.rules.remove_single_line, true, "special gets override 2 remove_single_line")
		assertArrayEq(specialAction.rules.keep_contains, {}, "special gets override 2 empty keep_contains")
	end

	-- Shared/Internal file: matches override 2 only
	local internalAction = config.resolveFileAction(cfg, "src/Shared/Internal/Util.lua")
	assertEq(internalAction.action, "process", "internal action")
	if internalAction.action == "process" then
		assertEq(internalAction.rules.remove_leveled_block, true, "internal inherits base remove_leveled_block")
		assertEq(internalAction.rules.remove_single_line, true, "internal gets override 2 remove_single_line")
		assertArrayEq(internalAction.rules.keep_contains, {}, "internal gets override 2 empty keep_contains")
	end

	-- Verify base config was not mutated
	assertArrayEq(cfg.rules.keep_contains, { "KEEP", "NOTE" }, "base config rules not mutated")
end)

-- 5. exclude -> copy -> process evaluation flow
test("5. resolveFileAction() follows exclude -> copy -> process priority", function()
	local cfg = config.parseConfigString([[
include = ["src/**"]
exclude = ["src/Vendor/**", "**/*.spec.luau"]

[rules]
remove_single_line = true
]])

	-- Excluded even though inside include and .luau
	local excludedVendor = config.resolveFileAction(cfg, "src/Vendor/Lib.luau")
	assertEq(excludedVendor.action, "ignore", "excluded vendor -> ignore")

	local excludedSpec = config.resolveFileAction(cfg, "src/Server/Auth.spec.luau")
	assertEq(excludedSpec.action, "ignore", "excluded spec -> ignore")

	-- Non-Luau asset inside include -> copy
	local assetCopy = config.resolveFileAction(cfg, "src/Assets/logo.png")
	assertEq(assetCopy.action, "copy", "non-luau asset -> copy")

	-- Luau file outside include (and not excluded) -> copy
	local outsideInclude = config.resolveFileAction(cfg, "scripts/build.luau")
	assertEq(outsideInclude.action, "copy", "luau outside include -> copy")

	-- Luau / Lua file inside include and not excluded -> process
	local processLuau = config.resolveFileAction(cfg, "src/Main.luau")
	assertEq(processLuau.action, "process", "src/Main.luau -> process")

	local processLua = config.resolveFileAction(cfg, "src/Legacy.lua")
	assertEq(processLua.action, "process", "src/Legacy.lua -> process")
end)

print(`\nResults: {passed} passed, {failed} failed`)
if failed > 0 then
	error("Some tests failed")
end
