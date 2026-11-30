# fixup — autosquash と下流ブランチの rebase

autosquash、下流ブランチの rebase、rebase だけのどれかを頼まれたときに読む。手順の番号は `SKILL.md` の手順の続きで、手順 1〜5 と手順 8 は `SKILL.md` にある。

## 6. autosquash する（指示があるときだけ）

ユーザーが autosquash まで頼んだときだけ行う。

```sh
pre=$(git rev-parse HEAD)
GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash --autostash <base>
git diff --stat "$pre" HEAD
```

- `git rebase -i` はエディタを開いて止まるので、`GIT_SEQUENCE_EDITOR=:` で todo をそのまま通す。`--autosquash` が fixup の並べ替えを済ませた todo になっている
- 作業ツリーに対象外の変更が残っているので `--autostash` を付ける。rebase の後で戻すときにコンフリクトしたら、`git stash list` に残っていることを伝えて止まる
- autosquash の前後で tree は変わらないはずなので、最後の `git diff` が空であることを確かめる。空でなければ報告して止まる

コンフリクトしたら「コンフリクトの扱い」に従う。

## 7. 下流ブランチを rebase する（指示があるときだけ）

積み上げブランチのうち、現在のブランチより上にあるものを下から順に rebase する。上流が書き換わったので、各ブランチを「書き換える前の上流の位置」から切り離して、新しい上流の上に載せ直す。

```sh
# <upstream> は1つ下のブランチ、<upstream_backup> はその書き換え前のバックアップ
git rebase --onto <upstream> <upstream_backup> <branch>
```

- 1本終えるごとに、そのブランチを次のブランチの `<upstream>` にする
- 下流ブランチに push 済みの commit がある場合、rebase するとその commit を書き換えることになる。**始める前にどのブランチが該当するかを示し、続けてよいか聞く**（🟡）
- 各ブランチについて `git range-diff <upstream_backup>..<branch_backup> <upstream>..<branch>` を取り、パッチの中身が変わった commit が無いかを確かめる。コンフリクトを解いた commit 以外で変わっていたら報告する
- 終わったら元のブランチに戻る

## コンフリクトの扱い

rebase がコンフリクトで止まったら、`git status` と `git diff` で衝突しているファイルを確かめる。

**設定の `## 自動生成ファイル` に当たるファイルだけが衝突している場合**は、設定のコマンドで作り直す。

1. 設定のコマンドを実行する
2. 作り直したファイルを `git add` する
3. 衝突していなかったファイルまで作り直しで変わったら、`git add` せずに止まって報告する
4. `GIT_EDITOR=true git rebase --continue` で進める

**それ以外の衝突は、両方の意図がコードから読み取れて解き方が1つに決まるときだけ自分で解く**。解いた後に、どう解いたかを差分で見せる。判断がつかなければ止まり、衝突箇所と考えられる解き方を示して聞く。選べる道は次の3つになる。

- 示した解き方で進める
- ユーザーが自分で解く（解き終えたら声をかけてもらう）
- `git rebase --abort` でやめる。abort した後は、バックアップブランチとの差が無いことを `git diff <backup> <branch>` で確かめる

## rebase だけを頼まれた場合

上流のブランチがこの skill の外で既に書き換えられていると、書き換える前の上流の位置を指すバックアップが無い。その場合は手順 7 の `<upstream_backup>` の代わりに、上流の reflog から分岐点を求める。

```sh
git merge-base --fork-point <upstream> <branch>
```

求めた分岐点と、載せ直す commit の一覧（`git log --oneline <分岐点>..<branch>`）を見せ、意図した commit だけが並んでいるか確かめてもらってから rebase する（🟡）。reflog が残っていないなどで分岐点が求まらなければ、推測せずに聞く。
