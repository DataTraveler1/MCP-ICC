# Standalone Package Notes

This folder is meant to work as a standalone `MCP-ICC` community demo add-on.

If you publish or share only the add-on, copy the contents of this `package` folder into a folder named `MCP-ICC`:

```text
MCP-ICC/
  README.md
  STEP-BY-STEP.md
  CODEX-MCP-SETUP.md
  CHANGELOG.md
  LICENSE
  STANDALONE-PACKAGE.md
  AWESOME-ENTRY.md
  token.example.txt
  .gitignore
  .gitattributes
  scripts/
  prompts/
  screenshots/
```

Do not include:

- `token.txt`
- real PSU app tokens
- raw `Authorization` headers
- local validation output
- lab authentication material
- production environment details

This add-on is self-contained. It does not require any separate author workspace or lab tooling.

This package is MIT licensed. See `LICENSE`.
