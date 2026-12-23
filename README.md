# Dotfiles

macOS・Ubuntu/WSL向けの個人開発環境です。RioからHerdrの永続セッションを開き、ZshとNeovimで作業します。

[インストール](#インストール) · [日常の更新](#日常の更新) · [個別の保守](#個別の保守) · [移行と復旧](#移行と復旧) · [アンインストールと復元](#アンインストールと復元)

## 導入前に確認すること

| 環境 | 自分で用意するもの |
| --- | --- |
| 共通 | Git、インターネット接続、公式Homebrew。フォント `HackGen Console NF` は端末を表示するOSにインストール |
| macOS | Zsh、Xcode Command Line Tools（`xcode-select --install`）。Rioはセットアップで導入 |
| Ubuntu | `apt-get` と `sudo` が使えるx86_64／arm64環境。Homebrewの導入に必要なパッケージを下記の手順で先に用意 |
| WSL | 上記Linux環境に加えて[Windows版Rio](#windows版rioからwslを開く)。PowerShellの `wsl.exe -l -q` で対象の登録名を確認 |

Homebrewは [公式の導入手順](https://docs.brew.sh/Installation) に従って先に導入し、インストーラーが表示する `brew shellenv` の手順を実行してください。Ubuntuで前提ツールがなければ、先に `sudo apt-get update` と `sudo apt-get install build-essential procps curl file git` を実行します。Zshなど、このリポジトリが使う追加の前提ツールはセットアップが導入します。

CIではApple SiliconのmacOSとUbuntuのx86_64・arm64を検証します。HomebrewはIntel向けの新しいbottleの提供を終了しており、formulaがソースビルドになる場合があります。SonomaはHomebrewの公式サポート範囲外です。利用できる環境はHomebrewのサポートに従います。[Homebrewのサポート範囲](https://docs.brew.sh/Support-Tiers)

**既存環境では更新前に[移行と復旧](#移行と復旧)を確認してください。** 旧dotfilesのCodex設定は更新前に解除します。

- `~/.zshrc`、`~/.zshenv`、`~/.config` 配下のアプリ設定をcheckoutへ直接リンクします。checkoutを残して使ってください。編集、`git pull`、ブランチ切替はアプリが設定を読み直した時点で日常環境に反映されます。
- 既存の独自設定はスキップします。Neovimが独自設定を使う場合は、そのプラグイン初期化もスキップします。置き換えるには `./setup.sh --force` を選びます。元の設定は同じ親ディレクトリの `<元の名前>.backup-<日時>.<ランダム文字列>/original` に退避します。親がリンクのパスは `--force` でも保持します。
- セットアップはCLI、言語サーバー、Git hookも導入します。WSLでWindows連携が使える場合は、Windows側の `%USERPROFILE%\.wslconfig` に `guiApplications=false` を設定したファイルをコピーします。反映するとそのWindowsユーザーのWSL 2環境でLinux GUIが使えなくなります。異なる内容の既存ファイルは既定で保持し、`--force` 時は全体を退避して置き換えます。

日常利用のcheckoutは信頼済みの `main` に保ち、開発やレビューは別のworktreeで行います。実行環境は共有されるため、未信頼のコードは認証情報のない使い捨てVMやCIで検証してください。

## インストール

macOSまたはLinux側のシェルで、日常利用する場所にcloneします。

```sh
git clone https://github.com/kissy24/dotfiles.git
cd dotfiles
./setup.sh
```

セットアップは既存のHomebrew formulaの通常更新を省きますが、新規導入に必要な依存は更新する場合があります。[公開後の待機条件](#依存関係の公開後待機)も確認してください。失敗時は表示された段階の原因を解消し、再実行します。

[Zsh](.zshrc)・[Herdr](.config/herdr/config.toml)・[Neovim](.config/nvim/) の操作は各設定を参照してください。設定リンクだけなら `./scripts/deploy-config.sh` を使います。端末固有のPATHやエイリアスは `~/.zshrc.local` に書けます。セットアップ・解除後も残ります。

端末を開き直して `zsh` を起動し、`command -v herdr nvim brew bun uv` でそれぞれのパスを確認します。管理設定を採用した端末では、`readlink ~/.zshrc` がcheckout内の `.zshrc` を指し、`nvim` のノーマルモードで `Space f f` を順に押すとファイル検索が開きます。独自設定を残した端末では、セットアップ出力の `Skipping` で該当項目を確認できます。

### Rioの設定

- macOSでは `./setup.sh` が [Brewfile](Brewfile) から[Rio](https://formulae.brew.sh/cask/rio)を導入します。手動で導入したアプリや同名コマンドとの競合は先に解消してください。
- Ubuntuのデスクトップ環境では、必要に応じて[公式配布元](https://github.com/raphamorim/rio/releases)からLinux版を個別に導入します。LinuxのHomebrewではRioを導入しません。
- [Rioの設定](.config/rio/config.toml)は `~/.config/rio/config.toml` にリンクされます。ぼかしの変更後はRioを再起動します。

`Ctrl+C` と `Ctrl+V` はシェルやアプリに渡します。コピー・貼り付けにはmacOSで `Cmd+C` / `Cmd+V`、Windows・Linuxで `Ctrl+Shift+C` / `Ctrl+Shift+V` を使います。

### Windows版RioからWSLを開く

WSL側のセットアップはWindows版Rioをインストールしません。WindowsのPowerShellで[WinGetから導入](https://rioterm.com/docs/install/windows)し、WSLの登録名を確認します。

```powershell
winget install -e --id raphamorim.rio
wsl.exe -l -q
```

Windows版RioからWSLの設定を直接読むと、次回起動時に `git pull` や編集の結果が反映されます。起動コマンドも変わるので、信頼できるcheckoutでのみ使います。`[platform.windows.shell]` の登録名が `Ubuntu-24.04` と異なる場合やWindows専用の設定を残したい場合は下のコピー方式を使います。

1. WSLのdotfiles直下で `wslpath -w "$PWD/.config/rio"` を実行します。`~/.config/rio/config.toml` のシンボリックリンクはWindowsから読めない場合があります。
2. WindowsのPowerShellで次を実行し、表示されたディレクトリのパスを貼り付けます。既存のユーザー環境変数を変更する場合は元の値を控えます。

   ```powershell
   $rioDir = Read-Host 'WSLで表示されたWindowsパス'
   Get-FileHash -LiteralPath (Join-Path $rioDir 'config.toml') -ErrorAction Stop
   $env:RIO_CONFIG_HOME = $rioDir
   rio
   ```

3. Herdrの起動を確認できたら、同じPowerShellで `[Environment]::SetEnvironmentVariable('RIO_CONFIG_HOME', $rioDir, 'User')` を実行します。スタートメニューからの起動に反映されない場合はサインインし直します。

### Windows側のコピーに切り替える・直接参照を解除する

1. 一時的に試しただけの場合も、コピー先はWSLの参照元と別のWindowsローカルディレクトリ（例 `%LOCALAPPDATA%\rio`）に決めます。`$env:RIO_CONFIG_HOME` は参照元のままの場合があります。リンク先も含めて別の場所であることを確認してから、コピー先の既存設定だけを退避し、WSLのdotfiles内の `.config/rio/config.toml` をコピーします。コピー内の登録名を合わせ、退避した設定から配色など残したい項目を取り込みます。更新時も差分を確認して手動で反映します。既存のWindows設定に戻す場合はコピー不要です。
2. PowerShellで `$localRio = Join-Path $env:LOCALAPPDATA 'rio'` を実行します。別の保存先や元の値に戻す場合はそのパスを指定します。`$env:RIO_CONFIG_HOME = $localRio` を実行し、`rio` で起動を確認してから `[Environment]::SetEnvironmentVariable('RIO_CONFIG_HOME', $localRio, 'User')` で保存します。[既定の設定先](https://rioterm.com/docs/config)に戻す場合は環境変数の値を両方とも `$null` にして解除できます。
3. 作業を保存し、他のPowerShellやRioの起動元も開き直します。古い値が残る場合はサインインし直します。新しいPowerShellで `$env:RIO_CONFIG_HOME` がWSLのcheckoutを指していないことと、普段の起動元からRioを新規起動して設定が反映されることを確認します。

Windows側の切り替え後も、WSLの `.zshrc` やHerdr、Neovimの設定リンクが参照するため、checkoutは元の場所に残してください。

Windows版Rioで `-lic` に続くコマンド全体を一つの引数として渡すため、外側の二重引用符は残します。

`.wslconfig` の変更を反映する場合は、すべてのWSLセッションの作業を保存してからPowerShellで `wsl.exe --shutdown` を実行します。Windows版RioはWSLgが無効でも利用できます。WSLgも使う場合は先に `guiApplications=false` を削除してください。Rioを開き直し、目的のディストリビューションでHerdrが起動することを確認します。

## 日常の更新

[`pkgupd`](.local/bin/pkgupd) は `y` で実行、Enterで見送ります。Homebrewだけなら `pkgupd --homebrew-only` を使います。リンクがなければcheckoutで `./scripts/deploy-config.sh` を実行します。

- HomebrewはBrewfile外も含み、APTはOS全体が更新対象です。Homebrewの更新・削除対象は実行時点で決まります。**更新を見送っても `brew cleanup` とAPTの `autoclean` は実行されます。** `autoremove` は別途確認します。
- uvは全ツールを対象とし、[Python本体](#pre-commit用pythonの更新と移行)は更新しません。BunのLSPは差分と `bun audit` を確認し、再度承認すると `package.json` と `bun.lock` を保存して適用します。監査失敗時は保存せず停止します。保存後の適用失敗時は変更が残るため、原因を解消して `./setup.sh` を再実行します。
- LazyとMasonは `U` で一括更新、`q` と `:qa` で終了します。Lazyは使用中の設定にロックを保存します。事前に作業を保存し、更新後はcheckoutで `git diff -- packages/bun-lsp .config/nvim/lazy-lock.json` を確認します。

エラー時は後続の処理が止まります。以下の個別コマンドは `pkgupd` が使えないときも利用できます。

## 個別の保守

`<pkg>` は対象名に置き換えます。追加・削除時は管理元も変更し、削除前にほかの用途や依存を確認してください。

| 管理元 | 追加 | 更新 | 削除 |
| --- | --- | --- | --- |
| [Brewfile](Brewfile) | `HOMEBREW_NO_INSTALL_CLEANUP=1 brew bundle install --no-upgrade` | `brew update` と `brew outdated` で確認し `HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew upgrade <pkg>` | `HOMEBREW_NO_AUTOREMOVE=1 brew uninstall <pkg>` |
| [Ubuntuの前提ツール](packages/apt.txt) | `./setup.sh` | `sudo apt-get update`、`apt list --upgradable`、`sudo apt-get upgrade` | `sudo apt-get remove <pkg>` |
| [BunのLSP](packages/bun-lsp/package.json) | `bun add <pkg> --lockfile-only --ignore-scripts` | `bun outdated` で確認し `bun update <pkg> --lockfile-only --ignore-scripts` | `bun remove <pkg> --lockfile-only --ignore-scripts` |
| [MasonのLSP](scripts/restore-plugins.sh) | `:MasonInstall <pkg>` | `:MasonUpdate` 後に `:Mason` で選択 | `:MasonUninstall <pkg>` |
| uvのツール | `uv tool install --exclude-newer '7 days' --no-build <pkg>` | `uv tool upgrade --exclude-newer '7 days' --no-build <pkg>` | `uv tool uninstall <pkg>` |

- **Bunの操作**は `packages/bun-lsp` で実行します。`package.json` と `bun.lock` の差分を確認し、`bun audit` を実行します。版指定には `bun add <pkg>@<version> --exact --lockfile-only --ignore-scripts` を使います。
- LSPの追加・削除は[Neovim設定](.config/nvim/lua/plugins/lsp.lua)にも反映し、Masonの配布元は[EOL検査](scripts/check-dependency-eol.sh)にも登録します。レビュー後に普段のcheckoutで `./setup.sh` を実行します。
- [Neovimプラグイン](.config/nvim/lua/plugins/)は隔離環境で `:Lazy update <plugin>` を実行し、[ロック](.config/nvim/lazy-lock.json)のSHAを確認後に `./setup.sh` で反映します。導入済みなら `:Lazy restore` でも復元できます。
- macOS版Rioは `brew install --cask rio`、`brew upgrade --cask rio`、`brew uninstall --cask rio` を使います。Windows版はWSLとは別にPowerShellで `winget upgrade -e --id raphamorim.rio` を実行します。

### 依存関係の公開後待機

| 管理先 | 通常の確認と待機の範囲 |
| --- | --- |
| Bun | [bunfig.toml](packages/bun-lsp/bunfig.toml)の7日待機は、npmレジストリに対する新しいバージョン解決が対象。新たに解決するexact指定も待機対象だが、短期間に公開が集中した版に対するBunの追加判定は適用されない。公開日時情報がない版はBunを通過するため、明示的な採用はレビューで保留する。セットアップのfrozen installは既存ロックの日時を再審査しない |
| uv | `--exclude-newer '7 days'` はPyPIにある各配布ファイルのアップロード日時に適用される。日時がないファイルはuvが候補から外す。[uvが取得するPython本体](https://docs.astral.sh/uv/concepts/python-versions/#cpython-distributions)とpre-commitがhook用に作る別の環境にはこの待機は適用されない |
| Homebrew、Mason、lazy.nvim、Git hook | 公式配布元で候補の版・変更・アドバイザリーを確認する。厳密な7日待機や独自の配布物照合は設けない。日時不明の通常更新は保留し、推定日時を公開日として扱わない。HomebrewやMasonの初回導入では公式配布元がその時点で解決する版を使う |
| GitHub Actions | 完全SHA固定を維持する。Dependabotの7日待機は通常の更新PRの生成に適用される。セキュリティ更新や手動のSHA変更は、候補・公式配布元・アドバイザリーを直接確認する |

緊急のセキュリティ修正は、採用する版、アドバイザリーと理由をPRに記録して速やかに適用します。待機が妨げになる場合は、Bunの `--minimum-release-age-excludes <package>@<version>` やuvの `--exclude-newer-package <package>=false` を対象パッケージに限って一時的に使い、差分をレビューします。[Bunの待機設定](https://bun.com/docs/pm/cli/install#minimum-release-age)・[uvの待機設定](https://docs.astral.sh/uv/concepts/resolution/#dependency-cooldowns)・[Dependabotの待機設定](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#cooldown)

Bunの既知の脆弱性は `bun audit` で調べます。uvのツールにlockがある場合は `uv tool audit pre-commit` も利用できます。使用中のuvがツールのlockや監査に対応していない場合は、導入した版を `uv tool list` で確認し、[PyPAのアドバイザリー](https://github.com/pypa/advisory-database)を参照します。OS・Homebrew・Git系の依存も各配布元のアドバイザリーを確認します。CIは直接管理するformulaとCaskのdeprecated/disabledと、GitHub依存のarchived/disabledを定期的に確認します。

## 移行と復旧

移行前に `git rev-parse HEAD` を控えます。パッケージを含む環境全体を戻すには、事前にシステムやVMのスナップショットを用意してください。

- **旧Codex設定**は [agentfiles](https://github.com/kissy24/agentfiles#dotfilesから移行する) に移管済みです。現在のdotfilesは `--force` でも配備・解除しません。旧dotfilesからリンク済みの場合は、dotfilesを更新する前に、配備時と同じパスから旧 `./codex/uninstall.sh` を実行してください。配備時に `CODEX_HOME` を指定していた場合は、解除と新しい配備にも同じ値を使います。すでに更新して `codex/` がない場合は、元のdotfilesディレクトリで `08b540c` に一時的に戻してから解除します。
- 旧スナップショットの管理リンクは `./scripts/deploy-config.sh` で退避して張り直します。旧管理の `~/.config/gh` は認証ファイルの権限を保って移行します。親の `~/.config` 自体がリンクなら配下のリンク操作はスキップします。
- WezTerm・Sheldonは `readlink` で旧checkoutを指すと確認できた個別リンクだけを解除します。WezTermの旧設定は `git show 9de7213:.config/wezterm/wezterm.lua` で確認できます。旧プロンプトの `starship init zsh` は `~/.zprofile` などから外します。
- 独自の `bunfig.toml` が適用先にあると通常は停止します。設定を確認して移動するか、全体を退避して置き換える場合だけ `./setup.sh --force` を使います。LSPやプラグインの不具合は `:checkhealth` と `:MasonLog` で調べます。信頼済みの旧設定とロックを戻して `./setup.sh` を再実行すると、Bun管理のLSPとlazy.nvim管理のプラグインはロック版に戻ります。Masonのインストール済み版は戻らないため、公式配布が残る版を選び、Neovimで `:MasonInstall <pkg>@<version>` を実行します。
- Herdr更新後に旧サーバーと互換性がない場合は、**作業を保存してから** `hrr` または `hrr セッション名` を実行します。承認すると対象セッションの全プロセスを停止して再接続します。任意の `herdr integration install codex` は `~/.codex` のhookを変更するため自動実行しません。

### pre-commit用Pythonの更新と移行

既存のpre-commitは自動で置き換えません。Homebrewの `python@3.13` を削除する前に、`uv tool list` と `"$(uv tool dir)/pre-commit/bin/python" -c 'import sys; print(sys.base_prefix)'` で所有元と参照先を確認します。起動リンクの競合時は導入元を確認し、必要なら `UV_TOOL_BIN_DIR` を指定します。

```sh
"$(uv tool dir)/pre-commit/bin/python" --version
uv --no-config python list --managed-python cpython@3.13
```

使用中の版とダウンロード可能な版を比較し、新しいパッチ版を適用する場合は `uv --no-config python install --no-bin --upgrade 3.13` を実行します。同じuv管理の3.13を共有する環境にも影響します。上のコマンドで使用中の版を再確認し、旧版のままの場合やHomebrew版Pythonから移行する場合は、独自のバージョン指定を確認してからcheckoutで再インストールします。最後に `OK` を確認してください。

```sh
uv --no-config python install --no-bin 3.13
uv --no-config tool install --reinstall --managed-python --python 3.13 --no-python-downloads --no-build --exclude-newer '7 days' pre-commit
"$(uv tool dir --bin)/pre-commit" install --hook-type pre-commit --hook-type commit-msg --install-hooks
"$(uv tool dir --bin)/pre-commit" run --all-files
test "$(uv tool dir)/pre-commit/bin/python" -ef "$(uv --no-config python find --system --managed-python --no-python-downloads 3.13)" && echo OK
```

旧Pythonは自動削除しません。移行に失敗した場合は旧版を残し、原因を解消して上の手順を再実行します。ほかの仮想環境・フックの参照と `brew uses --installed python@3.13` を確認し、不要な場合だけ `HOMEBREW_NO_AUTOREMOVE=1 brew uninstall python@3.13` を実行してください。

## アンインストールと復元

checkoutで `./uninstall.sh` を実行すると、管理対象のリンクを解除します。WSLではWindows側の `.wslconfig` も、このディストリビューションで配備したパスとSHA256の記録に一致する場合だけ削除します。既存の同内容ファイル、編集済みファイル、旧版で配備した記録のないファイルは保持します。パッケージとバックアップは残ります。

- **以前の設定へ戻す**には、該当するバックアップ内の `original` を元のパスへ移動します。復元先にファイルが残っていれば先に退避してください。複数のバックアップがあれば復元したいものを選びます。Windowsに手動で置いたRioの `config.toml` も、必要に応じて以前の設定へ戻してください。
- **パッケージやGit hookも解除する**場合は、[パッケージの削除手順](#個別の保守)で対象を選びます。checkoutに追加したhookは `pre-commit uninstall --hook-type pre-commit --hook-type commit-msg` で解除できます。

[開発ルール](AGENTS.md) · [MIT License](LICENSE)
