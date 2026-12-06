# CLI Commands & Flags

This page documents every command, argument, flag, precedence rule, and exit code implemented in `lstrip`.

## Synopsis

```bash
lstrip <command> [options]
```

Running `lstrip` with no arguments prints the usage message and exits with code `0`.

## Global Flags

Global flags can be passed directly as the first argument to `lstrip`:

| Long Flag | Short | Type | Default | Environment Variable | Description |
| --- | --- | --- | --- | --- | --- |
| `--help` | `-h` | `boolean` | `false` | None | Show the CLI help message and exit. |
| `--version` | `-v` | `boolean` | `false` | None | Print the installed version (`lstrip vX.X.X`) and exit. |

## Commands

### `lstrip init`

Creates a default `lstrip.toml` configuration file in the current working directory.

#### Usage

```bash
lstrip init
```

#### Arguments

This command accepts no positional arguments.

#### Flags

This command accepts no command-specific flags.

#### Behavior & Example

- If `lstrip.toml` does not exist in the current directory, `lstrip init` writes the default template and exits with `0`.
- If `lstrip.toml` already exists, `lstrip init` prints a warning and exits with `1` without overwriting the existing file.

```bash
lstrip init
```

```text
Created 'lstrip.toml'.
Edit the configuration if needed, then run 'lstrip build'.
```

---

### `lstrip build`

Reads the configuration file, traverses `src_dir`, filters comments from matching `.luau` and `.lua` files, copies non-matching or non-Luau files (unless excluded), and writes the result to `out_dir`.

#### Usage

```bash
lstrip build [options]
```

#### Arguments

This command accepts no positional arguments.

#### Flags

| Long Flag | Short | Type | Default | Environment Variable | Description |
| --- | --- | --- | --- | --- | --- |
| `--config <path>` | `-c <path>` | `string` | `"lstrip.toml"` | None | Path to the TOML configuration file. Also supports `--config=<path>` syntax. |
| `--dry-run` | — | `boolean` | `false` | None | Run the full traversal and filtering pipeline and print the summary without creating, cleaning, or writing files in `out_dir`. |
| `--help` | `-h` | `boolean` | `false` | None | Show the CLI help message and exit. |

#### Examples

Build using the default `lstrip.toml` in the current directory:

```bash
lstrip build
```

Build using a custom configuration file path:

```bash
lstrip build --config configs/release.toml
```

Using the short flag or `=` syntax:

```bash
lstrip build -c configs/release.toml
lstrip build --config=configs/release.toml
```

Preview the build summary without modifying disk output:

```bash
lstrip build --dry-run
```

---

### `lstrip help`

Displays the same usage text as `--help` / `-h`.

#### Usage

```bash
lstrip help
```

#### Arguments

This command accepts no positional arguments.

#### Flags

This command accepts no command-specific flags.

#### Example

```bash
lstrip help
```

## Option Precedence

`lstrip` keeps configuration resolution straightforward:

1. **Environment variables:** `lstrip` does not read any environment variables for CLI options or configuration values.
2. **CLI flags:** `--config` (`-c`) determines which `.toml` file is loaded (defaulting to `lstrip.toml`), and `--dry-run` disables all filesystem writes (including `clean_out_dir`).
3. **Configuration file (`lstrip.toml`):** All filtering behavior (`src_dir`, `out_dir`, `clean_out_dir`, `empty_lines`, `include`, `exclude`, `[rules]`) is defined in the TOML file. Within the TOML file, matching `[[overrides]]` blocks are applied sequentially from top to bottom on top of `[rules]` and root `empty_lines`.

## Exit Codes

| Exit Code | Meaning |
| --- | --- |
| `0` | Success (`help`, `--help`, `-h`, `--version`, `-v`, no arguments, successful `init`, or successful `build` / `build --dry-run`). |
| `1` | Error or aborted operation. Returned when: an unknown command or `build` flag is passed; `--config` / `-c` is missing a path value; `lstrip.toml` already exists during `init`; the config file is not found or fails TOML parsing/validation; `src_dir` does not exist or is not a directory; `src_dir` and `out_dir` are nested inside each other; or a filesystem write fails. |
