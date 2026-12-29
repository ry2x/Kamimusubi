#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
qmllint=${QMLLINT:-/usr/lib/qt6/bin/qmllint}
qt_qml_path=${QT_QML_IMPORT_PATH:-/usr/lib/qt6/qml}

if [[ ! -x "$qmllint" ]]; then
    printf 'Qt 6 qmllint not found: %s (set QMLLINT to its path)\n' "$qmllint" >&2
    exit 1
fi

if [[ ! -d "$qt_qml_path" ]]; then
    printf 'Qt QML module path not found: %s (set QT_QML_IMPORT_PATH)\n' "$qt_qml_path" >&2
    exit 1
fi

[[ "$qmllint" == /* ]] || qmllint="$PWD/$qmllint"
[[ "$qt_qml_path" == /* ]] || qt_qml_path="$PWD/$qt_qml_path"

cd -- "$repo_root"

qml_files=()
while IFS= read -r -d '' file; do
    if [[ -f "$file" ]]; then
        qml_files+=("$file")
    fi
done < <(git ls-files -z --cached --others --exclude-standard -- '*.qml')

if ((${#qml_files[@]} == 0)); then
    exit 0
fi

"$qmllint" --only-explicit-categories --ignore-settings --unqualified=error \
    -I "$repo_root/tools/qmllint" -I "$qt_qml_path" "${qml_files[@]}"
