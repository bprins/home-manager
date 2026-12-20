return {
  -- no LaTeX in my markdown; avoids needing the latex parser and utftex/latex2text
  { "MeanderingProgrammer/render-markdown.nvim", opts = { latex = { enabled = false } } },
}
