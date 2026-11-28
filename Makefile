.PHONY: test test-lua test-nvim

test: test-lua test-nvim

test-lua:
	lua5.1 test.lua

test-nvim:
	nvim --headless -u NONE -c "set rtp+=." -l test_nvim.lua
