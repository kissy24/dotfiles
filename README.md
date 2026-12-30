<p align="center">
  <img src="assets/dotfiles.svg" width="88" alt="端末と設定スライダーのアイコン">
</p>

<h1 align="center">Dotfiles</h1>

<p align="center">macOS・Ubuntu・WSL 向けの設定ファイルです。</p>

## 前提

- Git 2.19 以降と Homebrew を使わずに導入した mise 2026.12.18 以降が必要です。macOS では先に Apple Command Line Tools を導入してください。[mise のインストール](https://mise.jdx.dev/installing-mise.html)
- Homebrew で Rio や UDEV Gothic を導入済みの場合は、先に所有状態を確認してください。[Cask の移行手順](docs/migrate-homebrew-to-mise.md)
- WSL の `.wslconfig` によっては Linux GUI が無効になります。

## セットアップ

```sh
mise bootstrap --from https://github.com/kissy24/dotfiles.git --from-dir "$HOME/.dotfiles"
```

チェックアウト済みの場合は、そのルートで実行します。

```sh
mise trust
mise bootstrap --dry-run
mise bootstrap
```

パッケージ、設定リンク、共通ツールを導入します。途中で停止した場合は適用済みの変更が残ります。既存リンクは張り替えられ、親ディレクトリがリンクならその先に書き込む場合があります。競合を確認したうえで設定リンクを置き換えるには `mise bootstrap --force-dotfiles` を使います。mise が置き換える実ファイルやディレクトリは状態ディレクトリに退避されます。[mise の競合とバックアップ](https://mise.jdx.dev/dotfiles/managed.html#conflicts)

OSV-Scanner を使う場合は、チェックアウトで初回に `mise -E dev trust` を実行し、導入は `mise -E dev bootstrap`、実行は `mise -E dev exec -- osv-scanner` のように毎回 `-E dev` を指定します。PC 固有の設定には `${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d/local.toml` を使えます。導入後はターミナルを再起動してください。

旧版が作った開発用リンクが残っている場合は、元のチェックアウトのルートでリンク先が一致したものだけ解除してください。

```sh
dev_link="${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d/dev.toml"
if [ "$(readlink "$dev_link" 2>/dev/null)" = "$(pwd -P)/config/mise/dev.toml" ]; then
    unlink "$dev_link"
fi
```

## 更新

```sh
pkgupd
```

`pkgupd` による mise ツールの更新対象は共通ツールです。開発用には `mise -E dev upgrade osv-scanner`、`local.toml` で追加したツールには `mise upgrade --global --no-prune <tool>` を使えます。

個別に復旧する場合は、mise のツールに `mise install <tool>`、Ubuntu/WSL の前提パッケージに `sudo apt-get install --no-upgrade --no-remove -- <package>` を使えます。

## 解除

配備元のチェックアウトで、設定リンクを解除します。

```sh
mise dot unapply --dry-run
mise dot unapply
```

Windows 側の `.wslconfig` は WSL 内で `bash scripts/install-wsl-config.sh remove` を実行すると、パスと内容が配備記録に一致する場合だけ解除できます。

---

[MIT License](LICENSE)
