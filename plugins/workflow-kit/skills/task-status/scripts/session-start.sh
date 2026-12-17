#!/usr/bin/env bash
# セッションの開始時（起動、再開、/clear、要約の後）に、今のブランチの状態ファイルを Claude の文脈に出す。
#
# 有効になるのは、リポジトリに .claude/workflow-kit/config/common.md があり、
# その `## 作業ディレクトリ` に `<タスク名>` を含むパスがバッククォートで書かれているときだけである。
# 状態ファイルは、`- ブランチ: `<branch>`` の行が今のブランチを指すものを探す。
# 見つからなければ何も出さない。

set -uo pipefail

hook_input=$(cat)
if command -v jq >/dev/null 2>&1; then
	cwd=$(printf '%s' "$hook_input" | jq -r '.cwd // empty' 2>/dev/null)
	[ -n "$cwd" ] && cd "$cwd" 2>/dev/null
fi

top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$top" || exit 0

config=.claude/workflow-kit/config/common.md
[ -f "$config" ] || exit 0

# `## 作業ディレクトリ` の節から、`<タスク名>` を含む最初のバッククォートのパスを取る
pattern=$(awk '
	/^## / { in_section = ($0 ~ /^## 作業ディレクトリ[[:space:]]*$/); next }
	in_section { print }
' "$config" | grep -o '`[^`]*<タスク名>[^`]*`' | head -n 1 | tr -d '`')
[ -n "$pattern" ] || exit 0

branch=$(git branch --show-current 2>/dev/null)
[ -n "$branch" ] || exit 0

glob=${pattern//<タスク名>/*}
glob=${glob%/}/status.md

found=""
for f in $glob; do
	[ -f "$f" ] || continue
	if grep -qF -- "- ブランチ: \`${branch}\`" "$f"; then
		found=$f
		break
	fi
done
[ -n "$found" ] || exit 0

echo "[workflow-kit:task-status] このブランチの作業の状態ファイルは ${found} にある。続きの作業は、これを前提に始める。「読むファイル」に挙がったファイルは、必要になったときに Read する。状態が変わったら、references/task-files.md の決まりに従って書き直す。"
echo
cat "$found"
