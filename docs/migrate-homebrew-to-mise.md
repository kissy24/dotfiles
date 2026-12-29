# Rioとフォントをmiseへ移す

Homebrew本体を残し、`rio` と `font-udev-gothic-nf` の所有をmiseへ移します。Caskは[mise公式資料](https://mise.jdx.dev/bootstrap/packages/brew-cask.html)を参照してください。

## CLIと初期導入

事前に `brew list --formula`、`brew list --cask`、`brew --prefix` で棚卸しします。既存の Rio やフォントがある場合は、`mise bootstrap` の前に下の手順で所有状態を確認します。コマンドはリポジトリのルートで実行してください。

```sh
mise trust
mise bootstrap --dry-run
mise bootstrap
```

シェルを再起動してCLIを確認します。`git` は `/usr/bin/git`、必要なCLIは `mise which` で実体を確認してください。

```sh
command -v mise
command -v git
mise doctor
mise which nvim
```

CLIを個別に追加・版指定するには `mise use -g ripgrep@latest`、更新には `mise upgrade ripgrep`、削除には `mise uninstall ripgrep@15.1.0`（導入版を指定）、設定記載ツールの復旧には `mise install` を使います。7日待機は公開日時を取得できるバックエンドのCLI版解決、uvのpre-commit更新、Bunの依存ロック更新に適用されます。

## Homebrew所有caskの移行

Rioを終了する前に、macOS標準ターミナルを `Cmd+Space` から開きます。Rioの設定・データとフォントを必要に応じて退避し、標準ターミナルからRioを終了します。各対象について `mise bootstrap packages status --json` で所有状態を確認し、`/opt/homebrew/bin/brew` と `/usr/local/bin/brew` のうち存在する各brewで `brew list --cask --versions rio` と `brew list --cask --versions font-udev-gothic-nf` を照合します。両prefixの `Caskroom/rio/.metadata` と `Caskroom/font-udev-gothic-nf/.metadata` も確認してください。mise statusではIntel/Rosetta側の `/usr/local/Caskroom` は検出できません。両側の所有記録が食い違う、所有者を特定できない、または予期しないファイルがあれば中止します。所有が一方のHomebrewと確定した対象だけ、そのprefixの絶対パスの `bin/brew` で解除します。共有Caskroomでは一覧だけで所有者を判定できません。

RioをHomebrewが所有している場合だけ `HOMEBREW_NO_AUTOREMOVE=1` を付け、確認したprefixの `bin/brew uninstall --cask rio` で解除します。`--zap` は使いません。statusで `missing`、両prefixにmetadataがなく、既存ファイルとの競合もないことを確かめてから `mise bootstrap packages apply brew-cask:rio` を実行します。

statusの `managed_by` が `mise` でRioが起動することを確認してから、フォントへ進みます。miseが誤って `/opt/homebrew/~/.terminfo/72/rio` に置いた場合に `infocmp rio` が失敗することがあります。アプリ内のterminfoを `~/.terminfo/72/rio` にリンクして復旧します。リンク先が存在し、リンク元が存在しない場合だけ実行します。既存リンクやファイルがあれば上書きせず調査してください。

```sh
mkdir -p "$HOME/.terminfo/72"
ln -s /Applications/rio.app/Contents/Resources/72/rio "$HOME/.terminfo/72/rio"
infocmp -x rio
```

後日mise側が修正されたら、修正版が動くことを確認してからこのリンクだけを解除します。

次にフォントを確認します。Homebrew所有の場合だけ `HOMEBREW_NO_AUTOREMOVE=1` を付け、確認したprefixの `bin/brew uninstall --cask font-udev-gothic-nf` で解除します。statusが `missing`、両prefixにmetadataがなく、既存フォントファイルもないことを確かめて `mise bootstrap packages apply brew-cask:font-udev-gothic-nf` を実行します。statusの `managed_by` が `mise` でフォントが表示されることを確認します。問題があれば再実行せずstatusとエラーを調べます。

## 注意

Apple SiliconではHomebrewとmiseが `/opt/homebrew/Caskroom` を共有します。IntelのHomebrew標準prefixは `/usr/local` です。後日Homebrew本体を削除する際、uninstallerはmise所有caskを含むprefix内のファイルを削除します。削除前にmise所有caskを退避し、prefix全体を手動で消さないでください。

`brew install --cask` による復旧は、statusが明示的に `missing` で、両prefixの対象Caskroomディレクトリ、アプリ、フォント、RioのCLIやterminfoが残っていないと確認できた場合だけにします。移行後に `brew doctor` がunbrewedファイルなどを警告する場合があります。CaskroomやアプリをHomebrew管理に戻さず、miseのstatusと動作を確認してください。
