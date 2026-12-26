<p align="center">
  <img src="assets/dotfiles.svg" width="88" alt="端末と設定スライダーのアイコン">
</p>

<h1 align="center">Dotfiles</h1>

<p align="center">macOS・Ubuntu・WSL 向けの設定ファイルとセットアップ用スクリプトです。</p>

## 前提

- macOS は Apple Command Line Tools が必要です。Ubuntu/WSL は `apt-get` を使います。
- macOS のGUI移行では、setupが未導入で衝突のないGUIを追加し、pkgupdはmise所有のGUIだけを更新します。Homebrew所有のアプリやフォントは[移行手順](docs/migrate-homebrew-to-mise.md)に沿って移します。
- WSL は `.wslconfig` の設定によって Linux GUI が無効になる場合があります。

## セットアップ

```sh
./setup.sh
```

既存の設定をバックアップして置き換える場合は `./setup.sh --force` を使います。完了後にターミナルを再起動してください。

## 更新

```sh
pkgupd
```

## 解除

```sh
./uninstall.sh
```

設定リンクを解除します。導入済みツール、アプリ、フォントとバックアップは残ります。
Windows側の `.wslconfig` は、パスと内容がこのWSL環境の配備記録と一致する場合だけ削除します。

---

[MIT License](LICENSE)
