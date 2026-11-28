local M = {}

local VALID_LAYOUTS = {
	float = true,
	vsplit = true,
	split = true,
	tab = true,
}

local FT_TO_EXT = {
	markdown = "md",
	python = "py",
	javascript = "js",
	typescript = "ts",
	javascriptreact = "jsx",
	typescriptreact = "tsx",
	rust = "rs",
	ruby = "rb",
	yaml = "yml",
	text = "txt",
	sh = "sh",
	bash = "bash",
	zsh = "zsh",
	lua = "lua",
	json = "json",
	toml = "toml",
	vim = "vim",
}

local EXT_TO_FT = {
	md = "markdown",
	py = "python",
	js = "javascript",
	ts = "typescript",
	jsx = "javascriptreact",
	tsx = "typescriptreact",
	rs = "rust",
	rb = "ruby",
	yml = "yaml",
	txt = "text",
}

local DEFAULT_CONFIG = {
	layout = "split",
	float_opts = {
		width = 0.8,
		height = 0.8,
		border = "rounded",
	},
	data_dir = nil,
	auto_save = true,
	default_ft = "markdown",
}

local function deep_copy(tbl)
	if type(tbl) ~= "table" then
		return tbl
	end
	local copy = {}
	for k, v in pairs(tbl) do
		copy[k] = deep_copy(v)
	end
	return copy
end

local function deep_merge(base, overrides)
	local result = deep_copy(base)
	if type(overrides) ~= "table" then
		return result
	end
	for k, v in pairs(overrides) do
		if type(v) == "table" and type(result[k]) == "table" then
			result[k] = deep_merge(result[k], v)
		else
			result[k] = deep_copy(v)
		end
	end
	return result
end

local config = deep_copy(DEFAULT_CONFIG)

local state = {
	win = nil,
	active_path = nil,
	buffers = {},
	list_win = nil,
	list_buf = nil,
	list_items = {},
}

local augroup = nil

local function get_augroup()
	if not augroup and vim and vim.api then
		augroup = vim.api.nvim_create_augroup("ScratchNvim", { clear = true })
	end
	return augroup
end

local function uv()
	return vim.uv or vim.loop
end

local function normalize_cwd(cwd)
	local s = tostring(cwd or "")
	if #s > 1 then
		s = s:gsub("[/\\]+$", "")
		if s == "" then
			s = "/"
		end
	end
	return s
end

-- Dual 32-bit polynomial accumulators kept strictly below 2^53 so arithmetic
-- remains exact in both PUC Lua 5.1 (IEEE-754 doubles) and Neovim LuaJIT.
local MOD32 = 4294967296
local function hash64_hex(str)
	local h1 = 2166136261
	local h2 = 5381
	for i = 1, #str do
		local b = string.byte(str, i)
		h1 = (h1 * 131 + b + i) % MOD32
		h2 = (h2 * 65599 + b * 17 + i) % MOD32
	end
	return string.format("%08x%08x", h1, h2)
end

local function slug_for_cwd(norm)
	local base = norm:match("([^/\\]+)$") or ""
	local slug = base:gsub("[^%w._-]", "-"):gsub("%-+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
	if slug == "" then
		slug = "root"
	end
	if #slug > 32 then
		slug = slug:sub(1, 32):gsub("%-+$", "")
	end
	if slug == "" then
		slug = "project"
	end
	return slug
end

--- Converts a filetype name into a safe file extension.
--- Pure Lua, safe to run outside Neovim.
---@param ft? string
---@return string
function M.ft_to_ext(ft)
	local resolved = (ft and ft ~= "") and ft or config.default_ft
	if FT_TO_EXT[resolved] then
		return FT_TO_EXT[resolved]
	end
	local clean = tostring(resolved):gsub("[^%w_-]", "")
	if clean == "" then
		return "txt"
	end
	return clean
end

--- Converts a file extension back into a filetype name.
--- Pure Lua, safe to run outside Neovim.
---@param ext? string
---@return string
function M.ext_to_ft(ext)
	if not ext or ext == "" then
		return config.default_ft
	end
	return EXT_TO_FT[ext] or ext
end

--- Generates a deterministic, filesystem-safe project key from a working directory.
--- Pure Lua, no vim.api dependency.
---@param cwd string
---@return string
function M.project_key(cwd)
	local norm = normalize_cwd(cwd)
	return slug_for_cwd(norm) .. "-" .. hash64_hex(norm)
end

--- Maps a project's cwd to a deterministic scratch-file path under data_dir.
--- Pure string/hash logic, testable under standalone lua5.1.
---@param data_dir string
---@param cwd string
---@param ft? string
---@return string
function M.path_for_cwd(data_dir, cwd, ft)
	local base = tostring(data_dir or ""):gsub("[/\\]+$", "")
	local key = M.project_key(cwd)
	local ext = M.ft_to_ext(ft)
	if base == "" then
		return key .. "." .. ext
	end
	return base .. "/" .. key .. "." .. ext
end

--- Validates and merges user options with defaults.
--- Pure Lua helper usable both in Neovim and offline unit tests.
---@param opts? table
---@return table
function M.normalize_config(opts)
	local merged = deep_merge(DEFAULT_CONFIG, opts)
	if not VALID_LAYOUTS[merged.layout] then
		error(
			string.format(
				"scratch.nvim: invalid layout %q (expected float, vsplit, split, or tab)",
				tostring(merged.layout)
			)
		)
	end
	if type(merged.float_opts) ~= "table" then
		error("scratch.nvim: float_opts must be a table")
	end
	if type(merged.float_opts.width) ~= "number" or merged.float_opts.width <= 0 then
		error("scratch.nvim: float_opts.width must be a positive number")
	end
	if type(merged.float_opts.height) ~= "number" or merged.float_opts.height <= 0 then
		error("scratch.nvim: float_opts.height must be a positive number")
	end
	if type(merged.default_ft) ~= "string" or merged.default_ft == "" then
		error("scratch.nvim: default_ft must be a non-empty string")
	end
	if type(merged.auto_save) ~= "boolean" then
		error("scratch.nvim: auto_save must be a boolean")
	end
	if merged.data_dir ~= nil and (type(merged.data_dir) ~= "string" or merged.data_dir == "") then
		error("scratch.nvim: data_dir must be a non-empty string or nil")
	end
	if type(merged.data_dir) == "string" then
		merged.data_dir = merged.data_dir:gsub("[/\\]+$", "")
	end
	return merged
end

--- Returns the active configuration table (resolving data_dir lazily in Neovim).
---@return table
function M.get_config()
	local cfg = deep_copy(config)
	if not cfg.data_dir and vim and vim.fn then
		cfg.data_dir = vim.fn.stdpath("data") .. "/scratch"
	end
	return cfg
end

--- Configures scratch.nvim. Optional: plugin works with defaults if never called.
---@param opts? table
---@return table
function M.setup(opts)
	config = M.normalize_config(opts)
	return M.get_config()
end

local function get_data_dir()
	if config.data_dir and config.data_dir ~= "" then
		return config.data_dir
	end
	return vim.fn.stdpath("data") .. "/scratch"
end

local function ensure_dir(dir)
	if vim.fn.isdirectory(dir) == 0 then
		vim.fn.mkdir(dir, "p")
	end
end

local function manifest_path()
	return get_data_dir() .. "/.manifest.json"
end

local function read_manifest()
	local path = manifest_path()
	if vim.fn.filereadable(path) == 0 then
		return {}
	end
	local raw = table.concat(vim.fn.readfile(path), "\n")
	if raw == "" then
		return {}
	end
	local ok, decoded = pcall(vim.json.decode, raw)
	if ok and type(decoded) == "table" then
		return decoded
	end
	return {}
end

local function write_manifest(manifest)
	ensure_dir(get_data_dir())
	local ok, encoded = pcall(vim.json.encode, manifest)
	if ok and type(encoded) == "string" then
		vim.fn.writefile({ encoded }, manifest_path())
	end
end

local function update_manifest_entry(file_path, cwd, ft)
	local filename = vim.fn.fnamemodify(file_path, ":t")
	local manifest = read_manifest()
	manifest[filename] = {
		cwd = normalize_cwd(cwd),
		ft = ft,
		updated = os.time(),
	}
	write_manifest(manifest)
end

local function remove_manifest_entry(file_path)
	local filename = vim.fn.fnamemodify(file_path, ":t")
	local manifest = read_manifest()
	if manifest[filename] ~= nil then
		manifest[filename] = nil
		write_manifest(manifest)
	end
end

local function is_buffer_empty(lines)
	return #lines == 0 or (#lines == 1 and lines[1] == "")
end

local function save_buf(buf)
	if not (buf and vim.api.nvim_buf_is_valid(buf)) then
		return
	end
	if vim.b[buf].scratch_cleared then
		return
	end
	local path = vim.b[buf].scratch_path
	local cwd = vim.b[buf].scratch_cwd or vim.fn.getcwd()
	local ft = vim.b[buf].scratch_ft or config.default_ft
	if not path then
		return
	end

	local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
	if is_buffer_empty(lines) and vim.fn.filereadable(path) == 0 then
		return
	end

	ensure_dir(vim.fn.fnamemodify(path, ":h"))
	vim.fn.writefile(lines, path)
	vim.api.nvim_set_option_value("modified", false, { buf = buf })
	update_manifest_entry(path, cwd, ft)
end

local function float_dimensions()
	local fopts = config.float_opts
	local cols = vim.o.columns
	local rows = vim.o.lines - vim.o.cmdheight

	local width = fopts.width <= 1 and math.floor(cols * fopts.width) or math.floor(fopts.width)
	local height = fopts.height <= 1 and math.floor(rows * fopts.height) or math.floor(fopts.height)

	width = math.max(12, math.min(cols - 2, width))
	height = math.max(4, math.min(rows - 2, height))

	local row = math.max(0, math.floor((rows - height) / 2))
	local col = math.max(0, math.floor((cols - width) / 2))

	return width, height, row, col
end

local function float_win_config(cwd, ft)
	local width, height, row, col = float_dimensions()
	local border = config.float_opts.border or "rounded"
	local win_cfg = {
		relative = "editor",
		width = width,
		height = height,
		row = row,
		col = col,
		style = "minimal",
		border = border,
	}
	if border ~= "none" and border ~= "" then
		local name = vim.fn.fnamemodify(cwd, ":t")
		if name == "" then
			name = cwd
		end
		win_cfg.title = string.format(" scratch: %s [%s] ", name, ft)
		win_cfg.title_pos = "center"
	end
	return win_cfg
end

local function get_or_create_buf(path, cwd, ft)
	local existing = state.buffers[path]
	if existing and vim.api.nvim_buf_is_valid(existing) then
		vim.api.nvim_set_option_value("filetype", ft, { buf = existing })
		vim.b[existing].scratch_cleared = false
		return existing
	end

	local buf_name = "scratch://" .. normalize_cwd(cwd) .. ":" .. ft
	local by_name = vim.fn.bufnr("^" .. vim.fn.escape(buf_name, "[]\\/.*^$~") .. "$")
	local buf
	if by_name ~= -1 and vim.api.nvim_buf_is_valid(by_name) then
		buf = by_name
	else
		buf = vim.api.nvim_create_buf(false, false)
		pcall(vim.api.nvim_buf_set_name, buf, buf_name)
	end

	vim.api.nvim_set_option_value("buftype", "acwrite", { buf = buf })
	vim.api.nvim_set_option_value("bufhidden", "hide", { buf = buf })
	vim.api.nvim_set_option_value("swapfile", false, { buf = buf })
	vim.api.nvim_set_option_value("filetype", ft, { buf = buf })

	vim.b[buf].scratch_path = path
	vim.b[buf].scratch_cwd = normalize_cwd(cwd)
	vim.b[buf].scratch_ft = ft
	vim.b[buf].scratch_cleared = false

	if vim.fn.filereadable(path) == 1 then
		local lines = vim.fn.readfile(path)
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
		vim.api.nvim_set_option_value("modified", false, { buf = buf })
	end

	local grp = get_augroup()
	vim.api.nvim_clear_autocmds({ group = grp, buffer = buf })
	vim.api.nvim_create_autocmd("BufWriteCmd", {
		group = grp,
		buffer = buf,
		callback = function()
			save_buf(buf)
		end,
	})
	vim.api.nvim_create_autocmd("BufLeave", {
		group = grp,
		buffer = buf,
		callback = function()
			if config.auto_save then
				save_buf(buf)
			end
		end,
	})

	state.buffers[path] = buf
	return buf
end

local function attach_win_closed(win)
	local grp = get_augroup()
	vim.api.nvim_create_autocmd("WinClosed", {
		group = grp,
		pattern = tostring(win),
		once = true,
		callback = function()
			if state.win == win then
				state.win = nil
				state.active_path = nil
			end
		end,
	})
end

local function open_window(buf, cwd, ft)
	local layout = config.layout
	local win

	if layout == "float" then
		win = vim.api.nvim_open_win(buf, true, float_win_config(cwd, ft))
	elseif layout == "vsplit" then
		vim.cmd("botright vsplit")
		win = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(win, buf)
		local w = math.max(20, math.floor(vim.o.columns * 0.4))
		vim.api.nvim_win_set_width(win, w)
	elseif layout == "tab" then
		vim.cmd("tabnew")
		win = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(win, buf)
	else
		vim.cmd("botright split")
		win = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(win, buf)
		vim.api.nvim_win_set_height(win, 12)
	end

	vim.api.nvim_set_option_value("wrap", true, { win = win })
	attach_win_closed(win)
	return win
end

--- Opens the scratch buffer for the given filetype (or default_ft) and cwd.
---@param ft? string
---@param cwd? string
function M.open(ft, cwd)
	local target_cwd = normalize_cwd(cwd or vim.fn.getcwd())
	local target_ft = (ft and ft ~= "") and ft or config.default_ft
	local target_path = M.path_for_cwd(get_data_dir(), target_cwd, target_ft)
	local buf = get_or_create_buf(target_path, target_cwd, target_ft)

	if state.win and vim.api.nvim_win_is_valid(state.win) then
		if state.active_path and state.active_path ~= target_path then
			save_buf(state.buffers[state.active_path])
		end
		vim.api.nvim_win_set_buf(state.win, buf)
		if config.layout == "float" then
			pcall(vim.api.nvim_win_set_config, state.win, float_win_config(target_cwd, target_ft))
		end
		vim.api.nvim_set_current_win(state.win)
	else
		state.win = open_window(buf, target_cwd, target_ft)
	end

	state.active_path = target_path
	return buf, state.win
end

--- Closes the active scratch window, saving its contents first.
function M.close()
	if state.active_path and state.buffers[state.active_path] then
		save_buf(state.buffers[state.active_path])
	end
	if state.win and vim.api.nvim_win_is_valid(state.win) then
		vim.api.nvim_win_close(state.win, true)
	end
	state.win = nil
	state.active_path = nil
end

--- Toggles the scratch window, or switches filetype if an explicit ft is passed
--- while another scratch buffer is open.
---@param ft? string
function M.toggle(ft)
	local has_explicit_ft = ft ~= nil and ft ~= ""
	local target_ft = has_explicit_ft and ft or config.default_ft
	local cwd = normalize_cwd(vim.fn.getcwd())
	local target_path = M.path_for_cwd(get_data_dir(), cwd, target_ft)

	if state.win and vim.api.nvim_win_is_valid(state.win) then
		if has_explicit_ft and state.active_path ~= target_path then
			M.open(target_ft, cwd)
		else
			M.close()
		end
	else
		M.open(target_ft, cwd)
	end
end

--- Lists all saved scratch files in data_dir sorted by most recently updated.
---@return table[]
function M.list()
	local dir = get_data_dir()
	if vim.fn.isdirectory(dir) == 0 then
		return {}
	end

	local manifest = read_manifest()
	local entries = vim.fn.readdir(dir)
	local items = {}
	local luv = uv()

	for _, name in ipairs(entries) do
		if name:sub(1, 1) ~= "." then
			local full_path = dir .. "/" .. name
			if vim.fn.filereadable(full_path) == 1 then
				local stem, ext = name:match("^(.*)%.([^.]+)$")
				stem = stem or name
				ext = ext or ""

				local meta = manifest[name] or {}
				local ft = meta.ft or M.ext_to_ft(ext)
				local cwd = meta.cwd or stem
				local lines = vim.fn.readfile(full_path)
				local stat = luv.fs_stat(full_path)
				local mtime = (stat and stat.mtime and stat.mtime.sec) or meta.updated or 0
				local size = (stat and stat.size) or 0

				table.insert(items, {
					path = full_path,
					filename = name,
					key = stem,
					cwd = cwd,
					ft = ft,
					lines = #lines,
					size = size,
					mtime = mtime,
				})
			end
		end
	end

	table.sort(items, function(a, b)
		if a.mtime ~= b.mtime then
			return a.mtime > b.mtime
		end
		return a.filename < b.filename
	end)

	return items
end

--- Opens a saved scratch entry returned by M.list().
---@param entry table
function M.open_entry(entry)
	if not entry or not entry.path then
		return
	end
	if state.list_win and vim.api.nvim_win_is_valid(state.list_win) then
		vim.api.nvim_win_close(state.list_win, true)
	end
	state.list_win = nil
	state.list_buf = nil

	local buf = get_or_create_buf(entry.path, entry.cwd or entry.key, entry.ft or config.default_ft)
	if state.win and vim.api.nvim_win_is_valid(state.win) then
		if state.active_path and state.active_path ~= entry.path then
			save_buf(state.buffers[state.active_path])
		end
		vim.api.nvim_win_set_buf(state.win, buf)
		if config.layout == "float" then
			pcall(
				vim.api.nvim_win_set_config,
				state.win,
				float_win_config(entry.cwd or entry.key, entry.ft or config.default_ft)
			)
		end
		vim.api.nvim_set_current_win(state.win)
	else
		state.win = open_window(buf, entry.cwd or entry.key, entry.ft or config.default_ft)
	end
	state.active_path = entry.path
	return buf, state.win
end

local function close_list_window()
	if state.list_win and vim.api.nvim_win_is_valid(state.list_win) then
		vim.api.nvim_win_close(state.list_win, true)
	end
	state.list_win = nil
	state.list_buf = nil
end

local function render_list_buffer(buf, items)
	local lines = {}
	for i, item in ipairs(items) do
		lines[i] = string.format("%2d. [%-10s] %s  (%d lines)", i, item.ft, item.cwd, item.lines)
	end
	vim.api.nvim_set_option_value("modifiable", true, { buf = buf })
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.api.nvim_set_option_value("modifiable", false, { buf = buf })
	state.list_items = items
end

--- Opens the interactive :ScratchList buffer to inspect and jump to saved scratches.
---@return integer? buf, integer? win
function M.open_list()
	local items = M.list()
	if #items == 0 then
		close_list_window()
		vim.notify("scratch.nvim: no saved scratches", vim.log.levels.INFO)
		return nil, nil
	end

	if state.list_win and vim.api.nvim_win_is_valid(state.list_win) then
		render_list_buffer(state.list_buf, items)
		vim.api.nvim_set_current_win(state.list_win)
		return state.list_buf, state.list_win
	end

	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
	vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = buf })
	vim.api.nvim_set_option_value("swapfile", false, { buf = buf })
	vim.api.nvim_set_option_value("filetype", "scratch-list", { buf = buf })
	pcall(vim.api.nvim_buf_set_name, buf, "scratch://list")

	render_list_buffer(buf, items)

	local cols = vim.o.columns
	local rows = vim.o.lines - vim.o.cmdheight
	local width = math.max(30, math.min(cols - 4, math.floor(cols * 0.75)))
	local height = math.max(3, math.min(rows - 4, math.max(#items + 1, 6), 18))
	local row = math.max(0, math.floor((rows - height) / 2))
	local col = math.max(0, math.floor((cols - width) / 2))

	local list_border = config.float_opts.border or "rounded"
	local list_win_cfg = {
		relative = "editor",
		width = width,
		height = height,
		row = row,
		col = col,
		style = "minimal",
		border = list_border,
	}
	if list_border ~= "none" and list_border ~= "" then
		list_win_cfg.title = " scratch.nvim — saved scratches (<CR> open, d delete, q close) "
		list_win_cfg.title_pos = "center"
	end

	local win = vim.api.nvim_open_win(buf, true, list_win_cfg)

	vim.api.nvim_set_option_value("cursorline", true, { win = win })
	state.list_buf = buf
	state.list_win = win

	local function jump_current()
		local line_nr = vim.api.nvim_win_get_cursor(win)[1]
		local item = state.list_items[line_nr]
		if item then
			M.open_entry(item)
		end
	end

	local function delete_current()
		local line_nr = vim.api.nvim_win_get_cursor(win)[1]
		local item = state.list_items[line_nr]
		if not item then
			return
		end
		M.clear_path(item.path)
		local remaining = M.list()
		if #remaining == 0 then
			close_list_window()
			vim.notify("scratch.nvim: no saved scratches", vim.log.levels.INFO)
		else
			render_list_buffer(buf, remaining)
			local next_line = math.min(line_nr, #remaining)
			vim.api.nvim_win_set_cursor(win, { next_line, 0 })
		end
	end

	local kopts = { buffer = buf, silent = true, nowait = true }
	vim.keymap.set("n", "<CR>", jump_current, kopts)
	vim.keymap.set("n", "d", delete_current, kopts)
	vim.keymap.set("n", "x", delete_current, kopts)
	vim.keymap.set("n", "q", close_list_window, kopts)
	vim.keymap.set("n", "<Esc>", close_list_window, kopts)

	return buf, win
end

--- Deletes a specific scratch file path and cleans up its buffer/manifest entry.
---@param path string
---@return boolean deleted
function M.clear_path(path)
	local deleted = false
	local buf = state.buffers[path]
	if buf and vim.api.nvim_buf_is_valid(buf) then
		vim.b[buf].scratch_cleared = true
	end

	if state.active_path == path then
		if state.win and vim.api.nvim_win_is_valid(state.win) then
			vim.api.nvim_win_close(state.win, true)
		end
		state.win = nil
		state.active_path = nil
	end

	if buf and vim.api.nvim_buf_is_valid(buf) then
		vim.api.nvim_buf_delete(buf, { force = true })
		deleted = true
	end
	state.buffers[path] = nil

	if vim.fn.filereadable(path) == 1 then
		vim.fn.delete(path)
		deleted = true
	end
	remove_manifest_entry(path)
	return deleted
end

--- Clears saved scratches.
--- Without args: clears all scratches for the current cwd.
--- With ft string: clears only that filetype for current cwd.
--- With { all = true }: clears all scratches across all projects.
---@param opts? string|table
---@return integer count
function M.clear(opts)
	local clear_all = type(opts) == "table" and opts.all == true
	local ft = type(opts) == "string" and opts ~= "" and opts or (type(opts) == "table" and opts.ft) or nil
	local cwd = normalize_cwd(vim.fn.getcwd())
	local count = 0

	if clear_all then
		local items = M.list()
		for _, item in ipairs(items) do
			if M.clear_path(item.path) then
				count = count + 1
			end
		end
		for p, _ in pairs(state.buffers) do
			if M.clear_path(p) then
				count = count + 1
			end
		end
		return count
	end

	if ft and ft ~= "" then
		local target = M.path_for_cwd(get_data_dir(), cwd, ft)
		if M.clear_path(target) then
			count = 1
		end
		return count
	end

	local prefix = M.project_key(cwd) .. "."
	local dir = get_data_dir()
	if vim.fn.isdirectory(dir) == 1 then
		for _, name in ipairs(vim.fn.readdir(dir)) do
			if name:sub(1, #prefix) == prefix then
				if M.clear_path(dir .. "/" .. name) then
					count = count + 1
				end
			end
		end
	end
	for p, _ in pairs(state.buffers) do
		local fname = vim.fn.fnamemodify(p, ":t")
		if fname:sub(1, #prefix) == prefix then
			if M.clear_path(p) then
				count = count + 1
			end
		end
	end
	return count
end

return M
