local M = {}

--- Maps a project's cwd to a deterministic scratch-file path under the
--- given data directory. Pure string logic, no vim.api -- kept separate
--- so it's testable without a running Neovim instance.
---@param data_dir string
---@param cwd string
function M.path_for_cwd(data_dir, cwd)
	-- Slashes can't appear in a filename, so encode the whole path into
	-- one safe component rather than trying to mirror the directory tree.
	local safe = cwd:gsub("[/\\:]", "%%")
	return data_dir .. "/scratch/" .. safe .. ".md"
end

local state = { buf = nil, win = nil, path = nil }

local function ensure_dir(path)
	local dir = vim.fn.fnamemodify(path, ":h")
	if vim.fn.isdirectory(dir) == 0 then
		vim.fn.mkdir(dir, "p")
	end
end

local function save()
	if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then
		return
	end
	local lines = vim.api.nvim_buf_get_lines(state.buf, 0, -1, false)
	ensure_dir(state.path)
	vim.fn.writefile(lines, state.path)
end

local function open()
	state.path = M.path_for_cwd(vim.fn.stdpath("data"), vim.fn.getcwd())

	if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then
		state.buf = vim.api.nvim_create_buf(false, false)
		vim.api.nvim_set_option_value("buftype", "acwrite", { buf = state.buf })
		vim.api.nvim_set_option_value("filetype", "markdown", { buf = state.buf })
		vim.api.nvim_buf_set_name(state.buf, "scratch://" .. vim.fn.getcwd())

		if vim.fn.filereadable(state.path) == 1 then
			local lines = vim.fn.readfile(state.path)
			vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
		end

		vim.api.nvim_create_autocmd("BufWriteCmd", {
			buffer = state.buf,
			callback = function()
				save()
				vim.api.nvim_set_option_value("modified", false, { buf = state.buf })
			end,
		})
	end

	vim.cmd("botright split")
	state.win = vim.api.nvim_get_current_win()
	vim.api.nvim_win_set_buf(state.win, state.buf)
	vim.api.nvim_win_set_height(state.win, 12)
end

local function close()
	save()
	if state.win and vim.api.nvim_win_is_valid(state.win) then
		vim.api.nvim_win_close(state.win, true)
	end
	state.win = nil
end

function M.toggle()
	if state.win and vim.api.nvim_win_is_valid(state.win) then
		close()
	else
		open()
	end
end

return M
