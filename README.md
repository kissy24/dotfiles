<p align="center">
  <img src="assets/dotfiles.svg" width="88" alt="端末と設定スライダーのアイコン">
</p>

<h1 align="center">Dotfiles</h1>

<p align="center">macOS・Ubuntu・WSL 向けの設定ファイルとセットアップ用スクリプトです。</p>

## 前提

- macOS は Apple Command Line Tools が必要です。Ubuntu/WSL では [APT の前提パッケージ](packages/apt.txt) の不足分を `apt-get` で導入します。
- macOS のGUI移行では、setupが未導入で衝突のないGUIを追加し、pkgupdはmise所有のGUIだけを更新します。Homebrew所有のアプリやフォントは[移行手順](docs/migrate-homebrew-to-mise.md)に沿って移します。
- WSL は `.wslconfig` の設定によって Linux GUI が無効になる場合があります。

## セットアップ

```sh
./setup.sh
```

初回は共通ツールを導入します。このリポジトリの開発に使う OSV-Scanner も導入するには `./setup.sh --dev` を実行してください。以後は `./setup.sh` だけで選択が引き継がれます。

既存の設定をバックアップして置き換える場合は `./setup.sh --force` を使います。`--dev` と併用できます。完了後にターミナルを再起動してください。

`--dev` は `${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d/dev.toml` に管理リンクを作成します。同じディレクトリの `local.toml` は PC 固有の設定に使えます。このファイルは `setup.sh`、`pkgupd`、`uninstall.sh` の管理対象外です。

## 更新

```sh
pkgupd
```

共通ツールと、`--dev` で導入した開発ツールを更新します。`local.toml` で追加したツールは `mise upgrade --global --no-prune <tool>` で個別に更新できます。

個別に復旧する場合は、mise のツールに `mise install <tool>`、Ubuntu/WSL の前提パッケージに `sudo apt-get install --no-upgrade --no-remove -- <package>` を使えます。

## 解除

```sh
./uninstall.sh
```

設定リンクを解除します。導入済みツール、アプリ、フォントとバックアップは残ります。
Windows側の `.wslconfig` は、パスと内容がこのWSL環境の配備記録と一致する場合だけ削除します。

## mise 設定の再生成

設定リンクの定義や `packages/apt.txt` を変更したら、対応する mise 設定を再生成してください。

```sh
bash scripts/generate-mise.sh dotfiles > dotfiles.toml
bash scripts/generate-mise.sh apt > packages/apt.toml
```

---

[MIT License](LICENSE)
