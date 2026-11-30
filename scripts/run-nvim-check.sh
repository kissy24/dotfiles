#!/bin/bash
set -euo pipefail

# Usage: run-nvim-check.sh 'Lua assertions or setup code' [Neovim arguments...]
check=${1:?Lua check is required}
shift

# :lua errors followed by :qa normally leave Neovim with status 0.
# Catch check errors and explicitly propagate failure to the shell. Do not use
# v:errmsg: plugins can leave a stale error there even after handling it.
DOTFILES_NVIM_CHECK="$check" nvim --headless "$@" --cmd 'lua
local ns = vim.api.nvim_create_namespace("dotfiles-startup-errors")
local errors = {}
vim.ui_attach(ns, {ext_messages = true}, function(event, kind, content)
    if event == "msg_show" and (kind == "emsg" or kind == "lua_error" or kind == "echoerr" or kind == "rpc_error") then
        local parts = {}
        for _, chunk in ipairs(content) do table.insert(parts, chunk[2]) end
        table.insert(errors, table.concat(parts))
    end
end)
_G.dotfiles_check_startup = function()
    vim.ui_detach(ns)
    assert(#errors == 0, table.concat(errors, "\n"))
end
' -c 'lua
local ok, err = xpcall(function()
    dotfiles_check_startup()
    local check = assert(loadstring(vim.env.DOTFILES_NVIM_CHECK))
    check()
end, debug.traceback)
if not ok then
    vim.api.nvim_err_writeln(err)
    vim.cmd("cquit 1")
end
' -c 'qa!'
