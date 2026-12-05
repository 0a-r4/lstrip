--!strict
-- tests/runner_test.luau
-- Verification tests for src/runner.luau

local fs = require("@std/fs")
local path = require("@std/path")

local config = require("../src/config")
local runner = require("../src/runner")

local TMP_ROOT = "tests/.tmp_runner_test"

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

local function cleanupTmp()
	if fs.exists(TMP_ROOT) then
		fs.removeDirectory(TMP_ROOT, { recursive = true })
	end
end

local function writeFixtureFile(relPath: string, content: string)
	local fullPath = path.format(path.join(TMP_ROOT, relPath))
	local parent = path.dirname(fullPath)
	if parent ~= "" and not fs.exists(parent) then
		fs.createDirectory(parent, { makeParents = true })
	end
	fs.writeStringToFile(fullPath, content)
end

local function buildFixtureConfig(srcSubdir: string, outSubdir: string): config.Config
	local srcDir = (string.gsub(path.format(path.join(TMP_ROOT, srcSubdir)), "\\", "/"))
	local outDir = (string.gsub(path.format(path.join(TMP_ROOT, outSubdir)), "\\", "/"))

	return config.parseConfigString([=[
src_dir = "]=] .. srcDir .. [=["
out_dir = "]=] .. outDir .. [=["
clean_out_dir = true
empty_lines = "remove"

include = [
    "App/**",
]

exclude = [
    "Packages/**",
    "**/*.spec.luau",
]

[rules]
remove_single_line = true
remove_block = true
remove_leveled_block = true
remove_directives = false
keep_contains = ["---"]

[[overrides]]
path = "App/Client/**"
remove_contains = ["---"]
]=])
end

local function setupFixtures()
	cleanupTmp()

	-- 1. Excluded files (must be ignored)
	writeFixtureFile("src/Packages/Lib.luau", "-- package comment\nreturn {}\n")
	writeFixtureFile("src/App/Auth.spec.luau", "-- spec comment\nreturn function() end\n")

	-- 2. Files to copy as-is (non-luau .json and .luau outside include)
	writeFixtureFile("src/App/Data/settings.json", '{\n  "name": "lstrip",\n  "note": "// keep"\n}\n')
	writeFixtureFile("src/Scripts/Helper.luau", "-- should stay intact\nlocal h = 1\nreturn h\n")

	-- 3. Files to process (include + overrides)
	writeFixtureFile(
		"src/App/Main.luau",
		table.concat({
			"--!strict",
			"--- Public API doc",
			"-- internal comment",
			"local Main = {}",
			"return Main",
			"",
		}, "\n")
	)

	writeFixtureFile(
		"src/App/Client/View.luau",
		table.concat({
			"--!strict",
			"--- Client doc should be stripped by override",
			"-- client regular comment",
			"local View = {}",
			"return View",
			"",
		}, "\n")
	)
end

local okAll, runErr = pcall(function()
	test("1-3. Pipeline ignores excluded, copies non-included/.json, and processes include + overrides", function()
		setupFixtures()
		local cfg = buildFixtureConfig("src", "dist")

		-- Pre-populate stale file in out_dir to verify clean_out_dir = true
		writeFixtureFile("dist/stale.luau", "-- old file\n")

		local stats = runner.run(cfg, { dryRun = false })

		assertEq(stats.ignoredFiles, 2, "ignoredFiles")
		assertEq(stats.copiedFiles, 2, "copiedFiles")
		assertEq(stats.processedFiles, 2, "processedFiles")
		assertEq(stats.strippedComments, 3, "strippedComments")
		assertArrayEq(stats.modifiedFiles, { "App/Client/View.luau", "App/Main.luau" }, "modifiedFiles")

		-- Verify stale file removed
		assertEq(fs.exists(path.format(path.join(TMP_ROOT, "dist/stale.luau"))), false, "stale file cleaned")

		-- 1. Excluded files must not exist in out_dir
		assertEq(fs.exists(path.format(path.join(TMP_ROOT, "dist/Packages/Lib.luau"))), false, "excluded Packages/Lib.luau")
		assertEq(fs.exists(path.format(path.join(TMP_ROOT, "dist/App/Auth.spec.luau"))), false, "excluded Auth.spec.luau")

		-- 2. Copied files must match original content byte-for-byte
		local jsonOut = fs.readFileToString(path.format(path.join(TMP_ROOT, "dist/App/Data/settings.json")))
		assertEq(jsonOut, '{\n  "name": "lstrip",\n  "note": "// keep"\n}\n', "json copied as-is")

		local helperOut = fs.readFileToString(path.format(path.join(TMP_ROOT, "dist/Scripts/Helper.luau")))
		assertEq(helperOut, "-- should stay intact\nlocal h = 1\nreturn h\n", "non-included luau copied as-is")

		-- 3. Processed files: App/Main.luau keeps doc comment, App/Client/View.luau strips doc comment via override
		local mainOut = fs.readFileToString(path.format(path.join(TMP_ROOT, "dist/App/Main.luau")))
		assertEq(
			mainOut,
			table.concat({
				"--!strict",
				"--- Public API doc",
				"local Main = {}",
				"return Main",
				"",
			}, "\n"),
			"App/Main.luau processed"
		)

		local viewOut = fs.readFileToString(path.format(path.join(TMP_ROOT, "dist/App/Client/View.luau")))
		assertEq(
			viewOut,
			table.concat({
				"--!strict",
				"local View = {}",
				"return View",
				"",
			}, "\n"),
			"App/Client/View.luau processed with override"
		)
	end)

	test("4a. dryRun = true writes nothing to out_dir and reports accurate stats", function()
		setupFixtures()
		local cfg = buildFixtureConfig("src", "dist_dry")

		local stats = runner.run(cfg, { dryRun = true })

		assertEq(fs.exists(path.format(path.join(TMP_ROOT, "dist_dry"))), false, "out_dir not created in dryRun")
		assertEq(stats.ignoredFiles, 2, "dryRun ignoredFiles")
		assertEq(stats.copiedFiles, 2, "dryRun copiedFiles")
		assertEq(stats.processedFiles, 2, "dryRun processedFiles")
		assertEq(stats.strippedComments, 3, "dryRun strippedComments")
		assertArrayEq(stats.modifiedFiles, { "App/Client/View.luau", "App/Main.luau" }, "dryRun modifiedFiles")
	end)

	test("5. src_dir == out_dir overwrites in place without deleting directory even when clean_out_dir = true", function()
		setupFixtures()
		local cfg = buildFixtureConfig("src", "src")
		assertEq(cfg.clean_out_dir, true, "clean_out_dir is true")

		local stats = runner.run(cfg, { dryRun = false })

		assertEq(stats.ignoredFiles, 2, "ignoredFiles")
		assertEq(stats.copiedFiles, 2, "copiedFiles")
		assertEq(stats.processedFiles, 2, "processedFiles")
		assertEq(stats.strippedComments, 3, "strippedComments")
		assertArrayEq(stats.modifiedFiles, { "App/Client/View.luau", "App/Main.luau" }, "modifiedFiles")

		-- Ignored files remain intact in place
		assertEq(
			fs.readFileToString(path.format(path.join(TMP_ROOT, "src/Packages/Lib.luau"))),
			"-- package comment\nreturn {}\n",
			"ignored Packages/Lib.luau preserved"
		)
		assertEq(
			fs.readFileToString(path.format(path.join(TMP_ROOT, "src/App/Auth.spec.luau"))),
			"-- spec comment\nreturn function() end\n",
			"ignored Auth.spec.luau preserved"
		)

		-- Copied files remain intact in place
		assertEq(
			fs.readFileToString(path.format(path.join(TMP_ROOT, "src/App/Data/settings.json"))),
			'{\n  "name": "lstrip",\n  "note": "// keep"\n}\n',
			"json preserved in place"
		)
		assertEq(
			fs.readFileToString(path.format(path.join(TMP_ROOT, "src/Scripts/Helper.luau"))),
			"-- should stay intact\nlocal h = 1\nreturn h\n",
			"non-included luau preserved in place"
		)

		-- Processed files are overwritten in place with stripped comments
		assertEq(
			fs.readFileToString(path.format(path.join(TMP_ROOT, "src/App/Main.luau"))),
			table.concat({
				"--!strict",
				"--- Public API doc",
				"local Main = {}",
				"return Main",
				"",
			}, "\n"),
			"App/Main.luau overwritten in place"
		)
		assertEq(
			fs.readFileToString(path.format(path.join(TMP_ROOT, "src/App/Client/View.luau"))),
			table.concat({
				"--!strict",
				"local View = {}",
				"return View",
				"",
			}, "\n"),
			"App/Client/View.luau overwritten in place"
		)
	end)

	test("6. src_dir == out_dir with different path syntax (./ and trailing /) overwrites in place", function()
		setupFixtures()
		local cfg = buildFixtureConfig("src", "./src/")

		local stats = runner.run(cfg, { dryRun = false })
		assertEq(stats.processedFiles, 2, "processedFiles")
		assertEq(fs.exists(path.format(path.join(TMP_ROOT, "src/App/Main.luau"))), true, "Main.luau still exists")
		assertEq(
			fs.readFileToString(path.format(path.join(TMP_ROOT, "src/App/Main.luau"))),
			table.concat({
				"--!strict",
				"--- Public API doc",
				"local Main = {}",
				"return Main",
				"",
			}, "\n"),
			"App/Main.luau overwritten in place"
		)
	end)

	test("7. out_dir as ancestor of src_dir is blocked from building", function()
		setupFixtures()
		local cfg = buildFixtureConfig("src", ".")

		local ok, err = pcall(runner.run, cfg, { dryRun = false })
		assertEq(ok, false, "should fail when src_dir is inside out_dir")
		assertEq(string.find(tostring(err), "cannot be inside", 1, true) ~= nil, true, "error message mentions nesting")
		assertEq(fs.exists(path.format(path.join(TMP_ROOT, "src/App/Main.luau"))), true, "src_dir not deleted")
	end)

	test("8. out_dir inside src_dir is blocked from building", function()
		setupFixtures()
		local cfg = buildFixtureConfig("src", "src/dist")

		local ok, err = pcall(runner.run, cfg, { dryRun = false })
		assertEq(ok, false, "should fail when out_dir is inside src_dir")
		assertEq(string.find(tostring(err), "cannot be inside", 1, true) ~= nil, true, "error message mentions nesting")
		assertEq(fs.exists(path.format(path.join(TMP_ROOT, "src/dist"))), false, "nested out_dir not created")
	end)
end)

cleanupTmp()

if not okAll then
	error(runErr)
end

print(`\nResults: {passed} passed, {failed} failed`)
if failed > 0 then
	error("Some tests failed")
end

