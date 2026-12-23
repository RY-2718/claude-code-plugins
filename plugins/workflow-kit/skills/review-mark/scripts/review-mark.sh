#!/usr/bin/env bash
# 「ユーザーが読んだ変更をステージする」運用を支える。
#
# ステージはユーザーが「読んだ」と付ける印であり、未ステージの差分がまだ読んでいない変更になる。
# このスクリプトは、その印を Claude が壊さないための hook と、ターンごとの差分を見るためのコマンドを持つ。
#
# 有効になるのは、リポジトリに .claude/workflow-kit/config/review-mark.md があるときだけである。
# 無いリポジトリでは、hook として呼ばれても何もしない。
#
# hook から呼ぶもの（stdin に hook の JSON を受け取る）:
#   session-start   運用のルールを Claude の文脈に出す
#   turn-start      ユーザーがプロンプトを送った時点で未ステージの変更があるファイルを記録する
#   pre-edit        記録したファイルを編集しようとしたら、先にステージするかを聞き忘れていないか Claude に確かめさせる（止めはしない）
#   post-write      Claude が新しく作ったファイルを git add -N で差分に出す
#   turn-end        作業ツリーのスナップショットを取る
#
# 手で呼ぶもの:
#   stage <path>... ユーザーの承認を受けて、そのファイルの未ステージの変更をステージする
#   status          読んだ変更（ステージ済み）と読んでいない変更（未ステージ）をファイルごとに出す
#   turns           保存してあるスナップショットの一覧
#   show [N] [-- path...]   N ターン前の区間の差分（既定は直前のターン）
#   stat [N] [-- path...]   show と同じ区間の --stat
#   difftool [N] [-- path...]  同じ区間を git difftool -d で開くコマンドを出す（実行はしない）
#   clean           スナップショットと記録を消す

set -uo pipefail

REF=refs/worktree/review-mark
# Claude に案内するときのスクリプトのパス。Bash ツールの環境には CLAUDE_PLUGIN_ROOT が無いので、絶対パスで渡す
SCRIPT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
CONFIG=.claude/workflow-kit/config/review-mark.md

cmd=${1:-status}
shift || true

hook_input=""
case "$cmd" in
session-start | turn-start | pre-edit | post-write | turn-end)
	hook_input=$(cat)
	cwd=$(printf '%s' "$hook_input" | jq -r '.cwd // empty' 2>/dev/null)
	[ -n "$cwd" ] && cd "$cwd" 2>/dev/null
	;;
esac

top=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$top" || exit 0

enabled() { [ -f "$CONFIG" ]; }

# hook は、有効でないリポジトリでは何もせず成功で終わる
case "$cmd" in
session-start | turn-start | pre-edit | post-write | turn-end)
	enabled || exit 0
	;;
esac

state_dir=$(git rev-parse --git-path review-mark)
mkdir -p "$state_dir"
pending="$state_dir/pending" # ターンの始めに未ステージだったファイル
warned="$state_dir/warned"   # このターンで既に注意を出したファイル

relpath() {
	# パスをリポジトリルートからの相対パスにする。symlink を辿った実パスで比べる
	local p=$1 dir base
	case "$p" in
	/*) ;;
	*) p="$PWD/$p" ;;
	esac
	dir=$(dirname "$p")
	base=$(basename "$p")
	dir=$(cd "$dir" 2>/dev/null && pwd -P) || dir=$(dirname "$p")
	p="$dir/$base"
	case "$p" in
	"$top"/*) p=${p#"$top"/} ;;
	esac
	printf '%s' "$p"
}

snapshot_tree() {
	local tmp_index real_index
	tmp_index=$(mktemp)
	real_index=$(git rev-parse --git-path index)
	if [ -f "$real_index" ]; then cp "$real_index" "$tmp_index"; else rm -f "$tmp_index"; fi
	GIT_INDEX_FILE=$tmp_index git add -A >/dev/null 2>&1
	GIT_INDEX_FILE=$tmp_index git write-tree
	rm -f "$tmp_index"
}

tip() { git rev-parse -q --verify "$REF^{commit}" 2>/dev/null || true; }

push_snapshot() {
	local tree=$1 parent=$2 args=()
	[ -n "$parent" ] && args=(-p "$parent")
	local c
	c=$(GIT_AUTHOR_NAME=review-mark GIT_AUTHOR_EMAIL=review-mark@localhost \
		GIT_COMMITTER_NAME=review-mark GIT_COMMITTER_EMAIL=review-mark@localhost \
		git commit-tree "$tree" ${args[@]+"${args[@]}"} -m "turn $(date '+%Y-%m-%d %H:%M:%S')") || return 1
	git update-ref "$REF" "$c"
}

# N ターン前の区間 "<from> <to>" を出す。0 は「直前のスナップショットからいまの作業ツリーまで」
range_of() {
	local n=$1 t
	t=$(tip)
	[ -z "$t" ] && return 1
	if [ "$n" -eq 0 ]; then
		echo "$t $(snapshot_tree)"
		return 0
	fi
	local to="$t~$((n - 1))" from="$t~$n"
	git rev-parse -q --verify "$from^{commit}" >/dev/null || return 1
	echo "$(git rev-parse "$from") $(git rev-parse "$to")"
}

parse_n_and_paths() {
	N=1
	PATHS=()
	if [ $# -gt 0 ] && [[ $1 =~ ^[0-9]+$ ]]; then
		N=$1
		shift
	fi
	[ "${1:-}" = "--" ] && shift
	PATHS=("$@")
}

case "$cmd" in
session-start)
	sed "s|@SCRIPT@|$SCRIPT|g" <<'EOF'
[workflow-kit:review-mark] このリポジトリでは、ユーザーは読んだ変更をステージして印を付けている。未ステージの差分が、ユーザーがまだ読んでいない変更である。
- index を変えない。`git add`、`git restore --staged`、`git reset`、`git stash` を自分の判断で使わない。例外は次の3つだけ
  - ユーザーが承認したファイルを `bash @SCRIPT@ stage <path>` でステージする
  - commit を頼まれて、ステージ済みの変更を commit する
  - フォーマッターで整形したファイルのうち、整形する前に未ステージの変更が無かったものをステージし直す（整形だけの変更は読む必要が無いため）
- ファイルの編集は Edit / Write を使う。sed -i や heredoc での上書きは hook を通らない
- ユーザーからまとまった指摘を受けたら、編集を始める前に `git diff --name-only` を見る。これから変えるファイルに未ステージの変更があれば、そのファイルを挙げて「これから変えるので、先にステージしますか」と1回だけ聞き、答えを待つ
  - まとまった指摘の目安は、指摘が3件以上、または指摘されたファイルが3つ以上。単発の指摘では聞かない
  - まとまった指摘への対応やプランの実装をサブエージェントに任せるときは、起動する前に親が聞く。サブエージェントはユーザーに聞けないため
- 未読の変更と今回の変更が同じファイルで混ざっても、応答では報告しない
- スクリプトのパスは @SCRIPT@。差分の見方は workflow-kit:review-mark skill を読む
EOF
	if ! command -v jq >/dev/null 2>&1; then
		echo "- 注意: jq が見つからないため、編集時の注意と新規ファイルの git add -N が動かない。ユーザーに jq のインストールを勧める"
	fi
	;;
turn-start)
	git diff --name-only >"$pending" 2>/dev/null
	: >"$warned"
	;;
pre-edit)
	file=$(printf '%s' "$hook_input" | jq -r '.tool_input.file_path // .tool_input.notebook_path // empty')
	[ -z "$file" ] && exit 0
	rel=$(relpath "$file")
	[ -f "$pending" ] || exit 0
	grep -qxF -- "$rel" "$pending" || exit 0
	[ -f "$warned" ] && grep -qxF -- "$rel" "$warned" && exit 0
	# ターンの始めにあった未ステージの変更が、もう無くなっていれば何も言わない
	git diff --quiet -- "$rel" 2>/dev/null && exit 0
	echo "$rel" >>"$warned"
	# この注意が Claude に届くのは編集の後なので、聞くのはまだ編集していないファイルについてだけにさせる
	msg="[workflow-kit:review-mark] ${rel} には、このターンより前からの未ステージの変更がある。このことは応答にも最終報告にも書かない。単発の指摘への対応なら、何も聞かずに続ける。ユーザーからのまとまった指摘に対応していて、先にステージするかをまだ聞いていなければ、編集を中断し、これから変えるファイルのうち、まだ編集しておらず未ステージの変更があるものについて1回だけ聞く。サブエージェントとして動いている場合は、聞かずに続ける。"
	jq -n --arg m "$msg" '{hookSpecificOutput: {hookEventName: "PreToolUse", additionalContext: $m}}'
	;;
post-write)
	file=$(printf '%s' "$hook_input" | jq -r '.tool_input.file_path // empty')
	[ -z "$file" ] && exit 0
	rel=$(relpath "$file")
	# 追跡外かつ ignore されていないファイルだけを intent-to-add にする
	if [ -z "$(git ls-files -- "$rel")" ] && ! git check-ignore -q -- "$rel"; then
		git add -N -- "$rel" 2>/dev/null
	fi
	exit 0
	;;
turn-end)
	t=$(tip)
	cur=$(snapshot_tree)
	if [ -z "$t" ] || [ "$(git rev-parse "$t^{tree}")" != "$cur" ]; then
		push_snapshot "$cur" "$t"
	fi
	exit 0
	;;
stage)
	[ $# -eq 0 ] && { echo "stage するファイルを指定する" >&2; exit 2; }
	rels=()
	for f in "$@"; do rels+=("$(relpath "$f")"); done
	git add -- "${rels[@]}" || exit 1
	echo "staged: ${rels[*]}"
	;;
status)
	echo "# 読んだ変更（ステージ済み）"
	git --no-pager diff --cached --stat
	echo
	echo "# まだ読んでいない変更（未ステージ）"
	git --no-pager diff --stat
	untracked=$(git ls-files --others --exclude-standard)
	if [ -n "$untracked" ]; then
		echo
		echo "# 追跡外のファイル（git diff に出ない。git add -N すると出る）"
		printf '%s\n' "$untracked"
	fi
	;;
turns)
	t=$(tip)
	[ -z "$t" ] && { echo "# スナップショットは無い"; exit 0; }
	# 番号は show / stat / difftool に渡す N。1 が直前のターンの区間の終わり
	git --no-pager log --format='%h %s' "$t" | awk '{printf "%d  %s\n", NR, $0}'
	;;
show | stat | difftool)
	parse_n_and_paths "$@"
	r=$(range_of "$N") || { echo "# その区間のスナップショットが無い"; exit 0; }
	read -r from to <<<"$r"
	echo "# range: $(git rev-parse --short "$from") .. $(git rev-parse --short "$to")"
	case "$cmd" in
	stat) git --no-pager diff --stat "$from" "$to" -- ${PATHS[@]+"${PATHS[@]}"} ;;
	show)
		git --no-pager diff --stat "$from" "$to" -- ${PATHS[@]+"${PATHS[@]}"}
		echo
		git --no-pager diff "$from" "$to" -- ${PATHS[@]+"${PATHS[@]}"}
		;;
	difftool)
		if [ "$N" -eq 0 ]; then
			# いまの作業ツリーとの比較は、tree ではなくスナップショットの commit と作業ツリーで開く
			echo "git difftool -d $(git rev-parse --short "$from") -- ${PATHS[*]:-}"
		else
			echo "git difftool -d $(git rev-parse --short "$from") $(git rev-parse --short "$to") -- ${PATHS[*]:-}"
		fi
		;;
	esac
	;;
clean)
	git update-ref -d "$REF" 2>/dev/null
	rm -f "$pending" "$warned"
	echo "deleted $REF and turn state"
	;;
*)
	echo "unknown command: $cmd" >&2
	exit 2
	;;
esac
