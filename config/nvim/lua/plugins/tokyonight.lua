return {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    config = function()
        require("tokyonight").setup({
            style = "night",
            transparent = true,
            styles = { floats = "transparent", sidebars = "transparent" },
            on_highlights = function(highlights, colors)
                highlights.OilFloat = { fg = colors.fg, bg = colors.bg_dark }
                highlights.OilFloatBorder = { fg = colors.dark5, bg = colors.bg_dark }
                highlights.OilFloatTitle = { fg = colors.cyan, bg = colors.bg_dark, bold = true }
                highlights.RenderMarkdownBullet = { fg = colors.fg_dark }
                highlights.RenderMarkdownTableHead = { fg = colors.cyan, bold = true }
                highlights.RenderMarkdownTableRow = { fg = colors.dark5 }
                highlights.RenderMarkdownCursorLine = { bg = colors.bg_highlight }
                highlights.RenderMarkdownCursorLineNr = { fg = colors.cyan, bold = true }
                highlights.RenderMarkdownUnchecked = { fg = colors.yellow, bold = true }
                highlights.RenderMarkdownChecked = { fg = colors.green, bold = true }
                highlights.RenderMarkdownCheckedText = { fg = colors.fg_dark }
                highlights["@markup.list.unchecked.markdown"] = { fg = colors.yellow, bold = true }
                highlights["@markup.list.checked.markdown"] = { fg = colors.green, bold = true }
                local headings = {
                    colors.cyan, colors.blue, colors.teal,
                    colors.orange, colors.magenta, colors.fg,
                }
                for level, color in ipairs(headings) do
                    highlights["@markup.heading." .. level .. ".markdown"] = { fg = color, bold = true }
                    highlights["RenderMarkdownH" .. level] = { fg = color, bold = true }
                    highlights["RenderMarkdownH" .. level .. "Bg"] = {
                        fg = color, bold = true, bg = level <= 2 and colors.bg_dark or "NONE",
                    }
                end
            end,
        })

        vim.cmd.colorscheme("tokyonight-night")
    end,
}
