<p align="center">
  <img src="assets/dotfiles.svg" width="88" alt="端末と設定スライダーのアイコン">
</p>

<h1 align="center">Dotfiles</h1>

<p align="center">macOS・Ubuntu・WSL 向けの設定ファイルとセットアップ用スクリプトです。</p>

## 導入

Homebrew を用意してから実行してください。必要なパッケージを導入し、設定ファイルへのリンクを作成します。

WSL では `.wslconfig` が適用されると、Linux GUI が無効になる場合があります。

```sh
./setup.sh
```

設定リンクだけを再配備する場合は `./scripts/deploy-config.sh` を実行します。

<details>
<summary>旧環境で ~/.config 全体をこのリポジトリの .config にリンクしている場合</summary>

設定を書き込むアプリを終了し、`./scripts/deploy-config.sh --migrate-config` を実行します。Python 3 が必要です。旧 `.config` はホームに移動するため、両者が同じファイルシステム上にあることを確認してください。

移行に失敗した場合は、表示された復旧手順に従ってください。移行後はアプリを再開する前にリンクの警告を確認してください。

移行を取り消すには、アプリを終了し、戻し先に既存の設定がないことを確認し、`~/.config` の実ディレクトリをリポジトリの `.config` に戻してから、今回の `~/.config.backup-*/original` を `~/.config` に戻します。

</details>

<details>
<summary>AI への質問例</summary>

```text
`setup.sh` と関連スクリプトを読み、この環境で必要な事前準備と既存設定への影響を教えてください。
WSL なら `.wslconfig` で Linux GUI が無効になる条件も確認してください。
環境が不明なら質問し、セットアップや設定変更はしないでください。
```

</details>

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

---

[MIT License](LICENSE)
