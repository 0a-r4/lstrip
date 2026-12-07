<div align="center">
  <img src="./assets/icon.webp" alt="Logo" width="120" height="120">
  <h1>lstrip</h1>
  <p>A configurable CLI tool for selectively removing comments from Luau code.</p>
</div>

## What is lstrip?

lstrip is a CLI tool for removing comments from Luau code.

Unlike traditional comment strippers, lstrip lets you selectively remove comments using configurable rules, giving you fine-grained control over what gets removed and what stays.

(You can also use it as a regular comment stripper if that's all you need.)

## When to Use

- **Public Library Releases:** Remove internal notes and dev tags (`TODO`, `FIXME`, `DEBUG`) while preserving public documentation (`---`) and license headers.
- **Prevent Internal Info Leaks:** Purge sensitive developer notes from specific modules (e.g., anti-cheat or server logic) using path-based `[[overrides]]`.
- ~~Erase all traces of AI-written code.~~

## Installation

```bash
rokit add 0a-r4/lstrip
```

## Quick Start

1. Generate a default `lstrip.toml` in your project root:

```bash
lstrip init
```

2. Strip comments and build output files:

```bash
lstrip build
```

### CLI Flags

| Flag | Short | Description |
| --- | --- | --- |
| `--config <path>` | `-c` | Specify config file path (default: `lstrip.toml`) |
| `--dry-run` |  | Preview summary without writing files to `out_dir` |
| `--help` | `-h` | Show help message |
| `--version` | `-v` | Show version information |

## Documentation

Read the docs at [https://0a-r4.github.io/lstrip](https://0a-r4.github.io/lstrip).