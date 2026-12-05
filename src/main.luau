--!strict
-- src/main.luau
-- CLI entry point for lstrip (Luau Strip)

local fs = require("@std/fs")
local process = require("@std/process")

local config = require("./config")
local runner = require("./runner")

local VERSION = "0.1.0"
local DEFAULT_CONFIG_PATH = "lstrip.toml"

local function printUsage()
	print(`lstrip v{VERSION} - Luau comment & trivia stripper`)
	print("")
	print("Usage:")
	print("  lstrip <command> [options]")
	print("")
	print("Commands:")
	print("  init                  Create a default lstrip.toml in the current directory")
	print("  build [options]       Strip comments according to lstrip.toml")
	print("")
	print("Build Options:")
	print("  -c, --config <path>   Specify config file path (default: lstrip.toml)")
	print("  --dry-run             Preview summary without writing files to out_dir")
	print("  --check               Check for strippable comments without writing (exit 1 if found)")
	print("")
	print("General Options:")
	print("  -h, --help            Show this help message")
	print("  -v, --version         Show version information")
end

local function formatErrorMessage(err: any): string
	local msg = tostring(err)
	local stripped = string.match(msg, "^.-:%d+:%s*(.+)$")
	if stripped then
		return stripped
	end
	return msg
end

local function printError(msg: string)
	print(`[lstrip error] {msg}`)
end

local function getCliArgs(): { string }
	local rawArgs: { string } = (process :: any).args or {}
	local cliArgs: { string } = {}
	-- In Lute, args[1] is the script path (when run via `lute run`) or executable path (when compiled).
	for i = 2, #rawArgs do
		table.insert(cliArgs, rawArgs[i])
	end
	return cliArgs
end

local function handleInit(): number
	if fs.exists(DEFAULT_CONFIG_PATH) then
		print(`[lstrip warning] '{DEFAULT_CONFIG_PATH}' already exists. Aborting without overwriting.`)
		return 1
	end

	local ok, err = pcall(function()
		fs.writeStringToFile(DEFAULT_CONFIG_PATH, config.getDefaultTemplate())
	end)
	if not ok then
		printError(`Failed to create '{DEFAULT_CONFIG_PATH}': {formatErrorMessage(err)}`)
		return 1
	end

	print(`Created '{DEFAULT_CONFIG_PATH}'.`)
	print("Edit the configuration if needed, then run 'lstrip build'.")
	return 0
end

local function handleBuild(args: { string }): number
	local configPath = DEFAULT_CONFIG_PATH
	local dryRun = false
	local check = false

	local i = 1
	while i <= #args do
		local arg = args[i]
		if arg == "-h" or arg == "--help" then
			printUsage()
			return 0
		elseif arg == "-c" or arg == "--config" then
			local nextArg = args[i + 1]
			if not nextArg or string.sub(nextArg, 1, 1) == "-" then
				printError(`Missing path argument after '{arg}'.`)
				return 1
			end
			configPath = nextArg
			i += 2
		elseif string.sub(arg, 1, 9) == "--config=" then
			local val = string.sub(arg, 10)
			if val == "" then
				printError("Missing path argument in '--config='.")
				return 1
			end
			configPath = val
			i += 1
		elseif arg == "--dry-run" then
			dryRun = true
			i += 1
		elseif arg == "--check" then
			check = true
			i += 1
		else
			printError(`Unknown option for 'build': {arg}`)
			return 1
		end
	end

	if not fs.exists(configPath) then
		if configPath == DEFAULT_CONFIG_PATH then
			printError(`Config file '{configPath}' not found. Run 'lstrip init' first to create one.`)
		else
			printError(`Config file '{configPath}' not found.`)
		end
		return 1
	end

	local loadOk, cfgOrErr = pcall(config.loadConfig, configPath)
	if not loadOk then
		printError(formatErrorMessage(cfgOrErr))
		return 1
	end
	local cfg = cfgOrErr :: config.Config

	local runOk, statsOrErr = pcall(runner.run, cfg, {
		dryRun = dryRun,
		check = check,
	})
	if not runOk then
		printError(formatErrorMessage(statsOrErr))
		return 1
	end
	local stats = statsOrErr :: runner.RunStats

	if check then
		if stats.strippedComments > 0 then
			print(`[lstrip check] Found {stats.strippedComments} strippable comment(s) in {#stats.modifiedFiles} file(s):`)
			for _, filePath in stats.modifiedFiles do
				print(`  - {filePath}`)
			end
			return 1
		end
		print(`[lstrip check] OK ({stats.processedFiles} file(s) checked, 0 strippable comments found).`)
		return 0
	end

	if dryRun then
		print("[lstrip dry-run] Summary (no files written):")
		print(`  Processed files : {stats.processedFiles}`)
		print(`  Copied files    : {stats.copiedFiles}`)
		print(`  Ignored files   : {stats.ignoredFiles}`)
		print(`  Stripped comments: {stats.strippedComments}`)
		return 0
	end

	print(`[lstrip] Build complete -> '{cfg.out_dir}'`)
	print(`  Processed files : {stats.processedFiles}`)
	print(`  Copied files    : {stats.copiedFiles}`)
	print(`  Ignored files   : {stats.ignoredFiles}`)
	print(`  Stripped comments: {stats.strippedComments}`)
	return 0
end

local function main(): number
	local args = getCliArgs()
	if #args == 0 then
		printUsage()
		return 0
	end

	local cmd = args[1]
	if cmd == "-h" or cmd == "--help" or cmd == "help" then
		printUsage()
		return 0
	elseif cmd == "-v" or cmd == "--version" then
		print(`lstrip v{VERSION}`)
		return 0
	elseif cmd == "init" then
		return handleInit()
	elseif cmd == "build" then
		local subArgs: { string } = {}
		for i = 2, #args do
			table.insert(subArgs, args[i])
		end
		return handleBuild(subArgs)
	else
		printError(`Unknown command '{cmd}'. Run 'lstrip --help' for usage.`)
		return 1
	end
end

local exitCode = main()
if exitCode ~= 0 then
	process.exit(exitCode)
end
