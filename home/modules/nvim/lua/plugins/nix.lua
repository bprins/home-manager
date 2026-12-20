return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        -- otherwise nil asks "Fetch flake inputs now?" on every flake it opens
        nil_ls = { settings = { ["nil"] = { nix = { flake = { autoArchive = true } } } } },
      },
    },
  },
}
