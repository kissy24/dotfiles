# Homebrew から mise への移行

CLIはmise、macOSアプリとフォントはmiseの `brew-cask` パッケージで管理します。詳細は [miseの公式資料](https://mise.jdx.dev/bootstrap/packages/brew-cask.html)を参照してください。

## 1. 棚卸し

最初の端末でHomebrewが使える状態のまま、一覧とprefixを記録します。最初の端末はGUI解除まで開いたままにします。

```sh
inventory_dir=$(mktemp -d "${TMPDIR:-/tmp}/brew-migration.XXXXXX")
brew list --formula
brew list --cask
brew tap
brew --prefix | tee "$inventory_dir/prefix"
brew bundle dump --file "$inventory_dir/Brewfile"
```

新規一時ディレクトリに保存するため、既存Brewfileは上書きしません。`brew --prefix` の値は、HomebrewがPATHから消えた後に公式uninstallerへ渡します。

## 2. CLIを移す

同じ端末で、リポジトリのルートからsetupします。既存mise設定が保持されて取り込まれなかった場合は必要な設定を統合して再実行します。日常のPATHから `brew shellenv` を外し、シェルを再起動して別端末を開きます。最初の端末は閉じないでください。

```sh
./setup.sh
```

新しい端末で確認します。`git` は `/usr/bin/git` であること、必要なCLIはそれぞれ `mise which` で確認します。普段の作業ができるまでHomebrewを削除しないでください。

```sh
command -v mise
command -v git
mise doctor
mise which nvim
```

CLIの個別追加・版指定・更新・削除・復旧にはmise標準コマンドを使います。例: `mise use -g ripgrep@latest`、`mise upgrade ripgrep`、`mise uninstall ripgrep@15.1.0`（削除対象の導入版を指定）、`mise install`（設定記載のツールを復旧）。7日待機は公開日時を取得できるバックエンドでのmise CLI版解決、uvのpre-commit更新、Bunの依存ロック更新に適用されます。GUI caskは対象外です。

## 3. GUIとHomebrewを移す

最初の端末に戻ります。シェル再起動や別端末から続ける場合、変数は引き継がれないため、棚卸しで記録した一時ディレクトリのパスから `inventory_dir` を設定し直してください。

アプリとフォントの所有者、設定・データ・ライセンスを確認して必要なものをバックアップします。Apple SiliconとIntelのどちらでもmiseのCaskroomは `/opt/homebrew/Caskroom` です。共有prefixを丸ごと削除するとmiseのcaskも失うおそれがあります。既存フォントがある場合setupは重複導入を保留するため、配置先も確認してください。

Homebrewが使える間に、移行対象の `rio` と `font-udev-gothic-nf` だけを一覧で照合し、必要なら一つずつ公式の `brew uninstall --cask rio` または `brew uninstall --cask font-udev-gothic-nf` で解除します。`--zap` は使いません。設定とデータを先にバックアップしてください。

公式uninstallerをリポジトリ外の一時ディレクトリへ保存し、内容を読んでから、記録したprefixに対するdry-runを確認します。公式スクリプトは `--path PATH` と `--dry-run` をサポートします。

```sh
uninstaller="$inventory_dir/homebrew-uninstall.sh"
curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/uninstall.sh -o "$uninstaller"
less "$uninstaller"
prefix=$(cat "$inventory_dir/prefix")
/bin/bash "$uninstaller" --dry-run --path "$prefix"
```

表示を確認した場合だけ、同じ端末でdry-runを外して実行します。uninstallerはHomebrewのパッケージも削除します。

```sh
/bin/bash "$uninstaller" --path "$prefix"
```

残存物があれば再実行せず、出力とprefix内の所有者を確認してください。[公式uninstaller](https://github.com/Homebrew/install/blob/HEAD/uninstall.sh)に説明があります。

## 4. miseで再セットアップ

HomebrewがPATHと標準prefixから検出されない状態でsetupを再実行します。GUIの所有権、アプリの動作、フォント重複を確認し、最後にJSON状態を確認します。

```sh
./setup.sh
mise bootstrap packages status --json
```

GUIが保留または失敗した場合は原因を直してsetupを再実行します。CLIは `mise install` で復旧できます。
