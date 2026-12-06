<div align="center">
  <img src="./assets/icon.webp" alt="Logo" width="120" height="120">
  <h1>lstrip</h1>
  <p>A CLI tool with flexible options for removing comments from Luau code.</p>
</div>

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

See the full documentation at [https://0a-r4.github.io/lstrip/](https://0a-r4.github.io/lstrip/).
