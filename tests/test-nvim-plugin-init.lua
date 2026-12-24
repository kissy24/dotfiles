-- Verify that splitting plugin specs preserves startup configuration and dependencies.
assert(vim.fn.exists(":Lazy") == 2, "Lazy command is unavailable")
assert(vim.g.colors_name == "tokyonight-night", "Tokyo Night did not initialize")
assert(not vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg, "Editor background must stay transparent")
assert(package.loaded["gitsigns"], "Gitsigns did not initialize")
assert(require("mason").has_setup, "Mason did not initialize")
assert(require("mason.settings").current.ui.icons.package_installed == "✓", "Mason options were lost")

local mason_lsp = require("mason-lspconfig.settings").current
assert(vim.tbl_contains(mason_lsp.automatic_enable.exclude, "ts_ls"), "Mason must skip existing ts_ls installations")
assert(vim.deep_equal(mason_lsp.ensure_installed, {}), "Editor startup must not install language servers")
local lsp = vim.lsp.config
for _, server in ipairs({ "lua_ls", "marksman", "gopls" }) do
    assert(vim.lsp.is_enabled(server), server .. " was not enabled by Mason")
end
assert(lsp.lua_ls.settings.Lua.diagnostics.globals[1] == "vim", "Lua LSP settings were lost")
assert(lsp.gopls.settings.gopls.staticcheck, "Go LSP settings were lost")
assert(vim.lsp.protocol.make_client_capabilities().textDocument.completion.completionItem.snippetSupport,
    "LSP completion capabilities were lost")
for _, name in ipairs({ "html", "cssls", "jsonls", "pyright" }) do
    assert(vim.tbl_contains(mason_lsp.automatic_enable.exclude, name), name .. " is already managed by Bun")
    assert(lsp[name].cmd[1] == "bun", name .. " no longer uses Bun")
    assert(vim.lsp.is_enabled(name), name .. " was not enabled")
end
assert(#vim.api.nvim_get_autocmds({ event = "LspAttach" }) > 0, "LSP attach handler was lost")

local plugins = require("lazy.core.config").plugins
for _, name in ipairs({ "nvim-cmp", "cmp-buffer", "cmp-path", "cmp-cmdline", "cmp-nvim-lsp",
    "fidget.nvim", "git-blame.nvim" }) do
    assert(not plugins[name], name .. " must not be installed")
end
assert(not plugins["lazygit.nvim"]._.loaded, "LazyGit should remain lazy-loaded")
assert(vim.fn.exists(":LazyGit") == 2, "LazyGit command was not registered")
assert(vim.fn.maparg("<leader>lg", "n") ~= "", "LazyGit mapping was lost")
assert(not plugins["telescope.nvim"]._.loaded, "Telescope should remain lazy-loaded")
assert(vim.fn.exists(":Telescope") == 2, "Telescope command was not registered")
for _, key in ipairs({ "<leader>ff", "<leader>fg", "<leader>fb", "<leader>fh", "<leader>fk", "<leader>fr" }) do
    assert(vim.fn.maparg(key, "n", false, true).desc, "Search mapping needs a description: " .. key)
end
for _, key in ipairs({ "ff", "fg", "fb", "fn" }) do
    assert(vim.fn.maparg(key, "n") == "", "Search must not replace native f motion: " .. key)
end

print("Neovim plugin initialization tests passed.")
