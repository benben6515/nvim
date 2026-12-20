-- pyright: notebook cells routinely end in a bare expression to display a value
return {
  settings = {
    python = {
      analysis = {
        diagnosticSeverityOverrides = { reportUnusedExpression = "none" },
      },
    },
  },
}
