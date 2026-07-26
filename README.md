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
| `/workflow-kit:work-issue`      | 作業対象を1つ選び、設計 → 実装 → レビュー → 説明を通す |
| `/workflow-kit:diff-review`     | 差分をレビューし、指摘をファイルに書き出す             |
| `/workflow-kit:explain-changes` | 変更が何で、どこから読み、どこに注意すべきかを説明する |
| `/workflow-kit:grill-me`        | 設計を詰めるために徹底的に質問する                     |
| `/workflow-kit:setup`           | 設定ファイルを作る / 更新する                          |

同名の skill が他に無ければ `/setup` のように名前空間を省いても呼べるが、
確実なのは付けた方。

`work-issue` は他の3つを呼ぶ。単体でも使えるが、`grill-me` 以外は
`work-issue` から呼ばれることを前提に役割分担している。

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
├── agents/
│   ├── diff-reviewer.md      レビュー担当（親コンテキストを汚さないため隔離する）
│   └── implementer.md        実装担当
├── references/               複数の skill が Read する共通手順
│   ├── environment.md        設定の読み方と環境の発見
│   └── diff-target.md        引数から対象差分を決める
└── skills/
    ├── work-issue/           設計→実装→レビュー→説明のオーケストレーション
    ├── diff-review/          差分レビュー（SKILL.md はランチャー、protocol.md が手順本体）
    ├── explain-changes/      変更の説明
    ├── grill-me/             設計を詰めるための問答
    └── setup/                プロジェクトごとの設定を作る
```

### 設計上の判断

読む人が後から迷いやすい点を、根拠とともに残しておく。

- **`diff-review` だけが手順を別ファイルに分けている。**
  レビュー手順は長く、親コンテキストに載せる価値がない。
  `SKILL.md` をランチャーに留め、`protocol.md` はサブエージェントだけが読む。
  結果として `diff-review` の呼び出しコストは `explain-changes` の 1/3 程度に収まっている。
- **`implementer` にだけ `model: sonnet` を指定している。**
  実装はプランに従う仕事なので、モデルを1段下げても質が落ちにくい。
  `diff-reviewer` は判断の重さが質に直結するため、指定を置かず親のモデルを継承させる。
- **`references/` は複数の skill から Read される。**
  パスは呼び出し側で `${CLAUDE_PLUGIN_ROOT}` を使って書く。
  この置換が効くのは skill と agent の本文だけで、
  Read ツールで読んだファイルの中では展開されない。
  そのため `protocol.md` は自分でパスを持たず、`diff-reviewer.md` が持つ名前を参照している。
