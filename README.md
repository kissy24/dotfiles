<p align="center">
  <img src="assets/dotfiles.svg" width="88" alt="端末と設定スライダーのアイコン">
</p>

<h1 align="center">Dotfiles</h1>

<p align="center">macOS・Ubuntu・WSL 向けの設定ファイルとセットアップ用スクリプトです。</p>

## 導入

Homebrew を用意してから実行してください。必要なパッケージを導入し、設定ファイルへのリンクを作成します。

Rio ではリガチャ対応の UDEV Gothic NFLG を使います。macOS ではセットアップ時に導入され、単体でも `brew install --cask font-udev-gothic-nf` で追加できます。Ubuntu や Windows では [公式リリース](https://github.com/yuru7/udev-gothic/releases) の `UDEVGothic_NF_*.zip` を展開し、`UDEVGothicNFLG-*.ttf` を Rio を実行する OS にインストールしてください。WSL から使う場合は Windows 側に導入します。

WSL では `.wslconfig` が適用されると、Linux GUI が無効になる場合があります。

```sh
./setup.sh
```

<details>
<summary>AI への質問例</summary>

```text
`setup.sh` と関連スクリプトを読み、この環境で必要な事前準備と既存設定への影響を教えてください。
WSL なら `.wslconfig` で Linux GUI が無効になる条件も確認してください。
環境が不明なら質問し、セットアップや設定変更はしないでください。
```

</details>

## 既存環境の設定リンクを移行

チェックアウト内の管理対象は `config/` と `bin/` にあります。ホーム側の配置先は従来どおりです。たとえば `~/.config/herdr/config.toml` は `config/herdr/config.toml` を参照し、その横に Herdr が保存するセッションやソケットはホーム側に残ります。GitHub CLI と Lazygit も `config.yml` だけをリンクします。

チェックアウトを更新したら、パッケージを再インストールせずに設定リンクを配備できます。

```sh
./scripts/deploy-config.sh
```

`~/.config` 全体をこのチェックアウトの旧 `.config` にリンクしている場合は、設定を書き込む Herdr、Rio、Raycast などのアプリを終了してから明示的に移行してください。Python 3 が必要です。

```sh
./scripts/deploy-config.sh --migrate-config
```

チェックアウトに残る旧 `.config` の実ディレクトリをそのままホームに移動するため、同じファイルシステムにあることが必要です。既存の個別設定と別の場所を指すリンクは保持します。移動後に参照先が変わりうるリンクは警告に表示されるので、アプリを再開する前に確認してください。通常の配備と `--force` は `~/.config` の親リンクを保持します。

旧 GitHub CLI・Lazygit のディレクトリに外向きの相対リンクやソケットなどの特殊ファイルがある場合や、旧チェックアウトに `config.yml` が再作成されている場合は、そのディレクトリへのリンクを保持します。

元の親リンクは `~/.config.backup-*/original` に残ります。移行中にアプリが `~/.config` を作成して失敗した場合は、アプリを終了し、その `~/.config` を別名に退避してから、今回の `original` を `~/.config` に戻し、移行を再実行してください。

移行を戻すには、再度アプリを終了し、`~/.config` の実ディレクトリをチェックアウトの旧 `.config` に戻してから、今回の `original` を `~/.config` へ移動してください。戻し先に既に `.config` がある場合は、その内容を確認してから作業してください。個別設定の移行や `--force` で退避した元の設定も、配備先のリンクを外してから対応する `*.backup-*/original` を元の位置へ移動すると復元できます。

## 更新

管理対象のツールやパッケージを更新します。更新を見送っても、旧版やキャッシュは整理されます。

```sh
pkgupd
```

<details>
<summary>AI への質問例</summary>

```text
`bin/pkgupd` を読み、更新対象と確認が必要な操作を教えてください。
更新を見送っても自動で整理される旧版やキャッシュも説明してください。
環境が不明なら質問し、更新や削除はしないでください。
```

</details>

## 解除

管理対象の設定リンクを解除します。パッケージとバックアップは残ります。

Windows 側の `.wslconfig` は、パスと内容がこの WSL 環境の配備記録と一致する場合だけ削除します。

```sh
./uninstall.sh
```

## ライセンス

[MIT License](LICENSE)
