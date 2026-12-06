---
layout: home

hero:
  name: "lstrip"
  text: "Flexible comment stripping for Luau"
  tagline: A CLI tool with flexible options for removing comments from Luau code.
  actions:
    - theme: brand
      text: Getting Started
      link: /getting-started

features:
  - title: Lossless CST Parsing
    details: Powered by Lute's @std/syntax parser. Strips comments cleanly while keeping strings, multiline blocks, and --!strict / --!native directives 100% intact.
  - title: Zero-Setup CLI
    details: No bloated bundler configs. Install in seconds via Rokit, run lstrip init, and clean your entire codebase with a single lstrip build.
  - title: Safe In-Place & Build Modes
    details: Safely overwrite src in-place before commits or output to dist for releases, complete with path-overlap protection and glob exclusions.
---

## When to Use

- **Public Library Releases:** Remove internal notes and dev tags (`TODO`, `FIXME`, `DEBUG`) while preserving public documentation (`---`) and license headers.
- **Prevent Internal Info Leaks:** Purge sensitive developer notes from specific modules (e.g., anti-cheat or server logic) using path-based `[[overrides]]`.
- ~~Erase all traces of AI-written code.~~



