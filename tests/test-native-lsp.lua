local name = assert(vim.env.DOTFILES_TEST_LSP)
local client
assert(vim.wait(30000, function()
    client = vim.lsp.get_clients({ bufnr = 0, name = name })[1]
    return client and client.initialized
end, 50), name .. " did not initialize and attach to " .. vim.api.nvim_buf_get_name(0))
assert(#vim.lsp.get_clients({ bufnr = 0, name = name }) == 1, name .. " started more than once")
local command = client.config.cmd[1]
local mason_bin = vim.fn.stdpath("data") .. "/mason/bin/" .. vim.fs.basename(command)
local executable = assert(vim.uv.fs_realpath(vim.fn.exepath(command)), name .. " command is unavailable")
assert(executable == vim.uv.fs_realpath(mason_bin), name .. " is not using the Mason installation")
local root = vim.uv.fs_realpath(assert(client.config.root_dir))
assert(root == vim.uv.fs_realpath(vim.env.DOTFILES_TEST_PROJECT), name .. " attached to unexpected workspace")
local result, err = client:request_sync("textDocument/documentSymbol", {
    textDocument = { uri = vim.uri_from_bufnr(0) },
}, 30000, 0)
assert(result and not result.err, name .. ": " .. vim.inspect(result or err))
assert(type(result.result) == "table" and #result.result > 0, name .. " returned no fixture symbols")
