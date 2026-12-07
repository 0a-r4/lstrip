---
layout: home

hero:
  name: "lstrip"
  text: "Flexible comment stripping for Luau"
  tagline: A configurable CLI tool for selectively removing comments from Luau code.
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

## What is lstrip?

lstrip is a CLI tool for removing comments from Luau code.

Unlike traditional comment strippers, lstrip lets you selectively remove comments using configurable rules, giving you fine-grained control over what gets removed and what stays.

(You can also use it as a regular comment stripper if that's all you need.)

## When to Use

- **Public Library Releases:** Remove internal notes and dev tags (`TODO`, `FIXME`, `DEBUG`) while preserving public documentation (`---`) and license headers.
- **Prevent Internal Info Leaks:** Purge sensitive developer notes from specific modules (e.g., anti-cheat or server logic) using path-based `[[overrides]]`.
- ~~Erase all traces of AI-written code.~~



