-- Leave notes in the Obsidian vault to obsidian.nvim's own UI rendering.
local obsidian_vault = vim.fn.expand("~/Library/Mobile Documents/iCloud~md~obsidian/Documents/notes")

return {
    'MeanderingProgrammer/render-markdown.nvim',
    ft = { "markdown" },
    opts = {
        ignore = function(buf)
            return vim.startswith(vim.api.nvim_buf_get_name(buf), obsidian_vault)
        end,
    },
}
