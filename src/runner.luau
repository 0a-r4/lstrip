--!strict
-- src/runner.luau
-- Directory traversal and file processing pipeline for lstrip

local fs = require("@std/fs")
local path = require("@std/path")

local config = require("./config")
local filter = require("./filter")

export type Config = config.Config

export type RunOptions = {
	dryRun: boolean,
	check: boolean,
}

export type RunStats = {
	processedFiles: number,
	copiedFiles: number,
	ignoredFiles: number,
	strippedComments: number,
	modifiedFiles: { string },
}

type FileEntry = {
	fullPath: string,
	relativePath: string,
}

local runner = {}

local function normalizeSlashes(p: string): string
	return (string.gsub(p, "\\", "/"))
end

local function ensureParentDir(filePath: string)
	local parentDir = path.dirname(filePath)
	if parentDir ~= "" and parentDir ~= "." and not fs.exists(parentDir) then
		fs.createDirectory(parentDir, { makeParents = true })
	end
end

local function collectFiles(currentDir: string, relPrefix: string, outFiles: { FileEntry })
	local entries = fs.listDirectory(currentDir)
	table.sort(entries, function(a: fs.DirectoryEntry, b: fs.DirectoryEntry): boolean
		return a.name < b.name
	end)

	for _, entry in entries do
		local childFullPath = path.format(path.join(currentDir, entry.name))
		local childRelPath = if relPrefix == "" then entry.name else relPrefix .. "/" .. entry.name
		childRelPath = normalizeSlashes(childRelPath)

		if entry.type == "dir" then
			collectFiles(childFullPath, childRelPath, outFiles)
		elseif entry.type == "file" then
			table.insert(outFiles, {
				fullPath = childFullPath,
				relativePath = childRelPath,
			})
		end
	end
end

function runner.run(cfg: Config, options: RunOptions?): RunStats
	local opts: RunOptions = options or {
		dryRun = false,
		check = false,
	}
	local isWriteEnabled = not opts.dryRun and not opts.check

	if not fs.exists(cfg.src_dir) then
		error(`Source directory not found: {cfg.src_dir}`)
	end
	if fs.type(cfg.src_dir) ~= "dir" then
		error(`Source path is not a directory: {cfg.src_dir}`)
	end

	if cfg.clean_out_dir and isWriteEnabled then
		if fs.exists(cfg.out_dir) then
			if fs.type(cfg.out_dir) == "dir" then
				fs.removeDirectory(cfg.out_dir, { recursive = true })
			else
				fs.remove(cfg.out_dir)
			end
		end
		fs.createDirectory(cfg.out_dir, { makeParents = true })
	end

	local files: { FileEntry } = {}
	collectFiles(cfg.src_dir, "", files)

	local stats: RunStats = {
		processedFiles = 0,
		copiedFiles = 0,
		ignoredFiles = 0,
		strippedComments = 0,
		modifiedFiles = {},
	}

	for _, fileInfo in files do
		local resolved = config.resolveFileAction(cfg, fileInfo.relativePath)

		if resolved.action == "ignore" then
			stats.ignoredFiles += 1
		elseif resolved.action == "copy" then
			stats.copiedFiles += 1
			if isWriteEnabled then
				local destPath = path.format(path.join(cfg.out_dir, fileInfo.relativePath))
				ensureParentDir(destPath)
				fs.copy(fileInfo.fullPath, destPath)
			end
		elseif resolved.action == "process" then
			stats.processedFiles += 1
			local source = fs.readFileToString(fileInfo.fullPath)
			local result = filter.filter(source, resolved.rules, resolved.empty_lines)
			stats.strippedComments += result.removed_count

			if result.removed_count > 0 or result.code ~= source then
				table.insert(stats.modifiedFiles, fileInfo.relativePath)
			end

			if isWriteEnabled then
				local destPath = path.format(path.join(cfg.out_dir, fileInfo.relativePath))
				ensureParentDir(destPath)
				fs.writeStringToFile(destPath, result.code)
			end
		end
	end

	return stats
end

return table.freeze(runner)
