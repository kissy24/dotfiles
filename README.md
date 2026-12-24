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

<details>
<summary>AI への質問例</summary>

```text
`setup.sh` と関連スクリプトを読み、この環境で必要な事前準備と既存設定への影響を教えてください。
WSL なら `.wslconfig` で Linux GUI が無効になる条件も確認してください。
環境が不明なら質問し、セットアップや設定変更はしないでください。
```

</details>

## 既存環境の設定リンクを移行

`~/.config` 全体の旧リンクから個別リンクへ移行する場合は、アプリを終了してから明示的に移行します。Herdr の設定ファイルだけをリンクし、セッションやソケットなどのローカル状態はホーム側に残します。Raycast など他のアプリの状態もリポジトリ外に保ちます。詳しい手順、状態の判別、確認と復旧は[設定リンクの移行ガイド](docs/config-migration.md)を参照してください。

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
