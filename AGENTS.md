# dotfiles の開発ルール

## 開発

- macOS と Ubuntu/WSL に対応し、CPU やユーザーに固有の絶対パスを埋め込まない。
- `pkgupd` などの自動化が使えなくても、既存環境を維持し、公式コマンドで個別に追加・更新・削除・復旧できるようにする。失敗時の動作もテストする。
- 回避策は理由・代替案・保守コスト・撤去条件を示してユーザーの承認を得る。セキュリティと保守性が競合する場合も、変わる保証とコストを示して判断を求める。

## 依存関係

- 導入前に公式の保守状況を確認する。EOL・アーカイブ済み・保守終了の依存は追加せず、Neovim 標準機能など保守中の代替を優先する。例外にはユーザーの明示的な承認を得る。
- Bun と uv の新規レジストリ解決には標準機能で公開後7日間の待機を適用する。
- Homebrew・Mason・Git の固定 SHA は公式配布元で候補を確認する。公開日時不明の通常更新は保留し、コミット日時や推定日時で代用しない。Actions と既存 Git hook の完全 SHA 固定、標準ロックを維持する。
- 緊急修正は対象版・アドバイザリー・理由を PR に記載する。待機の例外は標準ツールで対象を限定し、恒久設定にしない。

## コミットと PR

- `main` への直接コミットやプッシュを避け、作業ブランチから `main` に向けて PR を作成する。
- 依頼対象の変更だけをステージし、Conventional Commits 形式でコミットする。
- PR には変更内容と検証結果を記載する。未実施の検証があれば、その項目と理由も明記する。
- マージはユーザーから明示的な依頼がある場合に限る。

## ローカル検証

変更時は以下を必ず実行する。失敗を無視してコミットせず、実行できない検証と理由を明記する。

```sh
git diff --check
pre-commit run --all-files
pre-commit run betterleaks-working-tree --hook-stage manual --all-files
```

動作変更にはテストを追加・更新し、変更内容に応じて以下も確認する。

- Bash は `bash -n` と ShellCheck、Zsh は `zsh -n` を使う。`.zshrc` は ShellCheck 対象外。
- GitHub Actions は actionlint、JSON・YAML は pre-commit の構文検査を使う。
- Neovim はヘッドレス起動と関連 LSP・プラグインの初期化を確認する。
- 依存変更時は `GITHUB_TOKEN="$(gh auth token)" ./scripts/check-dependency-eol.sh`、公式アドバイザリー、対象の標準監査コマンドで確認する。
- セットアップの動作変更時は `tests/smoke-test.sh` を更新し、実行可能な環境で実行する。

Betterleaks の pre-commit hook と CI の作業ツリー走査を無効化しない。検出除外にはユーザーの明示的な承認を得る。

日常環境を保護するため、検証目的だけでローカルの `./setup.sh --force` やパッケージ削除を実行しない。完全セットアップは GitHub Actions の使い捨て runner で検証する。
