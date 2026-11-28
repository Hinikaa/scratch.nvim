-- Headless Neovim integration tests:
-- nvim --headless -u NONE -c "set rtp+=." -l test_nvim.lua
local repo_root = vim.fn.getcwd()
vim.opt.rtp:prepend(repo_root)
vim.cmd("runtime! plugin/scratch.lua")

local scratch = require("scratch")

local notifications = {}
vim.notify = function(msg, level)
	table.insert(notifications, { msg = tostring(msg), level = level })
end

local tmp_root = vim.fn.tempname()
vim.fn.mkdir(tmp_root, "p")
local data_dir = tmp_root .. "/data"
local proj_a = tmp_root .. "/proj-a"
local proj_b = tmp_root .. "/proj-b"
vim.fn.mkdir(proj_a, "p")
vim.fn.mkdir(proj_b, "p")

local passed = 0
local function check(name, fn)
	local ok, err = xpcall(fn, debug.traceback)
	if not ok then
		vim.fn.delete(tmp_root, "rf")
		error(string.format("FAIL [nvim] %s:\n%s", name, tostring(err)))
	end
	passed = passed + 1
	io.write(string.format("PASS [nvim] %s\n", name))
	io.flush()
end

check("commands registered and plugin works with zero setup() call", function()
	assert(vim.fn.exists(":Scratch") == 2, ":Scratch command missing")
	assert(vim.fn.exists(":ScratchList") == 2, ":ScratchList command missing")
	assert(vim.fn.exists(":ScratchClear") == 2, ":ScratchClear command missing")

	local cfg = scratch.get_config()
	assert(cfg.layout == "split", "expected default layout split")
	assert(cfg.default_ft == "markdown", "expected default_ft markdown")
	assert(cfg.auto_save == true, "expected default auto_save true")
	assert(type(cfg.data_dir) == "string" and cfg.data_dir:match("scratch$"), "expected default stdpath data_dir")
end)

check("zero-setup toggle opens, writes, and saves on close", function()
	-- Isolate XDG_DATA_HOME? Better: test zero-setup open/close with a clean temp cwd
	-- without polluting user's ~/.local/share by clearing afterwards.
	vim.api.nvim_set_current_dir(proj_a)
	vim.cmd("Scratch")
	local win = vim.api.nvim_get_current_win()
	local buf = vim.api.nvim_get_current_buf()
	assert(vim.bo[buf].filetype == "markdown", "expected default markdown ft")
	assert(vim.bo[buf].buftype == "acwrite", "expected acwrite buftype")
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "# zero setup note" })
	vim.cmd("Scratch")
	assert(not vim.api.nvim_win_is_valid(win), "expected toggle to close window")
	-- Clean up zero-setup scratch from default stdpath
	vim.cmd("ScratchClear")
end)

check("setup() configures layouts, float_opts, data_dir, and auto_save", function()
	scratch.setup({
		layout = "float",
		float_opts = { width = 0.7, height = 0.6, border = "rounded" },
		data_dir = data_dir,
		auto_save = true,
		default_ft = "markdown",
	})

	vim.api.nvim_set_current_dir(proj_a)
	vim.cmd("Scratch")
	local float_win = vim.api.nvim_get_current_win()
	local wcfg = vim.api.nvim_win_get_config(float_win)
	assert(wcfg.relative == "editor", "expected floating window layout")
	vim.cmd("Scratch")

	scratch.setup({ layout = "vsplit", data_dir = data_dir })
	vim.cmd("Scratch")
	local vsplit_win = vim.api.nvim_get_current_win()
	assert(vim.api.nvim_win_get_config(vsplit_win).relative == "", "expected non-floating vsplit")
	vim.cmd("Scratch")

	scratch.setup({ layout = "tab", data_dir = data_dir })
	local tabs_before = #vim.api.nvim_list_tabpages()
	vim.cmd("Scratch")
	assert(#vim.api.nvim_list_tabpages() == tabs_before + 1, "expected tab layout to open new tab")
	vim.cmd("Scratch")

	scratch.setup({
		layout = "split",
		data_dir = data_dir,
		auto_save = true,
		default_ft = "markdown",
	})
end)

check("project key hashing and cross-process persistence", function()
	vim.api.nvim_set_current_dir(proj_a)
	local expected_path = scratch.path_for_cwd(data_dir, proj_a, "markdown")
	local other_path = scratch.path_for_cwd(data_dir, proj_b, "markdown")
	assert(expected_path ~= other_path, "expected distinct paths for proj_a and proj_b")

	vim.cmd("Scratch")
	local buf = vim.api.nvim_get_current_buf()
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "# Project A", "- persisted across nvim processes" })
	-- Trigger BufLeave auto_save by switching to previous window
	vim.cmd("wincmd p")
	assert(vim.fn.filereadable(expected_path) == 1, "expected auto_save on BufLeave to write file")
	vim.cmd("Scratch")

	-- Verify persistence in a brand-new child Neovim process
	local script = string.format(
		[[
			vim.opt.rtp:prepend(%q)
			vim.cmd("runtime! plugin/scratch.lua")
			require("scratch").setup({ data_dir = %q })
			vim.api.nvim_set_current_dir(%q)
			vim.cmd("Scratch")
			local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
			assert(lines[1] == "# Project A", "line 1 mismatch: " .. tostring(lines[1]))
			assert(lines[2] == "- persisted across nvim processes", "line 2 mismatch")
		]],
		repo_root,
		data_dir,
		proj_a
	)
	local out = vim.fn.system({ "nvim", "--headless", "-u", "NONE", "-c", "lua " .. script, "-c", "qa!" })
	assert(vim.v.shell_error == 0, "fresh nvim persistence check failed: " .. tostring(out))
end)

check("filetype switching with :Scratch [filetype]", function()
	vim.api.nvim_set_current_dir(proj_a)
	vim.cmd("Scratch")
	local md_buf = vim.api.nvim_get_current_buf()
	assert(vim.bo[md_buf].filetype == "markdown")

	-- Switch directly to lua while scratch window is open
	vim.cmd("Scratch lua")
	local lua_buf = vim.api.nvim_get_current_buf()
	assert(lua_buf ~= md_buf, "expected separate buffer for lua filetype")
	assert(vim.bo[lua_buf].filetype == "lua", "expected filetype=lua")
	vim.api.nvim_buf_set_lines(lua_buf, 0, -1, false, { "local x = 42", "return x" })

	-- Switch back to markdown without closing window
	vim.cmd("Scratch markdown")
	local back_buf = vim.api.nvim_get_current_buf()
	assert(vim.bo[back_buf].filetype == "markdown", "expected switch back to markdown")
	assert(vim.api.nvim_buf_get_lines(back_buf, 0, 1, false)[1] == "# Project A")

	-- Toggle closed, then reopen lua directly
	vim.cmd("Scratch")
	vim.cmd("Scratch lua")
	local reopened_lua = vim.api.nvim_get_current_buf()
	assert(vim.bo[reopened_lua].filetype == "lua")
	assert(vim.api.nvim_buf_get_lines(reopened_lua, 0, -1, false)[1] == "local x = 42")
	vim.cmd("Scratch")
end)

check(":ScratchList lists multiple projects and jumps on <CR>", function()
	-- Create a scratch in proj_b as well
	vim.api.nvim_set_current_dir(proj_b)
	vim.cmd("Scratch python")
	vim.api.nvim_buf_set_lines(0, 0, -1, false, { "print('hello from proj_b')" })
	vim.cmd("Scratch")

	-- Switch back to proj_a and run :ScratchList
	vim.api.nvim_set_current_dir(proj_a)
	local items = scratch.list()
	assert(#items == 3, "expected 3 saved scratches (proj_a md, proj_a lua, proj_b py), got " .. #items)

	vim.cmd("ScratchList")
	local list_buf = vim.api.nvim_get_current_buf()
	assert(vim.bo[list_buf].filetype == "scratch-list", "expected scratch-list buffer")
	local list_lines = vim.api.nvim_buf_get_lines(list_buf, 0, -1, false)
	assert(#list_lines == 3, "expected 3 lines in :ScratchList buffer")

	-- Find proj_b python line and jump via <CR>
	local target_line = nil
	for i, ln in ipairs(list_lines) do
		if ln:find("python", 1, true) and ln:find("proj%-b") then
			target_line = i
			break
		end
	end
	assert(target_line ~= nil, "expected proj_b python entry in :ScratchList")
	vim.api.nvim_win_set_cursor(0, { target_line, 0 })
	local cr = vim.api.nvim_replace_termcodes("<CR>", true, false, true)
	vim.api.nvim_feedkeys(cr, "x", false)

	local jumped_buf = vim.api.nvim_get_current_buf()
	assert(vim.bo[jumped_buf].filetype == "python", "expected jump to open python scratch")
	assert(vim.api.nvim_buf_get_lines(jumped_buf, 0, 1, false)[1] == "print('hello from proj_b')")
	vim.cmd("Scratch")
end)

check(":ScratchClear removes current project or all scratches", function()
	vim.api.nvim_set_current_dir(proj_a)
	vim.cmd("ScratchClear lua")
	assert(vim.fn.filereadable(scratch.path_for_cwd(data_dir, proj_a, "lua")) == 0, "expected lua scratch deleted")
	assert(vim.fn.filereadable(scratch.path_for_cwd(data_dir, proj_a, "markdown")) == 1, "expected md scratch kept")

	vim.cmd("ScratchClear")
	assert(vim.fn.filereadable(scratch.path_for_cwd(data_dir, proj_a, "markdown")) == 0, "expected proj_a md deleted")
	assert(#scratch.list() == 1, "expected only proj_b scratch left")

	vim.cmd("ScratchClear!")
	assert(#scratch.list() == 0, "expected all scratches cleared by :ScratchClear!")
	assert(#notifications > 0, "expected :ScratchClear to emit notifications")

	-- Running :ScratchList when empty should notify cleanly without opening a window
	local prev_n = #notifications
	vim.cmd("ScratchList")
	assert(#notifications > prev_n and notifications[#notifications].msg:find("no saved scratches", 1, true))
end)

check(":checkhealth scratch runs cleanly", function()
	vim.cmd("checkhealth scratch")
	local health_buf = nil
	vim.wait(500, function()
		for _, b in ipairs(vim.api.nvim_list_bufs()) do
			if vim.api.nvim_buf_is_valid(b) and vim.bo[b].filetype == "checkhealth" then
				local lines = vim.api.nvim_buf_get_lines(b, 0, -1, false)
				if table.concat(lines, "\n"):find("scratch.nvim", 1, true) then
					health_buf = b
					return true
				end
			end
		end
		return false
	end)
	assert(health_buf ~= nil, "expected checkhealth buffer for scratch.nvim")
	local joined = table.concat(vim.api.nvim_buf_get_lines(health_buf, 0, -1, false), "\n")
	assert(joined:find("scratch.nvim", 1, true), "expected healthcheck header")
	assert(not joined:find("ERROR", 1, true), "unexpected ERROR in healthcheck:\n" .. joined)
	io.write("\n")
	io.flush()
end)

check("Vimdoc doc/scratch.txt generates valid helptags", function()
	local doc_tmp = tmp_root .. "/doc"
	vim.fn.mkdir(doc_tmp, "p")
	vim.fn.writefile(vim.fn.readfile(repo_root .. "/doc/scratch.txt"), doc_tmp .. "/scratch.txt")
	vim.cmd("helptags " .. vim.fn.fnameescape(doc_tmp))
	assert(vim.fn.filereadable(doc_tmp .. "/tags") == 1, "expected helptags to generate tags file")
end)

vim.fn.delete(tmp_root, "rf")
io.write(string.format("ok (%d/%d nvim integration tests passed)\n", passed, passed))
io.flush()
