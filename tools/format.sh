#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: ./tools/format.sh [--check] [--staged] [--] [FILE...]

Format or check QML (.qml), Go (.go), and Shell (.sh, .githooks/*) files.

Options:
  -c, --check   Check formatting without modifying files (exit 1 if unformatted)
      --staged  Check staged contents from the Git index (requires --check)
  -h, --help    Show this help message

Environment variables:
  QMLFORMAT  Path to Qt 6 qmlformat (default: /usr/lib/qt6/bin/qmlformat)
  GOFMT      Path to gofmt (default: gofmt)
  SHFMT      Path to shfmt (default: shfmt)
EOF
}

resolve_tool() {
    local tool="$1"
    local label="$2"
    local env_name="$3"

    if [[ "$tool" == */* ]]; then
        if [[ ! -x "$tool" ]]; then
            printf '%s not found: %s (set %s to its path)\n' "$label" "$tool" "$env_name" >&2
            exit 1
        fi
        printf '%s\n' "$tool"
        return
    fi

    local resolved
    if ! resolved=$(command -v "$tool" 2>/dev/null); then
        printf '%s not found in PATH: %s (set %s to its path)\n' "$label" "$tool" "$env_name" >&2
        exit 1
    fi
    printf '%s\n' "$resolved"
}

is_shell_target() {
    local rel="$1"
    case "$rel" in
    *.sh | .githooks/*)
        return 0
        ;;
    esac
    return 1
}

check_only=0
staged_only=0
input_files=()

while (($# > 0)); do
    case "$1" in
    -c | --check)
        check_only=1
        shift
        ;;
    --staged)
        staged_only=1
        shift
        ;;
    -h | --help)
        usage
        exit 0
        ;;
    --)
        shift
        input_files+=("$@")
        break
        ;;
    -*)
        printf 'Unknown option: %s\n' "$1" >&2
        usage >&2
        exit 2
        ;;
    *)
        input_files+=("$1")
        shift
        ;;
    esac
done

if ((staged_only && ! check_only)); then
    printf '%s\n' '--staged can only be used together with --check' >&2
    exit 2
fi

if ((staged_only && ${#input_files[@]} > 0)); then
    printf '%s\n' '--staged cannot be combined with explicit file arguments' >&2
    exit 2
fi

caller_pwd="$PWD"
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
qmlformat_ini="$repo_root/.qmlformat.ini"

qmlformat=${QMLFORMAT:-/usr/lib/qt6/bin/qmlformat}
gofmt_bin=${GOFMT:-gofmt}
shfmt_bin=${SHFMT:-shfmt}

[[ "$qmlformat" != */* || "$qmlformat" == /* ]] || qmlformat="$caller_pwd/$qmlformat"
[[ "$gofmt_bin" != */* || "$gofmt_bin" == /* ]] || gofmt_bin="$caller_pwd/$gofmt_bin"
[[ "$shfmt_bin" != */* || "$shfmt_bin" == /* ]] || shfmt_bin="$caller_pwd/$shfmt_bin"

cd -- "$repo_root"

raw_files=()
if ((staged_only)); then
    while IFS= read -r -d '' file; do
        raw_files+=("$file")
    done < <(git diff --cached --name-only --diff-filter=ACMR -z)
elif ((${#input_files[@]} > 0)); then
    for file in "${input_files[@]}"; do
        if [[ "$file" != /* ]]; then
            file="$caller_pwd/$file"
        fi
        if [[ -e "$file" ]]; then
            file=$(realpath --relative-to="$repo_root" "$file")
        else
            printf 'File not found: %s\n' "$file" >&2
            exit 1
        fi
        raw_files+=("$file")
    done
else
    while IFS= read -r -d '' file; do
        raw_files+=("$file")
    done < <(git ls-files -z --cached --others --exclude-standard)
fi

qml_files=()
go_files=()
sh_files=()

for file in "${raw_files[@]}"; do
    if ((! staged_only)) && [[ ! -f "$file" ]]; then
        continue
    fi
    case "$file" in
    *.qml)
        qml_files+=("$file")
        ;;
    *.go)
        go_files+=("$file")
        ;;
    *)
        if is_shell_target "$file"; then
            sh_files+=("$file")
        fi
        ;;
    esac
done

if ((${#qml_files[@]} == 0 && ${#go_files[@]} == 0 && ${#sh_files[@]} == 0)); then
    exit 0
fi

if ((${#qml_files[@]} > 0)); then
    qmlformat=$(resolve_tool "$qmlformat" 'Qt 6 qmlformat' 'QMLFORMAT')
    if [[ ! -f "$qmlformat_ini" ]]; then
        printf 'qmlformat config not found: %s\n' "$qmlformat_ini" >&2
        exit 1
    fi
fi

if ((${#go_files[@]} > 0)); then
    gofmt_bin=$(resolve_tool "$gofmt_bin" 'gofmt' 'GOFMT')
fi

if ((${#sh_files[@]} > 0)); then
    shfmt_bin=$(resolve_tool "$shfmt_bin" 'shfmt' 'SHFMT')
fi

if ((! check_only)); then
    if ((${#qml_files[@]} > 0)); then
        "$qmlformat" -s "$qmlformat_ini" -i "${qml_files[@]}"
    fi
    if ((${#go_files[@]} > 0)); then
        "$gofmt_bin" -w "${go_files[@]}"
    fi
    if ((${#sh_files[@]} > 0)); then
        "$shfmt_bin" -i 4 -w "${sh_files[@]}"
    fi
    exit 0
fi

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

check_root="$repo_root"
if ((staged_only)); then
    check_root="$tmp_dir/staged"
    mkdir -p "$check_root"
    for file in "${qml_files[@]}" "${go_files[@]}" "${sh_files[@]}"; do
        dest="$check_root/$file"
        mkdir -p -- "$(dirname -- "$dest")"
        git show ":$file" >"$dest"
    done
fi

unformatted=()

if ((${#qml_files[@]} > 0)); then
    qml_out="$tmp_dir/qmlformat.out"
    for file in "${qml_files[@]}"; do
        target="$check_root/$file"
        "$qmlformat" -s "$qmlformat_ini" "$target" >"$qml_out"
        if ! cmp -s "$target" "$qml_out"; then
            unformatted+=("$file")
        fi
    done
fi

if ((${#go_files[@]} > 0)); then
    go_targets=()
    for file in "${go_files[@]}"; do
        go_targets+=("$check_root/$file")
    done
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        unformatted+=("${line#"$check_root/"}")
    done < <("$gofmt_bin" -l "${go_targets[@]}")
fi

if ((${#sh_files[@]} > 0)); then
    sh_targets=()
    for file in "${sh_files[@]}"; do
        sh_targets+=("$check_root/$file")
    done
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        unformatted+=("${line#"$check_root/"}")
    done < <("$shfmt_bin" -i 4 -l "${sh_targets[@]}")
fi

if ((${#unformatted[@]} > 0)); then
    printf 'The following files are not formatted:\n' >&2
    printf '  %s\n' "${unformatted[@]}" >&2
    printf 'Run ./tools/format.sh to format.\n' >&2
    exit 1
fi
