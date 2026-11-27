local h = require("tests.harness")
local matcher = require("loupe.matcher")

--- Positions of the single match of `query` in `text`.
local function positions(text, query)
	local out = matcher.fuzzy(query, { { rel = text } }, 10)
	h.eq(#out, 1, "expected one match for " .. query)
	return out[1].positions
end

--- The bytes of `text` the positions point at, joined.
local function picked(text, pos)
	local out = {}
	for _, b in ipairs(pos) do
		out[#out + 1] = text:sub(b + 1, b + 1)
	end
	return table.concat(out)
end

h.test("fuzzy positions are byte offsets in ASCII text", function()
	h.eq(positions("dir/file.lua", "fl"), { 4, 9 })
end)

h.test("fuzzy positions skip past multibyte characters", function()
	local text = "été/ñame.lua"
	h.eq(picked(text, positions(text, "am")), "am")
end)

h.test("fuzzy positions cover every byte of a multibyte match", function()
	local text = "dir/ñame.lua"
	local pos = positions(text, "ña")
	h.eq(pos, { 4, 5, 6 }, "ñ is two bytes, then a")
	h.eq(picked(text, pos), "ña")
end)

h.test("fuzzy positions fold a composing mark into its character", function()
	local text = "e\u{301}x/y.lua" -- e + combining acute is one character
	h.eq(picked(text, positions(text, "x")), "x")
end)

h.test("a multibyte match lights its directory", function()
	local text = "ñu/b/c.lua"
	local row = require("loupe.display").row({ rel = text }, { positions = positions(text, "ñ") })
	h.eq(row.left[1], { "ñu/", "LoupeDirMatch" })
end)
