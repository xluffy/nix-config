-- Ayu Dark (https://ayutheme.com/). The same theme as pi and Zed.

---@type LazySpec
return {
  {
    "Shatur/neovim-ayu",
    lazy = false,
    priority = 1000,
    opts = { mirage = false },
    config = function(_, opts) require("ayu").setup(opts) end,
  },
  {
    "AstroNvim/astroui",
    ---@type AstroUIOpts
    opts = { colorscheme = "ayu-dark" },
  },
}
