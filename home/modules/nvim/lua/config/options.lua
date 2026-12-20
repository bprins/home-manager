-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- docker_compose_language_service only attaches to this filetype, which nothing sets by default
vim.filetype.add({
  pattern = {
    ["docker%-compose[%w.-]*%.ya?ml"] = "yaml.docker-compose",
    ["compose[%w.-]*%.ya?ml"] = "yaml.docker-compose",
  },
})
vim.treesitter.language.register("yaml", "yaml.docker-compose")
