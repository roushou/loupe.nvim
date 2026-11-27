--- Row content: what a candidate contributes to a drawn line.
---
--- The drawer owns geometry (padding, truncation, alignment); this module owns
--- what a row *says*. A row is an icon, the path, and a right-hand column of
--- dim metadata chunks (git status, filetype, buffer flags).
---
--- The path's emphasis follows the query rather than its shape: the name is
--- always at full strength, and each parent directory is dimmed unless the
--- query matched inside it. With nothing typed only the name stands out; type
--- a directory's name and that directory comes up to meet it.
---
--- Keeping the left text byte-identical to the string the matcher ranked
--- (`cand.label or cand.rel`) matters: match positions are byte offsets into
--- it, so splitting the path for highlighting must not rewrite it.

local icons = require("loupe.icons")

local M = {}

-- rel path -> filetype name. vim.filetype.match is the expensive part of a
-- redraw and a path's type never changes.
local ft_memo = {}

--- Filetype name for `rel`, or "" when unknown.
function M.filetype(rel)
	local hit = ft_memo[rel]
	if hit == nil then
		hit = vim.filetype.match({ filename = rel }) or ""
		ft_memo[rel] = hit
	end
	return hit
end

--- Split a relative path into a dimmed leading directory and the name.
local function split_path(text)
	local dir, name = text:match("^(.*/)([^/]*)$")
	if not dir then
		return "", text
	end
	return dir, name
end

--- `dir` as `{ text, hl }` chunks: each segment (its slash included) is
--- `LoupeDirMatch` when a match position lands in it and `LoupeDir` when not.
--- Neighbours sharing a highlight are merged, so an unmatched run of
--- directories stays one chunk and the drawer's truncation sees no more
--- pieces than it must.
local function dir_chunks(dir, positions)
	local hit = {}
	for _, col in ipairs(positions or {}) do
		hit[col] = true
	end
	local out, at = {}, 0
	for seg in dir:gmatch("[^/]*/") do
		local group = "LoupeDir"
		for col = at, at + #seg - 2 do
			if hit[col] then
				group = "LoupeDirMatch"
				break
			end
		end
		local last = out[#out]
		if last and last[2] == group then
			last[1] = last[1] .. seg
		else
			out[#out + 1] = { seg, group }
		end
		at = at + #seg
	end
	if #out == 0 then
		out[1] = { "", "LoupeDir" }
	end
	return out
end

--- Right-hand chunks for a candidate: `{ text, hl_group }` pairs, left to
--- right. Nothing here is load-bearing, so every chunk is optional.
local function meta(cand, ctx)
	local out = {}
	if ctx.git and not cand.dir then
		local st = ctx.git[cand.rel]
		if st then
			out[#out + 1] = { st.text, st.hl }
		end
	end
	if cand.bufnr and vim.api.nvim_buf_is_valid(cand.bufnr) and vim.bo[cand.bufnr].modified then
		out[#out + 1] = { "+", "LoupeMetaFlag" }
	end
	if not cand.dir then
		local ft = M.filetype(cand.rel)
		if ft ~= "" then
			out[#out + 1] = { ft, "LoupeMeta" }
		end
	end
	return out
end

--- Parts of the row for `cand`. `ctx` is `{ git, icons, positions }`, where
--- `positions` are the matcher's offsets into the left text.
---
--- `left` and `meta` are lists of `{ text, highlight }` chunks; `match_len`
--- is how many bytes from the start of the left text the matcher's positions
--- refer to, so a row whose searchable label spans both columns only
--- highlights what is actually on the left. `marks` are ranges the source
--- already knows about (a grep hit inside its line).
--- @return table { icon, icon_hl, left, meta, match_len, marks }
function M.row(cand, ctx)
	ctx = ctx or {}
	local icon, icon_hl = "", nil
	if ctx.icons ~= false then
		icon, icon_hl = icons.for_candidate(cand)
	end

	-- a location row (grep, symbols, diagnostics) brings its own two columns
	if cand.text then
		local marks
		if cand.text_col and cand.text_col_end and cand.text_col_end > cand.text_col then
			marks = { { cand.text_col, cand.text_col_end, "LoupeMatch" } }
		end
		return {
			icon = icon,
			icon_hl = icon_hl,
			left = { { cand.text } },
			meta = cand.meta and { { cand.meta, "LoupeMeta" } } or {},
			match_len = #cand.text,
			marks = marks,
		}
	end

	local dir, name = split_path(cand.rel)
	if cand.dir and not name:match("/$") then
		name = name .. "/"
	end
	local left = dir_chunks(dir, ctx.positions)
	left[#left + 1] = { name }
	return {
		icon = icon,
		icon_hl = icon_hl,
		left = left,
		meta = meta(cand, ctx),
		match_len = #dir + #name,
	}
end

return M
