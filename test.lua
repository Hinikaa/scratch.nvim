-- Pure logic only (no vim.api) -- runnable under lua5.1: lua5.1 test.lua
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path
local scratch = require("scratch")

local function test_path_is_deterministic()
	local a = scratch.path_for_cwd("/home/user/.data", "/home/user/project")
	local b = scratch.path_for_cwd("/home/user/.data", "/home/user/project")
	assert(a == b, "expected the same cwd to always map to the same path")
end

local function test_different_projects_get_different_paths()
	local a = scratch.path_for_cwd("/home/user/.data", "/home/user/project-a")
	local b = scratch.path_for_cwd("/home/user/.data", "/home/user/project-b")
	assert(a ~= b, "expected different projects to map to different scratch files")
end

local function test_path_has_no_slashes_beyond_the_data_dir_prefix()
	local path = scratch.path_for_cwd("/data", "/home/user/some/deep/project")
	local rest = path:sub(#"/data/scratch/" + 1)
	assert(not rest:find("/"), "expected the encoded cwd component to contain no raw slashes: " .. rest)
end

test_path_is_deterministic()
test_different_projects_get_different_paths()
test_path_has_no_slashes_beyond_the_data_dir_prefix()

print("ok")
