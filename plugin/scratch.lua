if vim.g.loaded_scratch then
	return
end
vim.g.loaded_scratch = true

vim.api.nvim_create_user_command("Scratch", function()
	require("scratch").toggle()
end, { desc = "Toggle a per-project scratch buffer" })
