<div align="center">
  <img src="./assets/icon.webp" alt="Logo" width="120" height="120">
  <h1>Luau Strip (<code>lstrip</code>)</h1>
  <p>A Luau-only comment stripper CLI tool powered by the Lute runtime</p>
</div>

## Installation

```bash
rokit add 0a-r4/luau-strip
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
| `--dry-run` | - | Preview summary without writing files to `out_dir` |
| `--check` | - | Check for strippable comments without writing (exits with `1` if found) |
| `--help` | `-h` | Show help message |
| `--version` | `-v` | Show version information |

## Documentation

See [`docs/configuration.md`](docs/configuration.md) for detailed `lstrip.toml` options and `[[overrides]]` syntax.



