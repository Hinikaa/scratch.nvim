if vim.g.loaded_scratch then
	return
end
vim.g.loaded_scratch = true

vim.api.nvim_create_user_command("Scratch", function(opts)
	local ft = opts.args ~= "" and opts.args or nil
	require("scratch").toggle(ft)
end, {
	nargs = "?",
	complete = "filetype",
	desc = "Toggle per-project scratch buffer (optional filetype)",
})

vim.api.nvim_create_user_command("ScratchList", function()
	require("scratch").open_list()
end, {
	nargs = 0,
	desc = "List and jump to saved project scratches",
})

vim.api.nvim_create_user_command("ScratchClear", function(opts)
	local scratch = require("scratch")
	local count
	if opts.bang then
		count = scratch.clear({ all = true })
	else
		local ft = opts.args ~= "" and opts.args or nil
		count = scratch.clear(ft)
	end
	if count > 0 then
		vim.notify(
			string.format("scratch.nvim: cleared %d scratch file%s", count, count == 1 and "" or "s"),
			vim.log.levels.INFO
		)
	else
		vim.notify("scratch.nvim: no matching scratch files to clear", vim.log.levels.INFO)
	end
end, {
	nargs = "?",
	bang = true,
	complete = "filetype",
	desc = "Clear saved scratch buffer(s) for current project (! clears all)",
})
