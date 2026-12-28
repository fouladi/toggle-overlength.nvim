.PHONY: test

test:
	nvim --headless -u NONE --cmd "set rtp+=." -l tests/run.lua
