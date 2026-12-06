--!strict
-- src/config.luau
-- Configuration loader, glob matcher, and rule merger for lstrip

local fs = require("@std/fs")

local filter = require("./filter")
local toml = require("./toml")

export type EmptyLinesMode = filter.EmptyLinesMode
export type Rules = filter.Rules

export type OverrideRule = {
	path: string | { string },
	empty_lines: EmptyLinesMode?,
	remove_single_line: boolean?,
	remove_block: boolean?,
	remove_leveled_block: boolean?,
	remove_directives: boolean?,
	remove_contains: { string }?,
	keep_contains: { string }?,
}

export type Config = {
	src_dir: string,
	out_dir: string,
	clean_out_dir: boolean,
	empty_lines: EmptyLinesMode,
	include: { string },
	exclude: { string },
	rules: Rules,
	overrides: { OverrideRule },
}

export type FileAction = "ignore" | "copy" | "process"

export type ResolvedFileAction =
	| { action: "ignore" }
	| { action: "copy" }
	| { action: "process", rules: Rules, empty_lines: EmptyLinesMode }

local config = {}

local DEFAULT_TEMPLATE = [===[# This file configures lstrip, a comment stripping CLI for Luau.
# For more information and advanced options, see https://0a-r4.github.io/lstrip/configuration.html

src_dir = "src"
out_dir = "dist"

exclude = [
    "Packages/**",
    "DevPackages/**",
    "**/*.spec.luau",
]

[rules]
remove_single_line = true
remove_block = true
remove_leveled_block = true
remove_directives = false

remove_contains = ["TODO", "FIXME", "DEBUG", "TEMP"]
keep_contains = ["---", "selene:", "stylua:", "Copyright", "License", "SPDX-", "KEEP"]
]===]

function config.getDefaultTemplate(): string
	return DEFAULT_TEMPLATE
end

local function cloneStringArray(arr: { string }): { string }
	local out: { string } = {}
	for i, v in arr do
		out[i] = v
	end
	return out
end

local function cloneRules(r: Rules): Rules
	return {
		remove_single_line = r.remove_single_line,
		remove_block = r.remove_block,
		remove_leveled_block = r.remove_leveled_block,
		remove_directives = r.remove_directives,
		remove_contains = cloneStringArray(r.remove_contains),
		keep_contains = cloneStringArray(r.keep_contains),
	}
end

local function validateEmptyLines(val: any, context: string): EmptyLinesMode
	if val == "keep" or val == "remove" or val == "collapse" then
		return val :: EmptyLinesMode
	end
	error(`Invalid empty_lines value in {context}: expected "keep", "remove", or "collapse", got {tostring(val)}`)
end

local function expectString(val: any, fieldName: string): string
	if type(val) ~= "string" then
		error(`Invalid type for '{fieldName}': expected string, got {type(val)}`)
	end
	return val
end

local function expectBoolean(val: any, fieldName: string): boolean
	if type(val) ~= "boolean" then
		error(`Invalid type for '{fieldName}': expected boolean, got {type(val)}`)
	end
	return val
end

local function expectStringArray(val: any, fieldName: string): { string }
	if type(val) ~= "table" then
		error(`Invalid type for '{fieldName}': expected string array, got {type(val)}`)
	end
	local out: { string } = {}
	for i, item in val :: { any } do
		if type(i) ~= "number" or type(item) ~= "string" then
			error(`Invalid element in '{fieldName}': expected array of strings`)
		end
		table.insert(out, item)
	end
	return out
end

local function parseRulesTable(raw: { [string]: any }?): Rules
	local r: { [string]: any } = raw or {}
	return {
		remove_single_line = if r.remove_single_line ~= nil
			then expectBoolean(r.remove_single_line, "rules.remove_single_line")
			else true,
		remove_block = if r.remove_block ~= nil
			then expectBoolean(r.remove_block, "rules.remove_block")
			else true,
		remove_leveled_block = if r.remove_leveled_block ~= nil
			then expectBoolean(r.remove_leveled_block, "rules.remove_leveled_block")
			else true,
		remove_directives = if r.remove_directives ~= nil
			then expectBoolean(r.remove_directives, "rules.remove_directives")
			else false,
		remove_contains = if r.remove_contains ~= nil
			then expectStringArray(r.remove_contains, "rules.remove_contains")
			else {},
		keep_contains = if r.keep_contains ~= nil
			then expectStringArray(r.keep_contains, "rules.keep_contains")
			else {},
	}
end

local function parseOverrideEntry(raw: any, index: number): OverrideRule
	if type(raw) ~= "table" then
		error(`Invalid overrides[{index}]: expected table`)
	end
	local entry = raw :: { [string]: any }

	local parsedPath: string | { string }
	if type(entry.path) == "string" then
		if entry.path == "" then
			error(`Invalid overrides[{index}].path: cannot be empty`)
		end
		parsedPath = entry.path
	elseif type(entry.path) == "table" then
		local arr = expectStringArray(entry.path, `overrides[{index}].path`)
		if #arr == 0 then
			error(`Invalid overrides[{index}].path: array cannot be empty`)
		end
		parsedPath = arr
	else
		error(`Missing or invalid overrides[{index}].path: expected string or string array`)
	end

	local ov: OverrideRule = {
		path = parsedPath,
	}

	if entry.empty_lines ~= nil then
		ov.empty_lines = validateEmptyLines(entry.empty_lines, `overrides[{index}].empty_lines`)
	end
	if entry.remove_single_line ~= nil then
		ov.remove_single_line = expectBoolean(entry.remove_single_line, `overrides[{index}].remove_single_line`)
	end
	if entry.remove_block ~= nil then
		ov.remove_block = expectBoolean(entry.remove_block, `overrides[{index}].remove_block`)
	end
	if entry.remove_leveled_block ~= nil then
		ov.remove_leveled_block = expectBoolean(entry.remove_leveled_block, `overrides[{index}].remove_leveled_block`)
	end
	if entry.remove_directives ~= nil then
		ov.remove_directives = expectBoolean(entry.remove_directives, `overrides[{index}].remove_directives`)
	end
	if entry.remove_contains ~= nil then
		ov.remove_contains = expectStringArray(entry.remove_contains, `overrides[{index}].remove_contains`)
	end
	if entry.keep_contains ~= nil then
		ov.keep_contains = expectStringArray(entry.keep_contains, `overrides[{index}].keep_contains`)
	end

	return ov
end

function config.parseConfigString(source: string): Config
	local raw = toml.deserialize(source)

	local srcDir = if raw.src_dir ~= nil then expectString(raw.src_dir, "src_dir") else "src"
	local outDir = if raw.out_dir ~= nil then expectString(raw.out_dir, "out_dir") else "dist"
	local cleanOutDir = if raw.clean_out_dir ~= nil
		then expectBoolean(raw.clean_out_dir, "clean_out_dir")
		else true
	local emptyLines = if raw.empty_lines ~= nil
		then validateEmptyLines(raw.empty_lines, "root")
		else ("collapse" :: EmptyLinesMode)
	local includeList = if raw.include ~= nil
		then expectStringArray(raw.include, "include")
		else { "**" }
	local excludeList = if raw.exclude ~= nil
		then expectStringArray(raw.exclude, "exclude")
		else {}

	if raw.rules ~= nil and type(raw.rules) ~= "table" then
		error(`Invalid type for 'rules': expected table, got {type(raw.rules)}`)
	end
	local rules = parseRulesTable(raw.rules :: { [string]: any }?)

	local overrides: { OverrideRule } = {}
	if raw.overrides ~= nil then
		if type(raw.overrides) ~= "table" then
			error(`Invalid type for 'overrides': expected array of tables`)
		end
		for i, entry in raw.overrides :: { any } do
			table.insert(overrides, parseOverrideEntry(entry, i))
		end
	end

	return {
		src_dir = srcDir,
		out_dir = outDir,
		clean_out_dir = cleanOutDir,
		empty_lines = emptyLines,
		include = includeList,
		exclude = excludeList,
		rules = rules,
		overrides = overrides,
	}
end

function config.loadConfig(configPath: string): Config
	if not fs.exists(configPath) then
		error(`Config file not found: {configPath}`)
	end
	local content = fs.readFileToString(configPath)
	return config.parseConfigString(content)
end

local function normalizePath(p: string): string
	local s = string.gsub(p, "\\", "/")
	s = string.gsub(s, "/+", "/")
	while string.sub(s, 1, 2) == "./" do
		s = string.sub(s, 3)
	end
	if #s > 1 and string.sub(s, -1) == "/" then
		s = string.sub(s, 1, -2)
	end
	return s
end

local function splitSegments(p: string): { string }
	if p == "" then
		return {}
	end
	local parts = string.split(p, "/")
	local out: { string } = {}
	for _, seg in parts do
		if seg ~= "" then
			table.insert(out, seg)
		end
	end
	return out
end

local function globSegmentToLuaPattern(seg: string): string
	local buf: { string } = { "^" }
	local i = 1
	local len = #seg
	while i <= len do
		local ch = string.sub(seg, i, i)
		if ch == "*" then
			table.insert(buf, ".*")
		elseif ch == "?" then
			table.insert(buf, ".")
		elseif string.find("^$()%.[]+-", ch, 1, true) ~= nil then
			table.insert(buf, "%" .. ch)
		else
			table.insert(buf, ch)
		end
		i += 1
	end
	table.insert(buf, "$")
	return table.concat(buf)
end

local function matchSegment(fileSeg: string, patSeg: string): boolean
	local luaPat = globSegmentToLuaPattern(patSeg)
	return string.match(fileSeg, luaPat) ~= nil
end

function config.matchGlob(filePath: string, pattern: string): boolean
	local normFile = normalizePath(filePath)
	local normPat = normalizePath(pattern)

	if normPat == "" then
		return normFile == ""
	end
	if normPat == "**" then
		return true
	end

	local fileSegs = splitSegments(normFile)
	local rawPatSegs = splitSegments(normPat)

	-- Collapse consecutive "**" segments
	local patSegs: { string } = {}
	for _, seg in rawPatSegs do
		if seg == "**" and patSegs[#patSegs] == "**" then
			continue
		end
		table.insert(patSegs, seg)
	end

	local fLen = #fileSegs
	local pLen = #patSegs
	local memo: { [number]: boolean } = {}

	local function dp(pi: number, fi: number): boolean
		local key = pi * (fLen + 2) + fi
		local cached = memo[key]
		if cached ~= nil then
			return cached
		end

		local result = false
		if pi > pLen and fi > fLen then
			result = true
		elseif pi <= pLen and patSegs[pi] == "**" then
			-- Match 0 segments OR 1+ segments
			if dp(pi + 1, fi) then
				result = true
			elseif fi <= fLen and dp(pi, fi + 1) then
				result = true
			end
		elseif pi <= pLen and fi <= fLen then
			if matchSegment(fileSegs[fi], patSegs[pi]) then
				result = dp(pi + 1, fi + 1)
			end
		end

		memo[key] = result
		return result
	end

	return dp(1, 1)
end

local function matchesAnyGlob(filePath: string, patterns: { string }): boolean
	for _, pat in patterns do
		if config.matchGlob(filePath, pat) then
			return true
		end
	end
	return false
end

local function isLuauSourceFile(filePath: string): boolean
	local lower = string.lower(filePath)
	return string.sub(lower, -5) == ".luau" or string.sub(lower, -4) == ".lua"
end

function config.resolveFileAction(cfg: Config, relativePath: string): ResolvedFileAction
	local normPath = normalizePath(relativePath)

	-- 1. exclude match -> immediately ignore
	if matchesAnyGlob(normPath, cfg.exclude) then
		return { action = "ignore" }
	end

	-- 2. Not .luau/.lua OR not in include -> copy as-is
	if not isLuauSourceFile(normPath) or not matchesAnyGlob(normPath, cfg.include) then
		return { action = "copy" }
	end

	-- 3. .luau/.lua + included -> clone base rules and apply matching [[overrides]] sequentially
	local mergedRules = cloneRules(cfg.rules)
	local mergedEmptyLines = cfg.empty_lines

	for _, ov in cfg.overrides do
		local matched = false
		if type(ov.path) == "string" then
			matched = config.matchGlob(normPath, ov.path)
		else
			matched = matchesAnyGlob(normPath, ov.path :: { string })
		end

		if matched then
			if ov.empty_lines ~= nil then
				mergedEmptyLines = ov.empty_lines
			end
			if ov.remove_single_line ~= nil then
				mergedRules.remove_single_line = ov.remove_single_line
			end
			if ov.remove_block ~= nil then
				mergedRules.remove_block = ov.remove_block
			end
			if ov.remove_leveled_block ~= nil then
				mergedRules.remove_leveled_block = ov.remove_leveled_block
			end
			if ov.remove_directives ~= nil then
				mergedRules.remove_directives = ov.remove_directives
			end
			if ov.remove_contains ~= nil then
				mergedRules.remove_contains = cloneStringArray(ov.remove_contains)
			end
			if ov.keep_contains ~= nil then
				mergedRules.keep_contains = cloneStringArray(ov.keep_contains)
			end
		end
	end

	return {
		action = "process",
		rules = mergedRules,
		empty_lines = mergedEmptyLines,
	}
end

return table.freeze(config)

