# Dotfiles

macOS・Ubuntu/WSL向けの個人開発環境です。WezTermからHerdrの永続セッションを開き、ZshとNeovimで作業します。共通CLIとGoはHomebrew、Ubuntuの前提ツールはAPT、Neovimの言語サーバーはBunとMason、pre-commitはuvで管理します。

- [パッケージの追加・削除・更新](docs/maintenance.md#パッケージの追加削除更新)
- [プラグインの更新とバージョン指定](docs/maintenance.md#プラグインの更新とバージョン指定)
- [設定変更](docs/maintenance.md#設定の変更と配備)・[移行とトラブルシューティング](docs/maintenance.md#移行とトラブルシューティング)・[アンインストールと復元](#アンインストールと復元)
- [シェル・Herdr・Neovimの日常操作](docs/usage.md)

## 日常の更新

日常の更新には [`pkgupd`](docs/usage.md#パッケージの更新) を使います。Homebrew、Ubuntu/WSLのAPT、uv、Bun、Sheldon、Lazy、Masonを順に確認します。BunのLSPは差分と監査結果を確認してから適用します。旧版・キャッシュは自動整理し、不要な依存の削除は別途確認します。リンクがない場合はcheckoutで `./scripts/deploy-config.sh` を実行してください。

## 導入前に確認すること

| 環境 | 自分で用意するもの |
| --- | --- |
| 共通 | Git、インターネット接続、公式Homebrew。WezTermとフォント `HackGen Console NF` は端末を表示するOSにインストール |
| macOS | Zsh、Xcode Command Line Tools（`xcode-select --install`） |
| Ubuntu | `apt-get` と `sudo` が使えるx86_64／arm64環境。Homebrewの導入に必要なパッケージを下記の手順で先に用意 |
| WSL | 上記Linux環境に加えてWindows版WezTerm。PowerShellの `wsl.exe -l -q` で対象の登録名を確認 |

Homebrewは [公式の導入手順](https://docs.brew.sh/Installation) に従って先に導入し、インストーラーが表示する `brew shellenv` の手順を実行してください。Ubuntuで前提ツールがなければ、先に `sudo apt-get update` と `sudo apt-get install build-essential procps curl file git` を実行します。Zshなど、このリポジトリが使う追加の前提ツールはセットアップが導入します。

CIではApple SiliconのmacOSとUbuntuのx86_64・arm64を検証します。HomebrewはIntel向けの新しいbottleの提供を終了しており、formulaがソースビルドになる場合があります。SonomaはHomebrewの公式サポート範囲外です。利用できる環境はHomebrewのサポートに従います。[Homebrewのサポート範囲](https://docs.brew.sh/Support-Tiers)

**既存環境で実行する場合**は、[移行手順](docs/maintenance.md#移行とトラブルシューティング)と次の動作を確認してください。

- `~/.zshrc`、`~/.zshenv`、`~/.config` 配下のアプリ設定をcheckoutへ直接リンクします。checkoutを残して使ってください。編集、`git pull`、ブランチ切替はアプリが設定を読み直した時点で日常環境に反映されます。
- Codexのグローバル設定も`$CODEX_HOME`（未設定時は`~/.codex`）へ個別リンクします。既存ファイルは既定で保持してスキップし、`--force`時は同じ場所にバックアップして置き換えます。既存の`config.toml`を管理へ移す場合は、共有できる設定だけをリポジトリ側へ取り込み、認証情報や端末固有の設定はコミットしないでください。個人設定を残す場合は、既存ファイルの該当項目だけを手動で合わせます。`CODEX_HOME`自体がシンボリックリンクの場合やリンク元と重なる場合は、安全のため配備・解除をスキップまたは拒否します。`.codex/`プロジェクト設定として誤読されないよう、リンク元はリポジトリ内の`codex/`です。
- 既存の独自設定はスキップします。Neovim・Sheldonが独自設定を使う場合は、そのプラグイン初期化もスキップします。置き換えるには `./setup.sh --force` を選びます。元の設定は同じ親ディレクトリの `<元の名前>.backup-<日時>.<ランダム文字列>/original` に退避します。親がリンクのパスは `--force` でも保持します。[旧管理リンクの移行](docs/maintenance.md#設定の変更と配備)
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

### Windows版WezTermからWSLを開く

Windows版WezTerm用の設定は手動で読み込ませます。WSLのcheckoutで `wslpath -w "$PWD/.config/wezterm/wezterm.lua"` を実行し、表示されたWindowsパスを控えます。

1. PowerShellで以下を実行し、先ほどのパスを貼り付けます。`.wezterm.lua` がすでにあるとコピーは停止します。その場合は既存ファイルを退避するか、使いたい設定を手動で取り込んでください。

   ```powershell
   $sourceConfig = Read-Host 'WSLで表示されたWindowsパス'
   $targetConfig = Join-Path $env:USERPROFILE '.wezterm.lua'
   [System.IO.File]::Copy($sourceConfig, $targetConfig, $false)
   ```

2. コピーしたファイルの `--distribution` の次にある `Ubuntu-24.04` を、`wsl.exe -l -q` で確認した登録名に合わせます。Windowsで設定ファイルを別途指定している場合は、WezTermが実際に読むファイルにこの設定を取り込んでください。Windows側のコピーには、その後の `git pull` は反映されません。
3. `.wslconfig` の変更を反映する場合は、すべてのWSLセッションの作業を保存してからPowerShellで `wsl.exe --shutdown` を実行します。WSLgを使う場合は先に `.wslconfig` の `guiApplications=false` を削除してください。Windows版WezTermを開き直し、目的のディストリビューションでHerdrが起動すれば設定は有効です。[WezTermの設定ファイル検索順](https://wezterm.org/config/files.html)

## 導入後の確認

端末を開き直して `zsh` を起動し、`command -v herdr nvim brew bun uv` でそれぞれのパスを確認します。管理設定を採用した端末では、`readlink ~/.zshrc` がcheckout内の `.zshrc` を指し、`nvim` のノーマルモードで `Space f f` を順に押すとファイル検索が開きます。独自設定を残した端末では、セットアップ出力の `Skipping` で該当項目を確認できます。

[Codex共通ルール](codex/AGENTS.md)はモデル選択・委譲・独立レビューを、[このリポジトリのルール](AGENTS.md)は設計とCodeRabbit対応を定めます。[標準設定](codex/config.toml)は親がGPT-6.3 Astra（medium）、サブエージェントの既定がGPT-6.2 Sol（medium）、同時スレッド上限が3です。[最初の5件のPRでの評価方法](docs/codex-trial.md)に沿って、品質と作業量を確認します。

Codex設定は、新しいセッションで`/status`を確認し、`$CODEX_HOME/config.toml`と`AGENTS.md`が読み込まれることを確認します。`CODEX_HOME`未設定時のリンク先は`~/.codex`です。独自の`AGENTS.override.md`がある場合はそちらが優先されます。作業用の短い依頼で`executor`または`reviewer`を起動し、`/subagents`で役割とモデル設定を確認できます。指示によるルーティングは強制ゲートではないため、必須チェックの代替にはなりません。

## アンインストールと復元

checkoutで `./uninstall.sh` を実行すると、管理対象のリンクを解除します。WSLではWindows側の `.wslconfig` も、このディストリビューションで配備したパスとSHA256の記録に一致する場合だけ削除します。既存の同内容ファイル、編集済みファイル、旧版で配備した記録のないファイルは保持します。パッケージとバックアップは残ります。

- **以前の設定へ戻す**には、該当するバックアップ内の `original` を元のパスへ移動します。復元先にファイルが残っていれば先に退避してください。複数のバックアップがあれば復元したいものを選びます。Windowsに手動で置いた `.wezterm.lua` も、必要に応じて以前の設定へ戻してください。
- **Codex設定だけを戻す**には、新しいCodexセッションを終了し、`./uninstall.sh --codex-only`でCodexの管理リンクだけを解除します。シェル・エディタ設定やWindows側の`.wslconfig`には触れません。置き換えたファイルがある場合は、該当する`$CODEX_HOME`内のバックアップにある`original`を元のパスへ戻します。認証情報やセッション履歴は管理対象ではありません。
- **パッケージやGit hookも解除する**場合は、[パッケージの削除手順](docs/maintenance.md#パッケージの追加削除更新)で対象を選びます。checkoutに追加したhookは `pre-commit uninstall --hook-type pre-commit --hook-type commit-msg` で解除できます。

[MIT License](LICENSE)
