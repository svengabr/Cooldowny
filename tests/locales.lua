-- luajit tests/locales.lua: every file in Locales/ translates exactly the keys German has, and keeps the
-- format specifiers (%d, %s) in the same order.
local function Load(path, locale)
	local L = setmetatable({}, { __index = function(_, key) return key end })
	local ns = { L = L }
	local chunk = assert(loadfile(path))
	setfenv(chunk, setmetatable({ GetLocale = function() return locale end }, { __index = _G }))
	chunk("Cooldowny", ns)
	return ns.L
end

local function Specs(text)
	local list = {}
	for spec in text:gmatch("%%[%-%d%.]*[%a%%]") do list[#list + 1] = spec end
	return table.concat(list, " ")
end

local german = Load("Locale.lua", "deDE")
local keys, count = {}, 0
for key in pairs(german) do keys[key], count = true, count + 1 end
assert(count > 100, "German strings not found")

local codes = { "frFR", "esES", "esMX", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }
local files = { esMX = "esES" }
local failed = false
for _, code in ipairs(codes) do
	local L = Load("Locales/" .. (files[code] or code) .. ".lua", code)
	local n = 0
	for key, value in pairs(L) do
		n = n + 1
		if not keys[key] then
			print(code .. ": unknown key " .. key)
			failed = true
		elseif Specs(key) ~= Specs(value) then
			print(code .. ": specifiers differ in " .. key .. " -> " .. value)
			failed = true
		end
	end
	if n ~= count then
		print(("%s: %d of %d strings"):format(code, n, count))
		failed = true
	end
	-- a file must not touch other languages
	local other = Load("Locales/" .. (files[code] or code) .. ".lua", "enUS")
	if next(other) then
		print(code .. ": file also applies to enUS")
		failed = true
	end
end
assert(not failed, "locale check failed")
print("OK")
