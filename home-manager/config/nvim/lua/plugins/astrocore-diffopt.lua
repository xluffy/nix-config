-- Neovim 0.13 returns `vim.opt.diffopt:get()` as a map. AstroNvim appends list
-- items to that map, and Neovim rejects the mixed table. Set diffopt as a string.
---@type LazySpec
return {
  "AstroNvim/astrocore",
  opts = function(_, opts)
    opts.options.opt.diffopt = vim.o.diffopt:gsub(",?linematch:%d+", "") .. ",algorithm:histogram,linematch:60"
  end,
}
