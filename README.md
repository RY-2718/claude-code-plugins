# ry2718-plugins

個人用の Claude Code plugin 置き場。1リポジトリに複数の plugin を持ち、
`.claude-plugin/marketplace.json` が一覧を宣言する。

| plugin         | 内容                                                                   |
| -------------- | ---------------------------------------------------------------------- |
| `workflow-kit` | 設計 → 実装 → レビュー → 説明を決まった手順で通すワークフロー skill 群 |

## 使う

### 導入

```
claude plugin marketplace add RY-2718/claude-code-plugins
claude plugin install workflow-kit@ry2718-plugins
```

marketplace 名を付けた `workflow-kit@ry2718-plugins` の形で指定する。
名前だけでも通るが、同名の plugin が別の marketplace にあると解決先が変わる。

更新は `claude plugin update workflow-kit`。

### プロジェクトごとの設定

入れたら、使いたいプロジェクトで一度だけ実行する。

```
/workflow-kit:setup
```

`.claude/workflow-kit/config/<skill>.md` が作られる。
**調べて分かることは聞かれない。**
設定が薄いのは不足ではなく、リポジトリを見れば分かる範囲が広いということ。

### workflow-kit の skill

| コマンド                        | 何をするか                                             |
| ------------------------------- | ------------------------------------------------------ |
| `/workflow-kit:work-issue`      | 作業対象を1つ選び、プラン → 実装 → 自己点検 → 説明とレビュー → コミットを通す。既定は標準コースで、小さい変更は軽量コース、設計を重く詰めるなら `--full`。プランのファイルから始めることと、実装だけを頼むこと（`--implement-only`）もできる |
| `/workflow-kit:risk-review`     | 対象ごとに立てたリスク軸で、プランや差分を並列レビューする |
| `/workflow-kit:diff-review`     | 差分をレビューし、指摘をファイルに書き出す             |
| `/workflow-kit:explain-changes` | 変更が何で、どこから読み、どこに注意すべきかを説明する。説明はファイルにも書き、読みながらの質問の答えをそこへ書き足す。commit ごとにも説明できる（`--by-commit`） |
| `/workflow-kit:grill-me`        | 設計を詰めるために徹底的に質問する                     |
| `/workflow-kit:writing`         | 日本語で文章を書く・直すときの規律を読み込む           |
| `/workflow-kit:fixup`           | 変更を commit に振り分けて fixup し、autosquash と下流ブランチの rebase まで行う |
| `/workflow-kit:triage-comments` | 受けたレビューコメントを実コードと照らし合わせて仕分け、返信文案を出す |
| `/workflow-kit:task-status`     | 作業の状態ファイル（`status.md`）を今の状態に書き直し、次のセッションに渡す1行を出す |
| `/workflow-kit:archive`         | マージ済みの作業を片付ける。残す設定なら記録（`record.md`）を書いて archive 先に移し、残さない設定なら作業ディレクトリごと消す |
| `/workflow-kit:review-mark`     | 読んだ変更をステージする運用を支える。前のターンの差分を見せ、差分ツールで開くコマンドを出す |
| `/workflow-kit:setup`           | 設定ファイルを作る / 更新する                          |

同名の skill が他に無ければ `/setup` のように名前空間を省いても呼べるが、
確実なのは付けた方。

`work-issue` は他の4つを呼ぶ。単体でも使えるが、`grill-me` 以外は
`work-issue` から呼ばれることを前提に役割分担している。

`work-issue` の進め方は3つある。最初に対象を読んで、どれで進めるかを1〜2行で伝えてくる。

| 進め方 | 向いている作業 | ユーザーが読むもの |
| --- | --- | --- |
| 標準コース（既定） | 方針は見えていて、プランは読んで納得しておきたいふつうの大きさの機能 | 短いプラン、作り終えた後の説明と変更 |
| 軽量コース | 数ファイル・数十行で、新しい名前も戻しにくい変更も無い修正 | 数行の方針と、変更の要点 |
| フルコース（`--full`） | 設計を `grill-me` と `risk-review` で詰めてから作る重い実装 | プラン、レビュー修正ループを通した後の説明 |

標準コースでは、プラン（決めたこと・決めていないこと・やらないこと・完成の定義）を承認すると、途中で止まらずに作り切る。
渡す前に、テストの過剰・冗長なコメント・名前を自己点検で直す。プロジェクト固有の点検項目は config の `## 自己点検` に書ける。
作り終えたら説明を見せ、その間に `diff-review` を裏で走らせる。説明を読みながら出した指摘と `diff-review` の指摘は、同じ一覧で ID を付けて扱う。
プランは承認した時点で凍結し、書き換えない。指摘がプランの穴だった場合は、決めたことを `history.md` に追記し、同じ穴の影響を受けた箇所を一覧にしてから直す。

標準コースに入れるのは、作るものを数行で言えるようになってからでよい。方式の選択が割れているなら、`work-issue` が `grill-me` を呼ぶかを判断する。会話で決めたプランは `/work-issue <plan.md>` で渡せる。

`diff-review` は、引数の後ろに文章で重点を書ける（例：`/workflow-kit:diff-review develop サーバー側を厚く、フロントは致命的なものだけ`）。
ユーザーが見送った指摘は出力先の見送り台帳（既定は `review-skipped.md`）に記録され、次の回からは挙がらない。
プロジェクト全体で指摘しない種類のものは、config の `## 指摘しない前提` に書く。

`fixup`、`triage-comments`、`task-status`、`archive`、`review-mark` の5つもこの系列から外れている。
git の操作と作業の区切りを扱う skill で、いずれ別の plugin に分ける可能性がある。

#### 作業ディレクトリのファイル

作業ごとに作業ディレクトリを1つ作り、プラン、状態ファイル、レビュー結果、説明などをそこに置く。
置き場は `.claude/workflow-kit/config/common.md` の `## 作業ディレクトリ` で決める（無ければ `tmp/<タスク名>/`）。

ファイルは種類ごとに寿命が決まっていて、マージの後に `archive` がその表に従って片付ける。表は `plugins/workflow-kit/references/task-files.md` にある。

- 状態ファイル（`status.md`）は、ブランチが生きている間の状態と次にやることを持つ。状態が変わるたびに全体を書き直し、archive のときに消える。引き継ぎ専用のファイルは作らない
- プランは承認した時点で凍結し、その後の判断は `history.md` に時系列で追記だけする
- 終わった作業を残すかどうかは、`common.md` の `## archive 先` で決める。残すなら、後から読み返すための記録（`record.md`）を、archive のときに凍結したプラン・`history.md`・commit から書く。`record.md` は時系列ではなく、最終的な決定と棄却した案をまとめる
- 説明ファイルや diff-review の結果のように差分から作り直せるものは、archive のときに消す

`common.md` があるリポジトリでは、セッションの開始時（起動、再開、`/clear`、要約の後）に、今のブランチの状態ファイルを hook が Claude に渡す。

`review-mark` は、読んだ変更をステージして印を付ける運用のための skill と hook である。
リポジトリに `.claude/workflow-kit/config/review-mark.md`（空でよい）を置いたときだけ hook が動く。
有効にすると、Claude は index を変えなくなる。まとまった指摘に対応するときは、これから変えるファイルに未ステージの変更があれば、編集を始める前に、先にステージするかを1回だけ聞いてくる。単発の指摘では聞かない。
`fixup` も、ステージ済みの変更だけを読んだものとして扱う。

`writing` はこの系列から外れている。`work-issue` 配下の skill は規律を自分で読むので、
`writing` を呼ばない。この skill が要るのは、ワークフローの外で日本語を書く場面である。

#### レビュー系 skill の使い分け

3つが近い位置にあるので、答える問いで分けている。

| skill         | 答える問い                           | 対象             |
| ------------- | ------------------------------------ | ---------------- |
| `diff-review` | この差分にバグと保守性の問題があるか | コード差分       |
| `risk-review` | この変更や判断が孕むリスクは何か     | プラン・差分     |
| `grill-me`    | 決めるべきことが決まっているか       | プラン・設計判断 |

`grill-me` と `risk-review` の境界は、答えを誰が持っているかにある。
`grill-me` は答えをユーザーが持つ前提で対話的に聞き、調べれば分かることは聞かない。
`risk-review` はその調べれば分かる側を、非対話で自分で調べて判定を出す。

## 開発する

### ローカルで試す

パスは `./` から始める。`claude plugin marketplace add .` は形式エラーになる。

```
claude plugin marketplace add ./ --scope local
claude plugin install workflow-kit@ry2718-plugins --scope local
```

`--scope local` なので、登録先は `.claude/settings.local.json` に閉じる。
確認が済んだら次の2つで戻せる。

```
claude plugin uninstall workflow-kit --scope local
claude plugin marketplace remove ry2718-plugins
```

`claude plugin details workflow-kit` は、常時かかるコストと呼び出しごとのコストを
component 単位で出す。記述を増やすときの判断材料になる。

### plugin を足す

`plugins/<name>/` を作り、`marketplace.json` の `plugins` にエントリを1つ足す。

### バージョンを置いていない理由

`plugin.json` に `version` を書くと、plugin はその文字列にピン留めされる。
bump するまで、何をコミットしても利用者には届かない。
省略すると commit SHA がバージョンになり、コミットするたびに更新が配られる。
個人用で頻繁に手を入れる前提なので、後者を選んでいる。

この選択のため、`claude plugin validate --strict` は version 未指定の警告で失敗する。

### workflow-kit の構成

```
plugins/workflow-kit/
├── .claude-plugin/
│   └── plugin.json           マニフェスト
├── DESIGN.md                 なぜその形なのかの記録（実行時には読まれない）
├── hooks/
│   └── hooks.json            review-mark と task-status の hook（有効なリポジトリでだけ動く）
├── agents/
│   ├── change-explainer.md   説明担当（親コンテキストを汚さないため隔離する）
│   ├── critic.md             リスク軸ごとの評価担当（read-only、モデルは呼び出し側が選ぶ）
│   ├── diff-reviewer.md      レビュー担当（親コンテキストを汚さないため隔離する）
│   ├── implementer.md        実装担当
│   └── record-writer.md      archive のときに記録を書く担当
├── references/               複数の skill が Read する共通手順
│   ├── environment.md        設定の読み方と環境の発見
│   ├── diff-target.md        引数から対象差分を決める
│   ├── writing.md            人間向けに書く文章の規律（呼び出し元が読む節を指定する）
│   ├── naming.md             識別子の名前の規律（writing skill と implementer が読む）
│   ├── task-files.md         作業ディレクトリのファイルの種類と寿命
│   └── self-check.md         渡す前の自己点検の項目（work-issue が使い、diff-review もテストの節を読む）
└── skills/
    ├── work-issue/           設計→実装→レビュー→説明のオーケストレーション（SKILL.md は入口とコースの判定、手順は course-*.md・plan.md・procedures.md）
    ├── risk-review/          リスク軸を立てて critic を並列に走らせる（著者が呼ぶときだけ author.md を読む）
    ├── diff-review/          差分レビュー（SKILL.md はランチャー、protocol.md が手順本体、background.md・skip-ledger.md は場面ごとに親が読む）
    ├── explain-changes/      変更の説明（diff-review と同じ分け方）
    ├── grill-me/             設計を詰めるための問答
    ├── writing/              文章の規律を読み込む入口（実体は references/writing.md）
    ├── fixup/                変更の振り分け・fixup・autosquash・下流ブランチの rebase（rebase.md は頼まれたときだけ読む）
    ├── triage-comments/      受けたレビューコメントの仕分けと返信文案
    ├── task-status/          状態ファイルを書き直す（scripts/session-start.sh が開始時に状態ファイルを渡す）
    ├── archive/              マージ済みの作業の記録を書いて片付ける
    ├── review-mark/          読んだ変更をステージする運用の支援（scripts/review-mark.sh）
    └── setup/                プロジェクトごとの設定を作る
```

### 設計上の判断

`workflow-kit` がなぜその形をしているかは [plugins/workflow-kit/DESIGN.md](plugins/workflow-kit/DESIGN.md) にまとめてある。
手を入れる前に読むと、既に検討して捨てた形を作り直さずに済む。
