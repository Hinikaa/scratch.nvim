local M = {}

local VALID_LAYOUTS = {
	float = true,
	vsplit = true,
	split = true,
	tab = true,
}

function M.check()
	vim.health.start("scratch.nvim")

	if vim.fn.has("nvim-0.9") == 1 then
		vim.health.ok("Neovim >= 0.9 detected")
	else
		vim.health.warn("Neovim < 0.9 detected; floating window titles require 0.9+")
	end

	local ok, scratch = pcall(require, "scratch")
	if not ok then
		vim.health.error("Failed to require('scratch'): " .. tostring(scratch))
		return
	end

	local cfg = scratch.get_config()

	if VALID_LAYOUTS[cfg.layout] then
		vim.health.ok(string.format("layout = %q", cfg.layout))
	else
		vim.health.error(string.format("Invalid layout %q (expected float, vsplit, split, or tab)", tostring(cfg.layout)))
	end

	if type(cfg.default_ft) == "string" and cfg.default_ft ~= "" then
		vim.health.ok(string.format("default_ft = %q", cfg.default_ft))
	else
		vim.health.error("default_ft must be a non-empty string")
	end

	vim.health.info(string.format("auto_save = %s", tostring(cfg.auto_save)))

	local data_dir = cfg.data_dir
	if not data_dir or data_dir == "" then
		vim.health.error("data_dir could not be resolved")
		return
	end

	if vim.fn.isdirectory(data_dir) == 1 then
		if vim.fn.filewritable(data_dir) == 2 then
			local items = scratch.list()
			vim.health.ok(string.format("data_dir exists and is writable: %s (%d saved)", data_dir, #items))
		else
			vim.health.error(string.format("data_dir is not writable: %s", data_dir))
		end
	else
		local parent = vim.fn.fnamemodify(data_dir, ":h")
		if vim.fn.filewritable(parent) == 2 then
			vim.health.ok(string.format("data_dir will be created on first save: %s", data_dir))
		else
			vim.health.warn(string.format("data_dir does not exist yet and parent may not be writable: %s", data_dir))
		end
	end
end

return M
