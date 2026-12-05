--!strict
-- src/toml.luau
-- Pure-Luau TOML deserializer for Lute runtime

local toml = {}

type Table = { [string]: any }

local function isWhitespace(ch: string): boolean
	return ch == " " or ch == "\t"
end

local function isNewline(ch: string): boolean
	return ch == "\n" or ch == "\r"
end

local function isBareKeyChar(ch: string): boolean
	return string.match(ch, "^[A-Za-z0-9_%-]$") ~= nil
end

local function utf8Encode(codepoint: number): string
	if codepoint < 0x80 then
		return string.char(codepoint)
	elseif codepoint < 0x800 then
		return string.char(0xC0 + math.floor(codepoint / 64), 0x80 + (codepoint % 64))
	elseif codepoint < 0x10000 then
		return string.char(
			0xE0 + math.floor(codepoint / 4096),
			0x80 + (math.floor(codepoint / 64) % 64),
			0x80 + (codepoint % 64)
		)
	else
		return string.char(
			0xF0 + math.floor(codepoint / 262144),
			0x80 + (math.floor(codepoint / 4096) % 64),
			0x80 + (math.floor(codepoint / 64) % 64),
			0x80 + (codepoint % 64)
		)
	end
end

function toml.deserialize(source: string): Table
	local src = string.gsub(source, "\r\n", "\n")
	local len = #src
	local pos = 1
	local line = 1

	local function fail(msg: string): never
		error(`TOML parse error at line {line}: {msg}`)
	end

	local function peek(offset: number?): string
		local idx = pos + (offset or 0)
		if idx > len then
			return ""
		end
		return string.sub(src, idx, idx)
	end

	local function peekStr(count: number): string
		if pos > len then
			return ""
		end
		return string.sub(src, pos, pos + count - 1)
	end

	local function advance(count: number?)
		local n = count or 1
		for i = 0, n - 1 do
			local idx = pos + i
			if idx <= len and string.sub(src, idx, idx) == "\n" then
				line += 1
			end
		end
		pos += n
	end

	local function skipHorizontalWhitespace()
		while pos <= len and isWhitespace(peek()) do
			advance()
		end
	end

	local function skipWhitespaceAndComments()
		while pos <= len do
			local ch = peek()
			if isWhitespace(ch) or isNewline(ch) then
				advance()
			elseif ch == "#" then
				while pos <= len and peek() ~= "\n" do
					advance()
				end
			else
				break
			end
		end
	end

	local function skipLineRest()
		skipHorizontalWhitespace()
		if pos <= len and peek() == "#" then
			while pos <= len and peek() ~= "\n" do
				advance()
			end
		end
		if pos <= len then
			if peek() == "\n" then
				advance()
			else
				fail(`unexpected trailing character '{peek()}'`)
			end
		end
	end

	local function parseBasicString(multiline: boolean): string
		local out: { string } = {}
		if multiline and peek() == "\n" then
			advance()
		end

		while pos <= len do
			if multiline and peekStr(3) == '"""' then
				local extra = 0
				while string.sub(src, pos + 3 + extra, pos + 3 + extra) == '"' and extra < 2 do
					extra += 1
				end
				if extra > 0 then
					table.insert(out, string.rep('"', extra))
				end
				advance(3 + extra)
				return table.concat(out)
			elseif not multiline and peek() == '"' then
				advance()
				return table.concat(out)
			elseif not multiline and peek() == "\n" then
				fail("unterminated basic string")
			elseif peek() == "\\" then
				advance()
				local esc = peek()
				if esc == "" then
					fail("unterminated escape sequence")
				elseif esc == '"' then
					table.insert(out, '"')
					advance()
				elseif esc == "\\" then
					table.insert(out, "\\")
					advance()
				elseif esc == "b" then
					table.insert(out, "\b")
					advance()
				elseif esc == "f" then
					table.insert(out, "\f")
					advance()
				elseif esc == "n" then
					table.insert(out, "\n")
					advance()
				elseif esc == "r" then
					table.insert(out, "\r")
					advance()
				elseif esc == "t" then
					table.insert(out, "\t")
					advance()
				elseif esc == "u" or esc == "U" then
					local digits = if esc == "u" then 4 else 8
					advance()
					local hex = peekStr(digits)
					if #hex < digits or string.match(hex, "^[0-9A-Fa-f]+$") == nil then
						fail(`invalid unicode escape '\\{esc}{hex}'`)
					end
					advance(digits)
					local cp = tonumber(hex, 16)
					if not cp then
						return fail("invalid unicode codepoint")
					end
					table.insert(out, utf8Encode(cp))
				elseif multiline and (esc == "\n" or isWhitespace(esc)) then
					while pos <= len and isWhitespace(peek()) do
						advance()
					end
					if peek() ~= "\n" then
						fail("invalid escape sequence in multiline string")
					end
					while pos <= len and (isWhitespace(peek()) or peek() == "\n") do
						advance()
					end
				else
					fail(`invalid escape sequence '\\{esc}'`)
				end
			else
				table.insert(out, peek())
				advance()
			end
		end

		return fail("unterminated string")
	end

	local function parseLiteralString(multiline: boolean): string
		local out: { string } = {}
		if multiline and peek() == "\n" then
			advance()
		end

		while pos <= len do
			if multiline and peekStr(3) == "'''" then
				local extra = 0
				while string.sub(src, pos + 3 + extra, pos + 3 + extra) == "'" and extra < 2 do
					extra += 1
				end
				if extra > 0 then
					table.insert(out, string.rep("'", extra))
				end
				advance(3 + extra)
				return table.concat(out)
			elseif not multiline and peek() == "'" then
				advance()
				return table.concat(out)
			elseif not multiline and peek() == "\n" then
				fail("unterminated literal string")
			else
				table.insert(out, peek())
				advance()
			end
		end

		return fail("unterminated literal string")
	end

	local function parseSingleKey(): string
		skipHorizontalWhitespace()
		local ch = peek()
		if ch == '"' then
			advance()
			return parseBasicString(false)
		elseif ch == "'" then
			advance()
			return parseLiteralString(false)
		else
			local startPos = pos
			while pos <= len and isBareKeyChar(peek()) do
				advance()
			end
			if pos == startPos then
				fail(`expected key, got '{ch}'`)
			end
			return string.sub(src, startPos, pos - 1)
		end
	end

	local function parseKeyPath(): { string }
		local parts: { string } = {}
		table.insert(parts, parseSingleKey())
		while true do
			skipHorizontalWhitespace()
			if peek() == "." then
				advance()
				table.insert(parts, parseSingleKey())
			else
				break
			end
		end
		return parts
	end

	local parseValue: () -> any

	local function parseArray(): { any }
		advance()
		local arr: { any } = {}
		while true do
			skipWhitespaceAndComments()
			if pos > len then
				fail("unterminated array")
			end
			if peek() == "]" then
				advance()
				return arr
			end
			local val = parseValue()
			table.insert(arr, val)
			skipWhitespaceAndComments()
			local ch = peek()
			if ch == "," then
				advance()
			elseif ch == "]" then
				advance()
				return arr
			else
				fail(`expected ',' or ']' in array, got '{ch}'`)
			end
		end
	end

	local function setNestedKey(rootTbl: Table, keyPath: { string }, value: any)
		local curr = rootTbl
		for i = 1, #keyPath - 1 do
			local k = keyPath[i]
			local nextVal = curr[k]
			if nextVal == nil then
				local newTbl: Table = {}
				curr[k] = newTbl
				curr = newTbl
			elseif type(nextVal) == "table" then
				curr = nextVal :: Table
			else
				fail(`key '{k}' is already defined as a non-table`)
			end
		end
		local leafKey = keyPath[#keyPath]
		if curr[leafKey] ~= nil then
			fail(`duplicate key '{leafKey}'`)
		end
		curr[leafKey] = value
	end

	local function parseInlineTable(): Table
		advance()
		local tbl: Table = {}
		skipHorizontalWhitespace()
		if peek() == "}" then
			advance()
			return tbl
		end
		while true do
			skipHorizontalWhitespace()
			local keyPath = parseKeyPath()
			skipHorizontalWhitespace()
			if peek() ~= "=" then
				fail(`expected '=' in inline table, got '{peek()}'`)
			end
			advance()
			skipHorizontalWhitespace()
			local val = parseValue()
			setNestedKey(tbl, keyPath, val)
			skipHorizontalWhitespace()
			local ch = peek()
			if ch == "," then
				advance()
			elseif ch == "}" then
				advance()
				return tbl
			else
				fail(`expected ',' or '}}' in inline table, got '{ch}'`)
			end
		end
	end

	local function parsePrimitive(): any
		local startPos = pos
		while pos <= len do
			local ch = peek()
			if isWhitespace(ch) or isNewline(ch) or ch == "#" or ch == "," or ch == "]" or ch == "}" then
				break
			end
			advance()
		end
		local raw = string.sub(src, startPos, pos - 1)
		if raw == "" then
			fail("expected value")
		end
		if raw == "true" then
			return true
		elseif raw == "false" then
			return false
		elseif raw == "inf" or raw == "+inf" then
			return math.huge
		elseif raw == "-inf" then
			return -math.huge
		elseif raw == "nan" or raw == "+nan" or raw == "-nan" then
			return 0 / 0
		end

		local cleaned = string.gsub(raw, "_", "")
		if string.match(cleaned, "^0x[0-9A-Fa-f]+$") then
			return tonumber(string.sub(cleaned, 3), 16)
		elseif string.match(cleaned, "^0o[0-7]+$") then
			return tonumber(string.sub(cleaned, 3), 8)
		elseif string.match(cleaned, "^0b[01]+$") then
			return tonumber(string.sub(cleaned, 3), 2)
		end

		local num = tonumber(cleaned)
		if num ~= nil then
			return num
		end

		return fail(`invalid value '{raw}'`)
	end

	parseValue = function(): any
		skipHorizontalWhitespace()
		local ch = peek()
		if ch == "" then
			return fail("unexpected end of input while expecting value")
		elseif peekStr(3) == '"""' then
			advance(3)
			return parseBasicString(true)
		elseif ch == '"' then
			advance()
			return parseBasicString(false)
		elseif peekStr(3) == "'''" then
			advance(3)
			return parseLiteralString(true)
		elseif ch == "'" then
			advance()
			return parseLiteralString(false)
		elseif ch == "[" then
			return parseArray()
		elseif ch == "{" then
			return parseInlineTable()
		else
			return parsePrimitive()
		end
	end

	local root: Table = {}
	local currentTable: Table = root

	local function navigateTable(keyPath: { string }, isArrayOfTables: boolean): Table
		local curr = root
		for i = 1, #keyPath - 1 do
			local k = keyPath[i]
			local existing = curr[k]
			if existing == nil then
				local newTbl: Table = {}
				curr[k] = newTbl
				curr = newTbl
			elseif type(existing) == "table" then
				local existingArr = existing :: { any }
				if #existingArr > 0 and type(existingArr[#existingArr]) == "table" then
					curr = existingArr[#existingArr] :: Table
				else
					curr = existing :: Table
				end
			else
				fail(`cannot index into non-table '{k}'`)
			end
		end

		local lastKey = keyPath[#keyPath]
		if isArrayOfTables then
			local arr = curr[lastKey]
			if arr == nil then
				local newArr: { Table } = {}
				curr[lastKey] = newArr
				arr = newArr
			elseif type(arr) ~= "table" then
				fail(`'{lastKey}' is not an array of tables`)
			end
			local newItem: Table = {}
			table.insert(arr :: { Table }, newItem)
			return newItem
		else
			local tbl = curr[lastKey]
			if tbl == nil then
				local newTbl: Table = {}
				curr[lastKey] = newTbl
				return newTbl
			elseif type(tbl) == "table" then
				return tbl :: Table
			else
				return fail(`'{lastKey}' is already defined as a non-table`)
			end
		end
	end

	while pos <= len do
		skipWhitespaceAndComments()
		if pos > len then
			break
		end

		if peek() == "[" then
			if peekStr(2) == "[[" then
				advance(2)
				local keyPath = parseKeyPath()
				skipHorizontalWhitespace()
				if peekStr(2) ~= "]]" then
					fail("expected ']]' to close array of tables header")
				end
				advance(2)
				skipLineRest()
				currentTable = navigateTable(keyPath, true)
			else
				advance(1)
				local keyPath = parseKeyPath()
				skipHorizontalWhitespace()
				if peek() ~= "]" then
					fail("expected ']' to close table header")
				end
				advance(1)
				skipLineRest()
				currentTable = navigateTable(keyPath, false)
			end
		else
			local keyPath = parseKeyPath()
			skipHorizontalWhitespace()
			if peek() ~= "=" then
				fail(`expected '=' after key, got '{peek()}'`)
			end
			advance()
			local value = parseValue()
			skipLineRest()
			setNestedKey(currentTable, keyPath, value)
		end
	end

	return root
end

return table.freeze(toml)

