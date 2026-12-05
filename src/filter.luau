--!strict
-- src/filter.luau
-- Core CST-based Luau comment filtering engine using Lute @std/syntax

local parser = require("@std/syntax/parser")
local types = require("@std/syntax/types")
local visitor = require("@std/syntax/visitor")

export type EmptyLinesMode = "keep" | "remove" | "collapse"

export type Rules = {
	remove_single_line: boolean,
	remove_block: boolean,
	remove_leveled_block: boolean,
	remove_directives: boolean,
	remove_contains: { string },
	keep_contains: { string },
}

export type FilterResult = {
	code: string,
	removed_count: number,
}

local filter = {}

local function matchesAnyContains(text: string, list: { string }): boolean
	for _, substr in list do
		if substr ~= "" and string.find(text, substr, 1, true) ~= nil then
			return true
		end
	end
	return false
end

local function shouldKeepComment(trivia: types.Trivia, rules: Rules): boolean
	local text = trivia.text

	-- 1. Force remove (remove_contains)
	if matchesAnyContains(text, rules.remove_contains) then
		return false
	end

	-- 2. Force keep (keep_contains)
	if matchesAnyContains(text, rules.keep_contains) then
		return true
	end

	-- 3. Comment type boolean fallback
	if string.match(text, "^%-%-!") ~= nil then
		return not rules.remove_directives
	elseif string.match(text, "^%-%-%[=+") ~= nil then
		return not rules.remove_leveled_block
	elseif string.match(text, "^%-%-%[%[") ~= nil then
		return not rules.remove_block
	else
		return not rules.remove_single_line
	end
end

local function stripTrailingHorizontalWhitespace(str: string): string
	return (string.gsub(str, "[ \t]+$", ""))
end

local function stripLeadingHorizontalWhitespace(str: string): string
	return (string.gsub(str, "^[ \t]+", ""))
end

local function makeWhitespaceTrivia(original: types.Trivia, newText: string): types.Whitespace
	return {
		tag = "whitespace",
		location = original.location,
		text = newText,
	}
end

local function isAtLineStart(list: { types.Trivia }, startIndex: number): boolean
	for i = startIndex, 1, -1 do
		local item = list[i]
		if item.tag ~= "whitespace" then
			return false
		end
		if string.find(item.text, "\n", 1, true) ~= nil then
			return true
		end
	end
	return true
end


local function filterTriviaList(
	triviaList: { types.Trivia },
	rules: Rules,
	isLeadingTrivia: boolean
): ({ types.Trivia }, number)
	local removed = 0
	local kept: { types.Trivia } = {}
	local skipLeadingHorizontalOnNext = false

	for _, trivia in triviaList do
		if trivia.tag == "whitespace" then
			local text = trivia.text
			if skipLeadingHorizontalOnNext then
				text = stripLeadingHorizontalWhitespace(text)
				if string.find(text, "\n", 1, true) ~= nil or text ~= "" then
					skipLeadingHorizontalOnNext = false
				end
			end
			if text ~= "" then
				table.insert(kept, makeWhitespaceTrivia(trivia, text))
			end
		else
			-- Comment or blockcomment
			if shouldKeepComment(trivia, rules) then
				skipLeadingHorizontalOnNext = false
				table.insert(kept, trivia)
			else
				removed += 1
				local atLineStart = isLeadingTrivia and isAtLineStart(kept, #kept)

				-- Remove horizontal whitespace immediately preceding the removed comment on the same line
				while #kept > 0 and kept[#kept].tag == "whitespace" do
					local prev = kept[#kept]
					local stripped = stripTrailingHorizontalWhitespace(prev.text)
					if stripped == "" then
						table.remove(kept)
					else
						kept[#kept] = makeWhitespaceTrivia(prev, stripped)
						break
					end
				end

				-- If a line-leading comment (e.g. --[[ c ]] local x) is removed, also trim horizontal space after it
				if atLineStart then
					skipLeadingHorizontalOnNext = true
				end
			end
		end
	end

	return kept, removed
end

local function applyEmptyLinesMode(code: string, mode: EmptyLinesMode): string
	if mode == "keep" then
		return code
	end

	if code == "" then
		return ""
	end

	local hadTrailingNewline = string.sub(code, -1) == "\n"
	local rawLines = string.split(code, "\n")
	if hadTrailingNewline then
		table.remove(rawLines)
	end

	local outLines: { string } = {}
	if mode == "remove" then
		for _, line in rawLines do
			if string.match(line, "^[ \t\r]*$") == nil then
				table.insert(outLines, line)
			end
		end
	elseif mode == "collapse" then
		local prevEmpty = false
		for _, line in rawLines do
			local isEmpty = string.match(line, "^[ \t\r]*$") ~= nil
			if isEmpty then
				if not prevEmpty then
					table.insert(outLines, "")
					prevEmpty = true
				end
			else
				table.insert(outLines, line)
				prevEmpty = false
			end
		end
	end

	if #outLines == 0 then
		return ""
	end

	local result = table.concat(outLines, "\n")
	if hadTrailingNewline then
		result ..= "\n"
	end
	return result
end

function filter.filter(source: string, rules: Rules, empty_lines: EmptyLinesMode): FilterResult
	local parseResult = parser.parse(source)
	local removedCount = 0

	local resultBuffer = buffer.create(math.max(1024, #source))
	local cursor = 0

	local function write(str: string)
		local len = #str
		if len == 0 then
			return
		end
		local totalSize = cursor + len
		local bufferSize = buffer.len(resultBuffer)
		if totalSize >= bufferSize then
			repeat
				bufferSize *= 2
			until bufferSize >= totalSize
			local newBuffer = buffer.create(bufferSize)
			buffer.copy(newBuffer, 0, resultBuffer)
			resultBuffer = newBuffer
		end
		buffer.writestring(resultBuffer, cursor, str)
		cursor = totalSize
	end

	local function writeFilteredTrivia(triviaList: { types.Trivia }, isLeading: boolean)
		local kept, removed = filterTriviaList(triviaList, rules, isLeading)
		removedCount += removed
		for _, item in kept do
			write(item.text)
		end
	end

	local v = visitor.create()

	v.visitToken = function(token: types.Token): boolean
		writeFilteredTrivia(token.leadingTrivia, true)
		write(token.text)
		writeFilteredTrivia(token.trailingTrivia, false)
		return false
	end

	local function visitStringNode(node: types.AstExprConstantString | types.AstTypeSingletonString): boolean
		writeFilteredTrivia(node.token.leadingTrivia, true)

		if node.quoteStyle == "single" then
			write(`'{node.token.text}'`)
		elseif node.quoteStyle == "double" then
			write(`"{node.token.text}"`)
		elseif node.quoteStyle == "block" then
			local equals = string.rep("=", node.blockDepth)
			write(`[{equals}[{node.token.text}]{equals}]`)
		elseif node.quoteStyle == "interp" then
			write("`" .. node.token.text .. "`")
		end

		writeFilteredTrivia(node.token.trailingTrivia, false)
		return false
	end

	v.visitExprConstantString = visitStringNode
	v.visitTypeSingletonString = visitStringNode

	v.visitExprInterpString = function(node: types.AstExprInterpString): boolean
		for i = 1, #node.strings do
			local strTok = node.strings[i]
			writeFilteredTrivia(strTok.leadingTrivia, true)

			if i == 1 then
				write("`")
			else
				write("}")
			end
			write(strTok.text)

			if i == #node.strings then
				write("`")
				writeFilteredTrivia(strTok.trailingTrivia, false)
			else
				write("{")
				writeFilteredTrivia(strTok.trailingTrivia, false)
				visitor.visitExpression(node.expressions[i], v)
			end
		end
		return false
	end

	visitor.visitBlock(parseResult.root, v)
	visitor.visitToken(parseResult.eof, v)

	local printed = buffer.readstring(resultBuffer, 0, cursor)
	local finalCode = applyEmptyLinesMode(printed, empty_lines)

	return {
		code = finalCode,
		removed_count = removedCount,
	}
end

return table.freeze(filter)
