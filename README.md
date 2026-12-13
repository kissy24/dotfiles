# Dotfiles

macOS・Ubuntu/WSL向けの個人開発環境です。RioからHerdrの永続セッションを開き、ZshとNeovimで作業します。共通CLIとGoはHomebrew、Ubuntuの前提ツールはAPT、Neovimの言語サーバーはBunとMason、pre-commitはuvで管理します。

- [パッケージの追加・削除・更新](docs/maintenance.md#パッケージの追加削除更新)
- [プラグインの更新とバージョン指定](docs/maintenance.md#プラグインの更新とバージョン指定)
- [設定変更](docs/maintenance.md#設定の変更と配備)・[移行とトラブルシューティング](docs/maintenance.md#移行とトラブルシューティング)・[アンインストールと復元](#アンインストールと復元)
- [シェル・Herdr・Neovimの日常操作](docs/usage.md)

## 日常の更新

日常の更新には [`pkgupd`](docs/usage.md#パッケージの更新) を使います。Homebrew、Ubuntu/WSLのAPT、uv、Bun、Lazy、Masonを順に確認します。BunのLSPは差分と監査結果を確認してから適用します。旧版・キャッシュは自動整理し、不要な依存の削除は別途確認します。リンクがない場合はcheckoutで `./scripts/deploy-config.sh` を実行してください。

## 導入前に確認すること

| 環境 | 自分で用意するもの |
| --- | --- |
| 共通 | Git、インターネット接続、公式Homebrew。フォント `HackGen Console NF` は端末を表示するOSにインストール |
| macOS | Zsh、Xcode Command Line Tools（`xcode-select --install`）。Rioはセットアップで導入 |
| Ubuntu | `apt-get` と `sudo` が使えるx86_64／arm64環境。Homebrewの導入に必要なパッケージを下記の手順で先に用意 |
| WSL | 上記Linux環境に加えて[Windows版Rio](#windows版rioからwslを開く)。PowerShellの `wsl.exe -l -q` で対象の登録名を確認 |

Homebrewは [公式の導入手順](https://docs.brew.sh/Installation) に従って先に導入し、インストーラーが表示する `brew shellenv` の手順を実行してください。Ubuntuで前提ツールがなければ、先に `sudo apt-get update` と `sudo apt-get install build-essential procps curl file git` を実行します。Zshなど、このリポジトリが使う追加の前提ツールはセットアップが導入します。

CIではApple SiliconのmacOSとUbuntuのx86_64・arm64を検証します。HomebrewはIntel向けの新しいbottleの提供を終了しており、formulaがソースビルドになる場合があります。SonomaはHomebrewの公式サポート範囲外です。利用できる環境はHomebrewのサポートに従います。[Homebrewのサポート範囲](https://docs.brew.sh/Support-Tiers)

Zshは外部プラグインを使いません。入力中の履歴候補と構文の色分けはなくなります。履歴検索は `Ctrl-R`、補完は `Tab` を使えます。[Sheldonからの移行](docs/maintenance.md#sheldonからの移行)

**既存環境で実行する場合**は、[移行手順](docs/maintenance.md#移行とトラブルシューティング)と次の動作を確認してください。

- `~/.zshrc`、`~/.zshenv`、`~/.config` 配下のアプリ設定をcheckoutへ直接リンクします。checkoutを残して使ってください。編集、`git pull`、ブランチ切替はアプリが設定を読み直した時点で日常環境に反映されます。
- 通常の `./setup.sh`、`./scripts/deploy-config.sh`、`./uninstall.sh`、`pkgupd` はCodex設定を配備・解除しません。`--force` を使っても同じです。Codexを使わない端末で追加操作は不要です。旧版で設定をリンク済みの場合は[専用手順](codex/README.md)を確認してください。
- 既存の独自設定はスキップします。Neovimが独自設定を使う場合は、そのプラグイン初期化もスキップします。置き換えるには `./setup.sh --force` を選びます。元の設定は同じ親ディレクトリの `<元の名前>.backup-<日時>.<ランダム文字列>/original` に退避します。親がリンクのパスは `--force` でも保持します。[旧管理リンクの移行](docs/maintenance.md#設定の変更と配備)
- セットアップはCLI、言語サーバー、Git hookも導入します。WSLでWindows連携が使える場合は、Windows側の `%USERPROFILE%\.wslconfig` に `guiApplications=false` を設定したファイルをコピーします。反映するとそのWindowsユーザーのWSL 2環境でLinux GUIが使えなくなります。異なる内容の既存ファイルは既定で保持し、`--force` 時は全体を退避して置き換えます。

## インストール

macOSまたはLinux側のシェルで、日常利用する場所にcloneします。

```sh
git clone https://github.com/kissy24/dotfiles.git
cd dotfiles
./setup.sh
```

`./setup.sh` はBrewfileとUbuntuの前提パッケージを適用し、設定・LSP・プラグイン・Git hookを準備します。失敗した場合は表示された段階を確認し、原因を解消して同じコマンドを再実行してください。Homebrewは導入済みformulaの通常更新を省きますが、新しいformulaが必要とする依存を更新することがあります。初回導入の依存にも適用される待機の範囲は[保守手順](docs/maintenance.md#依存関係の公開後待機)を参照してください。

CLIを導入済みで設定リンクだけ作りたい場合は `./scripts/deploy-config.sh` を使います。

### Rioの設定

- macOSでは `./setup.sh` が [Brewfile](Brewfile) の `cask "rio" if OS.mac?` で[Rio](https://formulae.brew.sh/cask/rio)を導入します。既にCaskで導入していれば再インストールは不要です。手動で導入したアプリや同名コマンドがある場合は、競合を解消してから実行してください。
- Ubuntuのデスクトップ環境では、必要に応じて[公式配布元](https://github.com/raphamorim/rio/releases)からLinux版を個別に導入します。LinuxのHomebrewではRioを導入しません。
- `./setup.sh` と `./scripts/deploy-config.sh` は [Rioの設定](.config/rio/config.toml) を `~/.config/rio/config.toml` にリンクします。既存ファイルや親リンクの扱いは[導入前の注意事項](#導入前に確認すること)に従います。

`Ctrl+C` と `Ctrl+V` はシェルやアプリに渡します。コピー・貼り付けにはmacOSで `Cmd+C` / `Cmd+V`、Windows・Linuxで `Ctrl+Shift+C` / `Ctrl+Shift+V` を使います。[旧端末からの移行](docs/maintenance.md#移行とトラブルシューティング)

### Windows版RioからWSLを開く

WSL側のセットアップはWindows版Rioをインストールしません。WindowsのPowerShellで[WinGetから導入](https://rioterm.com/docs/install/windows)し、WSLの登録名を確認します。

```powershell
winget install -e --id raphamorim.rio
wsl.exe -l -q
```

1. WSLのcheckoutで `wslpath -w "$PWD/.config/rio/config.toml"` を実行します。
2. PowerShellで以下を実行し、先ほどのパスを貼り付けます。既に設定があるとコピーは停止します。既存の設定を退避するか、必要な項目を手動で取り込んでください。

   ```powershell
   $sourceConfig = Read-Host 'WSLで表示されたWindowsパス'
   $rioDir = if ($env:RIO_CONFIG_HOME) { $env:RIO_CONFIG_HOME } else { Join-Path $env:USERPROFILE 'AppData\Local\rio' }
   [System.IO.Directory]::CreateDirectory($rioDir) | Out-Null
   [System.IO.File]::Copy($sourceConfig, (Join-Path $rioDir 'config.toml'), $false)
   ```

3. [Windows側の設定](https://rioterm.com/docs/config)（既定は `%USERPROFILE%\AppData\Local\rio\config.toml`、`RIO_CONFIG_HOME` 指定時はその直下の `config.toml`）で `[platform.windows.shell]` の `Ubuntu-24.04` を登録名に合わせます。WSL側の `git pull` はWindows側のコピーに反映されません。
4. `.wslconfig` の変更を反映する場合は、すべてのWSLセッションの作業を保存してからPowerShellで `wsl.exe --shutdown` を実行します。Windows版RioはWSLgが無効でも利用できます。WSLgも使う場合は先に `guiApplications=false` を削除してください。Rioを開き直し、目的のディストリビューションでHerdrが起動することを確認します。

## 導入後の確認

端末を開き直して `zsh` を起動し、`command -v herdr nvim brew bun uv` でそれぞれのパスを確認します。管理設定を採用した端末では、`readlink ~/.zshrc` がcheckout内の `.zshrc` を指し、`nvim` のノーマルモードで `Space f f` を順に押すとファイル検索が開きます。独自設定を残した端末では、セットアップ出力の `Skipping` で該当項目を確認できます。

## 任意のCodex設定

Codexを使う端末だけで `./codex/setup.sh` を実行します。解除は `./codex/uninstall.sh` です。どちらも[独立したCodex設定](codex/README.md)だけを扱い、CLI本体の導入は行いません。

[このリポジトリのルール](AGENTS.md)と[5件のPRでの評価方法](docs/codex-trial.md)はdotfilesの開発用です。

## アンインストールと復元

checkoutで `./uninstall.sh` を実行すると、管理対象のリンクを解除します。WSLではWindows側の `.wslconfig` も、このディストリビューションで配備したパスとSHA256の記録に一致する場合だけ削除します。既存の同内容ファイル、編集済みファイル、旧版で配備した記録のないファイルは保持します。パッケージとバックアップは残ります。

- **以前の設定へ戻す**には、該当するバックアップ内の `original` を元のパスへ移動します。復元先にファイルが残っていれば先に退避してください。複数のバックアップがあれば復元したいものを選びます。Windowsに手動で置いたRioの `config.toml` も、必要に応じて以前の設定へ戻してください。
- **パッケージやGit hookも解除する**場合は、[パッケージの削除手順](docs/maintenance.md#パッケージの追加削除更新)で対象を選びます。checkoutに追加したhookは `pre-commit uninstall --hook-type pre-commit --hook-type commit-msg` で解除できます。

[MIT License](LICENSE)
