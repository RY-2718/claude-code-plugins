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
| `/workflow-kit:risk-review`     | 対象ごとに立てたリスク軸で、プランや差分を並列レビューする |
| `/workflow-kit:diff-review`     | 差分をレビューし、指摘をファイルに書き出す             |
| `/workflow-kit:explain-changes` | 変更が何で、どこから読み、どこに注意すべきかを説明する |
| `/workflow-kit:grill-me`        | 設計を詰めるために徹底的に質問する                     |
| `/workflow-kit:setup`           | 設定ファイルを作る / 更新する                          |

同名の skill が他に無ければ `/setup` のように名前空間を省いても呼べるが、
確実なのは付けた方。

`work-issue` は他の4つを呼ぶ。単体でも使えるが、`grill-me` 以外は
`work-issue` から呼ばれることを前提に役割分担している。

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
├── agents/
│   ├── critic.md             リスク軸ごとの評価担当（read-only、モデルは呼び出し側が選ぶ）
│   ├── diff-reviewer.md      レビュー担当（親コンテキストを汚さないため隔離する）
│   └── implementer.md        実装担当
├── references/               複数の skill が Read する共通手順
│   ├── environment.md        設定の読み方と環境の発見
│   ├── diff-target.md        引数から対象差分を決める
│   └── writing.md            人間向けに書く文章の規律（呼び出し元が読む節を指定する）
└── skills/
    ├── work-issue/           設計→実装→レビュー→説明のオーケストレーション
    ├── risk-review/          リスク軸を立てて critic を並列に走らせる
    ├── diff-review/          差分レビュー（SKILL.md はランチャー、protocol.md が手順本体）
    ├── explain-changes/      変更の説明
    ├── grill-me/             設計を詰めるための問答
    └── setup/                プロジェクトごとの設定を作る
```

### 設計上の判断

読む人が後から迷いやすい点を、根拠とともに残しておく。

- **`risk-review` の軸は固定せず、対象ごとに立てる。**
  `diff-review` の5走査は差分の網羅を保証する固定の読み方であり、毎回同じ結果に近づくため
  `第N回` の残存 / 解消の追跡が意味を持つ。`risk-review` の軸はその変更にしか
  当てはまらない仮説なので、網羅の保証と引き換えに、固定走査では立てられない問いに届く。
  **この2つを1つの skill に混ぜていない**のは、生成される軸が再現性を壊し、
  `diff-review` の追跡機能の前提を崩すためである。
- **`risk-review` は手順を別ファイルに分けていない。**
  `diff-review` が `protocol.md` を分けられるのは、手順を実行するのがサブエージェントだけだから。
  `risk-review` の手順は軸を立てて critic を配る親側の仕事なので、分離する先が無い。
  critic が使う評価手順は `critic.md` が持っている。
- **`risk-review` のリスク軸は、対象の著者が呼ぶときだけ cold な critic に立てさせる。**
  critic は Phase 2 から参加するため、軸の甘さを補正できない。
  `work-issue` から呼ばれる場合、軸を立てる親はプランの著者そのものになる。
  プランが cold start で実装できる自己完結性を要求されているので、cold な軸出しも成立する。
- **`risk-review` は OK / Warning / Critical、`diff-review` は 高 / 中 / 低 を使う。**
  測っている対象が違う。`diff-review` の重大度は具体的な欠陥1件に対する対応の要否であり、
  指摘が書かれていること自体が問題の存在を意味するので OK に相当する値を必要としない。
  `risk-review` の判定は軸に対するもので、「調べた結果この軸では問題が無かった」を
  表現する値が必須になる。語彙を揃えると、この違いが消える。
- **`critic` にモデルを指定していない。**
  軸の性質によって必要な能力が変わるため、`risk-review` が起動ごとに選ぶ。
  ここで固定すると、使えるモデルの構成が変わるたびにこのファイルを触ることになる。
- **`diff-review` だけが手順を別ファイルに分けている。**
  レビュー手順は長く、親コンテキストに載せる価値がない。
  `SKILL.md` をランチャーに留め、`protocol.md` はサブエージェントだけが読む。
  結果として `diff-review` の呼び出しコストは `explain-changes` の 1/3 程度に収まっている。
- **`implementer` にだけ `model: sonnet` を指定している。**
  実装はプランに従う仕事なので、モデルを1段下げても質が落ちにくい。
  `diff-reviewer` は判断の重さが質に直結するため、指定を置かず親のモデルを継承させる。
- **文章の規律は `references/writing.md` に置き、守られたかは cold な critic に確認させる。**
  形式（見出しの構成・表・分量）の規定は各 skill が持っているが、それは読めるかどうかを測らない。
  形式が正しく分量も収まっていて、それでも読めない文章は書ける。
  **規律を書くだけでは足りない**のは、書き手が前後の文脈を知っているために
  自分の文章の読みにくさを判定できないからで、`work-issue` から `risk-review` を呼ぶ経路では
  軸出しのみモードの critic に点検させている。基準は critic の感覚ではなく `writing.md` を渡して与える。
  **点検の対象を `## 散文の規律` に限り、件数に上限を置いている**のは、読みにくさが有無ではなく
  程度で決まるためである。上限が無いと表記の細部で埋まり、ゲート1の手前で書き直しが終わらなくなる。
- **`references/` は複数の skill から Read される。**
  パスは呼び出し側で `${CLAUDE_PLUGIN_ROOT}` を使って書く。
  この置換が効くのは skill と agent の本文だけで、
  Read ツールで読んだファイルの中では展開されない。
  そのため `protocol.md` は自分でパスを持たず、`diff-reviewer.md` が持つ名前を参照している。
