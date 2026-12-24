# 設定リンクの移行

管理対象はリポジトリの `config/` と `bin/` にあり、ホームから個別にリンクします。Herdr の `config.toml` はリポジトリ内を参照し、セッションやソケットなどのローカル状態は `~/.config/herdr/` に残ります。Raycast を含む他のアプリの状態も、リポジトリ外の `~/.config/` に置かれます。GitHub CLI と Lazygit は `config.yml` だけがリンク対象です。

## 1. 更新前に状態と準備を確認する

別マシンでは、まずリポジトリの場所へ移動します。`~/dotfiles` は例なので、実際の場所に読み替えてください。

```sh
cd ~/dotfiles
git status -sb
ls -ld "$HOME/.config"
```

ブランチが `main` で、作業ツリーに自分の変更がないことを確認します。自分の変更があれば、先に内容を保存してください。`~/.config` がリンクなら、リンク先も確認します。

```sh
readlink "$HOME/.config"
```

更新方法は状態に応じてどちらか一方を選びます。

| 状態 | 対応 |
| --- | --- |
| 新規 clone | このガイドの移行は不要です。[README の導入手順](../README.md#導入)を使います。 |
| 通常の `~/.config` ディレクトリ | 手順2の更新後に `./scripts/deploy-config.sh` を実行します。 |
| `~/.config` がこの clone の旧 `.config` を指す親リンク | Herdr、Rio、Raycast など設定を読み書きするアプリを終了し、終了前に macOS の Terminal や Ubuntu/WSL の別ターミナルを用意します。Python 3 が必要です。旧 `.config` とホームは同じファイルシステム上である必要があり、次の出力で clone とホームのデバイスが同じか確認できます。更新済みでリンク先の `.config` が消えていても、移行コマンドは処理できます。pull 後に手順3を実行します。 |
| この clone と無関係な場所を指すリンク | 手順3の移行コマンドは使わないでください。リンク先を確認し、必要な設定を保護してから、`~/.config` の配置を決めます。移行コマンドはこの clone の旧 `.config` を指すリンク専用です。 |

親リンクの場合は pull 前に確認します。

```sh
df -P "$HOME" "$PWD"
```

## 2. リポジトリを更新する

```sh
git pull --ff-only origin main
```

競合やローカル変更で更新できない場合は、その理由を解消してから続けてください。`--force` は不要です。

通常の `~/.config` ディレクトリなら、更新後に個別リンクを配備して完了です。

```sh
./scripts/deploy-config.sh
```

## 3. 旧 `~/.config` 親リンクを移行する

この手順は、`~/.config` がこの clone の旧 `.config` を指していた場合だけ実行します。移行中にアプリが `~/.config` を作ると処理が止まることがあります。

```sh
./scripts/deploy-config.sh --migrate-config
```

このコマンドは旧 `.config` の実ディレクトリをホームへ移し、元の親リンクを `~/.config.backup-*/original` に保存した後、管理対象の個別リンクも配備します。旧 `.config` が既に消えていれば、空の `~/.config` を用意します。既存の個別設定と別の場所を指すリンクは保持されます。移動で参照先が変わりうるリンクは警告されるため、アプリを再開する前に確認してください。

通常配備や `--force` だけでは `~/.config` の親リンクは移行されません。旧 GitHub CLI・Lazygit ディレクトリに外向きの相対リンクやソケットなどの特殊ファイルがある場合、または旧 clone の `config.yml` が再作成されている場合、そのディレクトリのリンクは保持されます。表示された警告を確認し、必要なら設定ファイルを手動で整理してください。

## 4. 確認する

```sh
ls -ld "$HOME/.config" "$HOME/.config/herdr" "$HOME/.config/herdr/config.toml"
```

`~/.config` と `~/.config/herdr` は実ディレクトリ、`~/.config/herdr/config.toml` はこの clone の `config/herdr/config.toml` を指すリンクであることを確認します。Herdr のセッションやソケットなどが `~/.config/herdr/` に残り、旧 clone の `.config` 配下に戻っていないことも確認してから、アプリを起動します。ほかの管理リンクは `scripts/lib/dotfiles.sh` の一覧に従って作られます。`.zshenv` などホーム側に自分の実ファイルがありリンクが作られない場合は、既存ファイルを保護する正常な動作です。

## 失敗時と復旧

移行中にアプリが `~/.config` を作って失敗した場合は、アプリを終了し、新しくできた `~/.config` を別名に退避します。今回作られた `~/.config.backup-*/original` を `~/.config` に戻し、移行を再実行してください。

移行を取り消す場合もアプリを終了します。今回のバックアップにある `original` は旧親リンクです。リポジトリ直下に `.config` が存在しないことを確認します。既にあれば作業を止め、内容を確認して別名に退避します。ホームの `~/.config` ディレクトリをリポジトリ直下の `.config` に移し、今回の `original` を `~/.config` に戻します。個別設定の移行や `--force` で作られた `*.backup-*/original` は、対応する配備先リンクを外してから元の位置へ戻せます。
