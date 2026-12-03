return {
  "folke/noice.nvim",
  opts = {
    presets = { lsp_doc_border = true },
    -- Fix :! shell commands not showing output.
    -- By default, noice.nvim captures shell output but doesn't display it.
    -- This routes shell stdout/stderr to the notify view so it's actually visible.
    routes = {
      {
        view = "notify",
        filter = {
          event = "msg_show",
          kind = { "shell_out", "shell_err" },
        },
      },
    },
  },
}
