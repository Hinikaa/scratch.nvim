-- Pure logic unit tests (no vim.api) -- runnable under lua5.1: lua5.1 test.lua
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path
local scratch = require("scratch")

local passed = 0
local function check(name, fn)
	fn()
	passed = passed + 1
	print(string.format("PASS [lua5.1] %s", name))
end

check("project_key is deterministic", function()
	local a = scratch.project_key("/home/user/project")
	local b = scratch.project_key("/home/user/project")
	assert(a == b, "expected identical keys for identical cwd")
	assert(a:match("^project%-[0-9a-f]+$"), "unexpected key format: " .. a)
end)

check("project_key distinguishes different projects with same basename", function()
	local a = scratch.project_key("/home/work/app")
	local b = scratch.project_key("/home/personal/app")
	assert(a ~= b, "expected different hashes for /home/work/app and /home/personal/app")
end)

check("project_key distinguishes percent vs slash paths", function()
	local a = scratch.project_key("/tmp/a/b")
	local b = scratch.project_key("/tmp/a%b")
	assert(a ~= b, "expected different hashes for /tmp/a/b and /tmp/a%b")
end)

check("project_key normalizes trailing slashes and handles root", function()
	local a = scratch.project_key("/home/user/repo/")
	local b = scratch.project_key("/home/user/repo")
	assert(a == b, "expected trailing slash normalization")

	local root = scratch.project_key("/")
	assert(root:match("^root%-[0-9a-f]+$"), "expected root slug, got: " .. root)
end)

check("project_key caps slug length for deep/long paths", function()
	local long_name = string.rep("very-long-segment-", 6)
	local key = scratch.project_key("/home/user/" .. long_name)
	assert(#key <= 50, "expected bounded key length, got " .. #key)
	assert(not key:find("[/\\:]"), "expected no path separators in key: " .. key)
end)

check("path_for_cwd maps filetypes to extensions without raw slashes", function()
	local md = scratch.path_for_cwd("/data/scratch", "/home/user/some/deep/project")
	assert(md:match("^/data/scratch/project%-[0-9a-f]+%.md$"), "unexpected md path: " .. md)

	local lua_p = scratch.path_for_cwd("/data/scratch/", "/home/user/some/deep/project", "lua")
	assert(lua_p:match("^/data/scratch/project%-[0-9a-f]+%.lua$"), "unexpected lua path: " .. lua_p)

	local py_p = scratch.path_for_cwd("/data/scratch", "/home/user/some/deep/project", "python")
	assert(py_p:match("%.py$"), "expected .py extension, got: " .. py_p)

	local rest = md:sub(#"/data/scratch/" + 1)
	assert(not rest:find("/"), "expected no raw slashes in filename: " .. rest)
end)

check("ft_to_ext and ext_to_ft round-trip common filetypes", function()
	assert(scratch.ft_to_ext("markdown") == "md")
	assert(scratch.ext_to_ft("md") == "markdown")
	assert(scratch.ft_to_ext("python") == "py")
	assert(scratch.ext_to_ft("py") == "python")
	assert(scratch.ft_to_ext("lua") == "lua")
	assert(scratch.ext_to_ft("lua") == "lua")
	assert(scratch.ft_to_ext("rust") == "rs")
	assert(scratch.ext_to_ft("rs") == "rust")
end)

check("normalize_config preserves defaults and deep-merges float_opts", function()
	local def = scratch.normalize_config()
	assert(def.layout == "split")
	assert(def.float_opts.width == 0.8)
	assert(def.float_opts.height == 0.8)
	assert(def.float_opts.border == "rounded")
	assert(def.auto_save == true)
	assert(def.default_ft == "markdown")

	local custom = scratch.normalize_config({
		layout = "float",
		float_opts = { border = "single" },
		default_ft = "lua",
		data_dir = "/tmp/my-scratch/",
	})
	assert(custom.layout == "float")
	assert(custom.float_opts.border == "single")
	assert(custom.float_opts.width == 0.8, "expected partial float_opts merge to preserve width")
	assert(custom.default_ft == "lua")
	assert(custom.data_dir == "/tmp/my-scratch")
end)

check("normalize_config rejects invalid layout or bad option types", function()
	local ok1 = pcall(scratch.normalize_config, { layout = "invalid" })
	assert(not ok1, "expected error on invalid layout")

	local ok2 = pcall(scratch.normalize_config, { float_opts = { width = -1 } })
	assert(not ok2, "expected error on non-positive float width")

	local ok3 = pcall(scratch.normalize_config, { default_ft = "" })
	assert(not ok3, "expected error on empty default_ft")
end)

print(string.format("ok (%d/%d tests passed)", passed, passed))
