# Configuration (TOML)

`lstrip` is configured using a TOML file, typically named `lstrip.toml`.

## Config File Discovery

By default, `lstrip build` looks for `lstrip.toml` in the current working directory.

To use a different file or location, pass `--config` (or `-c`):

```bash
lstrip build --config path/to/custom.toml
lstrip build -c path/to/custom.toml
lstrip build --config=path/to/custom.toml
```

Relative paths in `src_dir` and `out_dir` are evaluated relative to the current working directory. Glob patterns in `include`, `exclude`, and `[[overrides]].path` are evaluated relative to `src_dir` and normalized with `/` separators.

## Complete Configuration Example

Below is a complete `lstrip.toml` example showing every supported section and key:

```toml
# ==========================================
# 1. Input / Output & Path Filtering
# ==========================================
src_dir = "src"
out_dir = "dist"
clean_out_dir = true
empty_lines = "collapse" # "keep" | "remove" | "collapse"

# Paths eligible for comment stripping.
# Files not matched here (or non-.luau/.lua files) are copied as-is to out_dir.
include = [
    "**",
]

# Paths to ignore completely (neither read nor copied to out_dir).
exclude = [
    "Packages/**",
    "DevPackages/**",
    "**/*.spec.luau",
]

# ==========================================
# 2. Global Default Filtering Rules
# ==========================================
[rules]
# Comment-type toggles
remove_single_line = true       # Standard single-line comments (-- ...)
remove_block = true             # Standard block comments (--[[ ... ]])
remove_leveled_block = true     # Leveled block comments (--[=[ ... ]=], --[==[ ... ]==])
remove_directives = false       # Luau directives (--!strict, --!native, --!optimize, etc.)

# Plain-text substring matching (safe with special characters)
# Force-remove comments containing any of these substrings (takes precedence over keep_contains)
remove_contains = [
    "TODO",
    "FIXME",
    "DEBUG",
    "TEMP",
]

# Force-keep comments containing any of these substrings (overrides comment-type toggles)
keep_contains = [
    "---",          # Documentation comments
    "selene:",      # Linter directives
    "stylua:",      # Formatter directives
    "Copyright",    # License headers
    "License",
    "SPDX-",
    "KEEP",
    "#region",
    "#endregion",
]

# ==========================================
# 3. Path-Based Rule Overrides (Optional)
# ==========================================
# 1. Client code: preserve other keep_contains rules (e.g. Copyright), but strip doc comments (---)
[[overrides]]
path = "Client/**"
remove_contains = ["TODO", "FIXME", "DEBUG", "TEMP", "---"]

# 2. Security / internal modules: keep only directives (--!) and strip all other comments
[[overrides]]
path = [
    "Server/SecretAdmin.luau",
    "Shared/Internal/**",
]
remove_single_line = true
remove_block = true
remove_leveled_block = true
keep_contains = []
```

::: info Note on `lstrip init` Defaults
When you run `lstrip init`, the generated `lstrip.toml` pre-populates `exclude`, `remove_contains`, and `keep_contains` with common defaults (`Packages/**`, `TODO`, `---`, etc.). If you omit those keys in a manually created `lstrip.toml`, the parser defaults to empty arrays (`[]`).
:::

## Schema Reference

### Root Options

| Key Path | Type | Required | Default | Allowed Values & Validation Rules |
| --- | --- | --- | --- | --- |
| `src_dir` | `string` | Optional | `"src"` | Must be a string pointing to an existing directory. Cannot be nested inside `out_dir`. |
| `out_dir` | `string` | Optional | `"dist"` | Must be a string. Cannot be nested inside `src_dir`. |
| `clean_out_dir` | `boolean` | Optional | `true` | Must be a boolean. When `true` (and `--dry-run` is not set, and `src_dir` is not the same directory as `out_dir`), `out_dir` is deleted and recreated before building. |
| `empty_lines` | `string` | Optional | `"collapse"` | Must be one of `"keep"`, `"remove"`, or `"collapse"`. Any other value raises a validation error. |
| `include` | `string[]` | Optional | `["**"]` | Must be an array of strings (glob patterns). Files not matching `include` are copied to `out_dir` unmodified. |
| `exclude` | `string[]` | Optional | `[]` | Must be an array of strings (glob patterns). Matching files are completely ignored and not copied to `out_dir` (in in-place mode where `src_dir == out_dir`, existing files remain untouched). |

#### `empty_lines` Modes

- `"keep"`: Preserves all empty lines as-is after comment removal.
- `"remove"`: Removes all empty or whitespace-only lines.
- `"collapse"`: Collapses consecutive empty or whitespace-only lines into at most one empty line.

---

### `[rules]` Section

Defines the default comment filtering rules applied to included `.luau` and `.lua` files.

| Key Path | Type | Required | Default | Allowed Values & Validation Rules |
| --- | --- | --- | --- | --- |
| `rules.remove_single_line` | `boolean` | Optional | `true` | Must be a boolean. Controls removal of `--` single-line comments. |
| `rules.remove_block` | `boolean` | Optional | `true` | Must be a boolean. Controls removal of `--[[ ... ]]` block comments (without `=`). |
| `rules.remove_leveled_block` | `boolean` | Optional | `true` | Must be a boolean. Controls removal of `--[=[ ... ]=]`, `--[==[ ... ]==]`, etc. (1 or more `=` signs). |
| `rules.remove_directives` | `boolean` | Optional | `false` | Must be a boolean. Controls removal of Luau `--!` directives (e.g., `--!strict`, `--!nonstrict`, `--!nocheck`, `--!native`, `--!nolint`, `--!optimize`). |
| `rules.remove_contains` | `string[]` | Optional | `[]` | Must be an array of strings. Plain-text substring match (`string.find(..., 1, true)`). Empty strings are ignored during matching. |
| `rules.keep_contains` | `string[]` | Optional | `[]` | Must be an array of strings. Plain-text substring match (`string.find(..., 1, true)`). Empty strings are ignored during matching. |

---

### `[[overrides]]` Section

Array of tables for overriding rules on specific files or directories. Multiple `[[overrides]]` blocks can be defined.

| Key Path | Type | Required | Default | Allowed Values & Validation Rules |
| --- | --- | --- | --- | --- |
| `overrides[].path` | `string \| string[]` | **Required** | — | Must be a non-empty string or a non-empty array of strings (glob patterns). Empty strings or empty arrays fail validation. |
| `overrides[].empty_lines` | `string` | Optional | Inherited | Must be `"keep"`, `"remove"`, or `"collapse"`. |
| `overrides[].remove_single_line` | `boolean` | Optional | Inherited | Must be a boolean. |
| `overrides[].remove_block` | `boolean` | Optional | Inherited | Must be a boolean. |
| `overrides[].remove_leveled_block` | `boolean` | Optional | Inherited | Must be a boolean. |
| `overrides[].remove_directives` | `boolean` | Optional | Inherited | Must be a boolean. |
| `overrides[].remove_contains` | `string[]` | Optional | Inherited | Must be an array of strings. When specified, **replaces** the inherited `remove_contains` array entirely. |
| `overrides[].keep_contains` | `string[]` | Optional | Inherited | Must be an array of strings. When specified, **replaces** the inherited `keep_contains` array entirely. |

## Evaluation Order

### 1. File Processing Pipeline

For each file discovered under `src_dir` (relative path `relativePath`):

1. **Check `exclude`:** If `relativePath` matches any glob in `exclude`, the file is **ignored** (not read, not copied to `out_dir`; when `src_dir == out_dir`, the existing file is left untouched in place).
2. **Check extension & `include`:** If the file does not end with `.luau` or `.lua` (case-insensitive), or does not match any glob in `include`, the file is **copied as-is** to `out_dir`.
3. **Resolve rules & process:** Otherwise, `lstrip` clones the global `[rules]` and root `empty_lines`, iterates through `[[overrides]]` **from top to bottom**, and sequentially overwrites any key defined in each matching override block.

### 2. Per-Comment Decision Order

For each comment trivia node in a processed `.luau` / `.lua` file:

1. **`remove_contains` (Force Remove):** If the comment text contains any non-empty substring in `remove_contains`, the comment is **removed** regardless of `keep_contains` or comment-type toggles.
2. **`keep_contains` (Force Keep):** Otherwise, if the comment text contains any non-empty substring in `keep_contains`, the comment is **kept** regardless of comment-type toggles.
3. **Comment-Type Fallback:**
   - Starts with `--!` → controlled by `remove_directives`
   - Starts with `--[=` (one or more `=`) → controlled by `remove_leveled_block`
   - Starts with `--[[` → controlled by `remove_block`
   - All other `--` comments → controlled by `remove_single_line`

## Glob Pattern Syntax

Path matching in `include`, `exclude`, and `[[overrides]].path` supports:

- `*`: Matches zero or more characters within a single path segment.
- `**`: Matches zero or more path segments (consecutive `**` segments are collapsed).
- `?`: Matches any single character within a path segment.
- Backslashes (`\`) and leading `./` prefixes are normalized automatically.

