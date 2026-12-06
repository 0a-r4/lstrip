# Getting Started

`lstrip` is a CLI tool built with [Luau](https://luau.org/) and the [Lute](https://lute.luau.org/) runtime for stripping comments from Luau source files with flexible, path-aware rules.

## Installation

Choose one of the following methods to install `lstrip`:

::: code-group

```bash [Rokit]
rokit add 0a-r4/lstrip
```

```bash [Build from Source]
git clone https://github.com/0a-r4/lstrip.git
cd lstrip
rokit install
lute compile src/main.luau --output lstrip
```

:::

### Prebuilt Binaries

Prebuilt archives are published on [GitHub Releases](https://github.com/0a-r4/lstrip/releases) for the following targets:

| Platform | Target Archive | Binary |
| --- | --- | --- |
| Windows (x86_64) | `lstrip-<version>-windows-x86_64.zip` | `lstrip.exe` |
| macOS (Apple Silicon) | `lstrip-<version>-macos-aarch64.zip` | `lstrip` |
| Linux (x86_64) | `lstrip-<version>-linux-x86_64.zip` | `lstrip` |

Download the archive for your platform, extract the binary, and place it in a directory on your `PATH`.

### Verify Installation

```bash
lstrip --version
```

Expected output:

```text
lstrip vX.X.X
```

## Quick Start

### 1. Initialize a Configuration File

Run `lstrip init` in your project root to generate a default `lstrip.toml` file:

```bash
lstrip init
```

Expected output:

```text
Created 'lstrip.toml'.
Edit the configuration if needed, then run 'lstrip build'.
```

This creates `lstrip.toml` with the following default template:

```toml
# This file configures lstrip, a comment stripping CLI for Luau.
# For more information and advanced options, see https://0a-r4.github.io/lstrip/configuration.html

src_dir = "src"
out_dir = "dist"

exclude = [
    "Packages/**",
    "DevPackages/**",
    "**/*.spec.luau",
]

[rules]
remove_single_line = true
remove_block = true
remove_leveled_block = true
remove_directives = false

remove_contains = ["TODO", "FIXME", "DEBUG", "TEMP"]
keep_contains = ["---", "selene:", "stylua:", "Copyright", "License", "SPDX-", "KEEP"]
```

### 2. Preview Changes with a Dry Run (Optional)

Before writing files to `out_dir`, you can preview how many files and comments will be affected:

```bash
lstrip build --dry-run
```

Example output:

```text
[lstrip dry-run] Summary (no files written):
  Processed files : 12
  Copied files    : 3
  Ignored files   : 5
  Stripped comments: 48
```

### 3. Build Output Files

Run `lstrip build` to strip comments from your Luau files in `src_dir` (`src` by default) and write the output to `out_dir` (`dist` by default):

```bash
lstrip build
```

Example output:

```text
[lstrip] Build complete -> 'dist'
  Processed files : 12
  Copied files    : 3
  Ignored files   : 5
  Stripped comments: 48
```