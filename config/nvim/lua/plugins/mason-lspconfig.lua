return {
    "williamboman/mason-lspconfig.nvim",
    dependencies = {
        "williamboman/mason.nvim",
        "neovim/nvim-lspconfig", -- Configure capabilities and servers before automatic enablement.
    },
    opts = {
        ensure_installed = {},
        -- Bun owns these four servers. Keep ts_ls disabled even if previously installed.
        automatic_enable = { exclude = { "html", "cssls", "jsonls", "pyright", "ts_ls" } },
    },
}
