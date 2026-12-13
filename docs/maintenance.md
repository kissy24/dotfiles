# 保守手順

[導入と復元](../README.md) · [日常の使い方](usage.md)

## 設定の変更と配備

日常利用のcheckoutは信頼済みの `main` に保ちます。リンク先のファイルはアプリが設定を読み直した時点で反映されるため、開発やレビューは別worktreeで行います。

```sh
git fetch origin
git worktree add -b docs/example ../dotfiles-review origin/main
```

worktreeは実行環境を共有します。未信頼PRのスクリプトやNeovim設定の動作確認には、認証情報のない使い捨てVMまたはCI runnerを使用してください。

管理対象の追加や旧スナップショットからの移行には、日常利用のcheckoutで `./scripts/deploy-config.sh` を実行します。Herdrを起動したままリンクを更新でき、パッケージ導入は行いません。依存関係やLSPも変更した場合は `./setup.sh` を実行します。

- `~/.config` 全体がリンクの構成では親リンクを保持し、その下のリンク作成・削除をスキップします。Herdrのソケットやログも保持します。
- 旧 `${XDG_DATA_HOME:-~/.local/share}/dotfiles/current/` を指す既知のリンクはバックアップしてcheckoutへ張り直します。旧スナップショットは残ります。
- 以前のセットアップが作った `~/.config/gh` のディレクトリリンクは、通常のディレクトリと `config.yml` 単体のリンクへ移行します。`hosts.yml` などは権限を保ってコピーし、旧リンクを退避します。独自のディレクトリリンクは保持します。
- 旧プロンプトを使っていた端末は `~/.zprofile` などの `starship init zsh` を取り除きます。対話シェルでは管理対象の `.zshrc` がHomebrewを初期化します。

## パッケージの追加・削除・更新

変更するファイルを確認し、必要なパッケージだけ操作します。更新候補の公開日時やアドバイザリーの確認手順は[依存関係の公開後待機](#依存関係の公開後待機)を参照してください。

| 対象 | 追加する時 | 削除する時 |
| --- | --- | --- |
| HomebrewのCLI・Go | [Brewfile](../Brewfile)に追加し、ルートで `HOMEBREW_NO_INSTALL_CLEANUP=1 brew bundle install --no-upgrade` | Brewfileから外し、必要なら `HOMEBREW_NO_AUTOREMOVE=1 brew uninstall <formula>`。他のformulaが必要とする場合はHomebrewのエラーを確認する |
| Ubuntuの前提ツール | [packages/apt.txt](../packages/apt.txt)に追加し、`./setup.sh` | 一覧から外す。OSの他の用途を確認し、不要な対象だけ `sudo apt-get remove <package>` |
| BunのLSP | `packages/bun-lsp` で `bun add <package> --lockfile-only --ignore-scripts`、[NeovimのLSP設定](../.config/nvim/lua/plugins/lsp.lua)に登録 | `bun remove <package> --lockfile-only --ignore-scripts` を同じ場所で実行し、Neovimの該当設定も外す |
| MasonのLSP | [Mason管理リスト](../scripts/restore-plugins.sh)と[NeovimのLSP設定](../.config/nvim/lua/plugins/lsp.lua)を更新して `./setup.sh`。配布元は[EOL検査](../scripts/check-dependency-eol.sh)にも登録する。個人用にはNeovimで `:MasonInstall <package>` | 管理リストとLSP設定から外す。インストール済みの対象は `:MasonUninstall <package>` |
| uvのPythonツール | `uv tool install --exclude-newer '7 days' --no-build <tool>` | `uv tool uninstall <tool>` |

`<formula>` などは具体名に置き換えます。Bunの変更は `package.json` と生成された `bun.lock` を確認し、レビュー済みの変更を普段のcheckoutに取り込んでから `./setup.sh` で反映します。OS標準のアップデーターも利用できます。

### pkgupdでまとめて更新する

[日常の使い方](usage.md#パッケージの更新)の手順で進めます。uvの `--exclude-newer '7 days'` とBunの `--minimum-release-age 604800` は候補確認と更新の両方に指定します。uvは更新時に `--no-build` を指定するため、ソースからのビルドが必要なツールは更新できない場合があります。他の管理ツールには独自の待機処理を加えていません。Homebrew、Mason、Gitの候補は公式配布元を確認し、公開日時が不明な通常更新は見送ります。

Bunは候補の作成前と保存前に適用先を検査します。独自の `bunfig.toml` がある場合は上書きせず停止します。一時コピーで `bun update --lockfile-only` を実行し、変更がなければ次のツールに進みます。変更があれば差分を表示し、同じ候補に `bun audit` を実行します。監査が失敗すると処理を停止し、確認で見送ると次のツールに進みます。どちらの場合も候補は保存されません。

承認後は候補の `package.json` と `bun.lock` をcheckoutに保存し、セットアップと同じ `bun install --frozen-lockfile --ignore-scripts` でLSPに反映します。保存後にインストールが失敗した場合、変更はcheckoutに残ります。原因を解消してから `./setup.sh` で再適用できます。

Lazyは使用中のNeovim設定にロックを保存します。実行前に未保存の変更を確認し、更新後はdotfilesのcheckoutのルートに移動してから `git diff -- packages/bun-lsp .config/nvim/lazy-lock.json` で差分を確認します。自動コミットはしません。

### Homebrewの更新

```sh
brew update
brew outdated
```

表示された対象の公式リリースと変更内容を確認します。たとえばNeovimを選ぶ場合は次を実行します。依存の更新が必要ならHomebrewが解決します。

```sh
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew upgrade neovim
```

### Rioの管理

macOSでは `brew install --cask rio` で個別に導入できます。更新候補は `brew outdated --cask rio` で確認し、公式リリースを確認後に `brew upgrade --cask rio` で更新します。使用をやめる場合はBrewfileから該当行を外し、必要なら `brew uninstall --cask rio` を実行します。

WindowsではPowerShellで `winget upgrade -e --id raphamorim.rio` を使います。WSL側の `pkgupd` はWindows版を更新しません。

### APTの更新

```sh
sudo apt-get update
apt list --upgradable
sudo apt-get upgrade
```

一覧と実行前の確認を読み、適用する変更に同意してから進めます。Ubuntuのセキュリティ更新はOSの管理に従います。

### LSPとPythonツールの更新

- Bunは `packages/bun-lsp` で `bun outdated` を確認し、`bun update --lockfile-only --ignore-scripts` で標準ロックを更新します。対象を絞る場合は `bun update <package> --lockfile-only --ignore-scripts`。差分を確認して `bun audit` を実行し、取り込み後に `./setup.sh` で稼働環境に反映します。
- MasonはNeovimで `:MasonUpdate` を実行した後、`:Mason` でLuaLS、Marksman、goplsの更新候補を確認し、選んだものを更新します。必要なら `:MasonInstall <package>@<version>` で公式配布が残る版を指定します。
- pre-commit本体は `uv tool upgrade --exclude-newer '7 days' --no-build pre-commit` で更新し、`pre-commit --version` で確認します。個別に互換性を固定する場合は `uv tool install --exclude-newer '7 days' --no-build 'pre-commit==<version>'` で版を指定します。旧固定版や古いwheelからの移行は下記を参照してください。
- Bunで直接依存を固定する必要がある場合は `bun add <package>@<version> --exact --lockfile-only --ignore-scripts`。版の公開日を確認し、レビューと適用は通常の更新と同じ手順で行います。

## プラグインの更新とバージョン指定

| 対象 | 操作 |
| --- | --- |
| Neovim | [プラグイン設定](../.config/nvim/lua/plugins/)で追加・削除する。更新対象の公式リポジトリを確認し、隔離環境の `:Lazy update <plugin>` で [lazy-lock.json](../.config/nvim/lazy-lock.json) を更新する。生成されたSHAを確認し、取り込み後は `./setup.sh` のプラグイン復元で適用する。既にすべて導入済みのプラグインには `:Lazy restore` も使える |
| GitHub Actions・Git hook | 公式配布元の完全なコミットSHAを各workflowまたは [.pre-commit-config.yaml](../.pre-commit-config.yaml) に記載する。ローカルでは `pre-commit run --all-files`、PRではCIを確認する |

## 移行とトラブルシューティング

WezTermの設定は管理対象から外れました。アプリや個人用の設定は自動削除しません。`~/.config` がcheckoutへのリンクなら、更新後は旧設定が参照できなくなります。`~/.config/wezterm` 単体がリンクの場合は、`readlink ~/.config/wezterm` でリンク先を確認し、不要な旧リンクだけを手動で解除してください。旧設定の内容は `git show 9de7213:.config/wezterm/wezterm.lua` で確認できます。

1. 移行前の `git rev-parse HEAD` を控えます。パッケージを含むホスト全体を戻す必要がある場合は、事前にシステムまたはVMのスナップショットを用意してください。
2. 以前からあるHomebrewをそのまま使い、普段のcheckoutで変更を取り込んで `./setup.sh` を実行します。管理用のBunディレクトリにリポジトリと異なる `bunfig.toml` がある場合は、既存ファイルを保持してセットアップが止まります。自分の設定を確認して移動するか、既存設定全体の置き換えを選ぶ場合は `./setup.sh --force` で隣接バックアップに保存してください。古いHomebrewのインストールが中断していた場合は `brew list <formula>`、`brew info <formula>` で該当formulaを確認し、必要ならその対象で `brew postinstall` または `brew reinstall` を実行します。
3. `~/.local/bin/pkgupd` がこのcheckoutを指す場合は、そのまま使えます。リンクを外した場合は `./scripts/deploy-config.sh` で再配備し、新しいシェルで `pkgupd --help` を確認します。
4. pre-commitの競合や旧環境からの切り替えは[pre-commitのPython移行](#pre-commitのpython移行)を参照してください。
5. Neovimは `:checkhealth` と `:MasonLog`、Homebrewは `brew info <formula>` と `brew doctor` で原因を確認します。旧LSPのデータは残るため、移行後に問題があれば、信頼済みの旧設定とBun・lazy.nvimのロックを普段のcheckoutに戻して再適用できます。Masonは公式配布が残る版を選べます。HomebrewやAPTで同じ配布物が必要なら事前のスナップショットを使ってください。

[以前の個人設定に戻す手順](../README.md#アンインストールと復元)も参照してください。WSLのWindows側設定は、作業を保存してから `wsl.exe --shutdown` で反映します。

### pre-commit用Pythonの更新

`pkgupd` でuvを更新した後も、`uv tool upgrade` はPython本体を更新しません。次の2コマンドでpre-commitが使う版と、uvが提供する版（`<download available>`）を比較します。

```sh
"$(uv tool dir)/pre-commit/bin/python" --version
uv --no-config python list --managed-python cpython@3.13
```

新しいパッチ版を適用する場合は `uv --no-config python install --no-bin --upgrade 3.13` を実行します。同じuv管理の3.13を共有する環境にも影響します。上のコマンドで使用中の版を再確認し、旧版のままなら[移行手順](#pre-commitのpython移行)でpre-commitを入れ直します。

### pre-commitのPython移行

新規導入時はuvでPython 3.13を用意し、`uv tool install` の永続環境にpre-commitを入れます。`--no-bin` でPATHにPythonを追加せず、OSの `python3` も置き換えません。既存のuv管理ツールは再インストールしません。ツール環境だけが残り起動リンクがない場合も自動で上書きしません。元の `UV_TOOL_BIN_DIR` を使うか、所有元を確認してから下記の再インストールで復旧します。別のpre-commitがuvのbinにあれば、その導入元で移動・解除するか、`UV_TOOL_BIN_DIR` で別の場所を選びます。

`uv tool list` と `"$(uv tool dir)/pre-commit/bin/python" -c 'import sys; print(sys.base_prefix)'` で所有元と実行環境を確認します。Homebrew版から移す場合や旧固定版・一時wheelへの参照を更新する場合は、リポジトリのルートで以下を実行します。独自のバージョン指定がある場合は再インストール前に確認してください。

```sh
uv --no-config python install --no-bin 3.13
uv --no-config tool install --reinstall --managed-python --python 3.13 --no-python-downloads --no-build --exclude-newer '7 days' pre-commit
"$(uv tool dir --bin)/pre-commit" install --hook-type pre-commit --hook-type commit-msg --install-hooks
"$(uv tool dir --bin)/pre-commit" run --all-files
```

既存のPython 3.13が再利用されるため、[パッチ版の確認と更新](#pre-commit用pythonの更新)も行ってください。

移行後は次の確認で `OK` が表示されることを確かめます。

```sh
test "$(uv tool dir)/pre-commit/bin/python" -ef "$(uv --no-config python find --system --managed-python --no-python-downloads 3.13)" && echo OK
```

旧Pythonは自動削除しません。移行に失敗した場合は旧版を残し、原因を解消して上の手順を再実行します。ほかの仮想環境・フックの参照と `brew uses --installed python@3.13` を確認し、不要な場合だけ `HOMEBREW_NO_AUTOREMOVE=1 brew uninstall python@3.13` を実行してください。

### Sheldonからの移行

更新後、新しいZshで起動エラーがないことを確認します。`zsh-autosuggestions` と `zsh-syntax-highlighting` は読み込みません。独自の設定でもSheldonを使っていなければ、Homebrewで導入した本体は `HOMEBREW_NO_AUTOREMOVE=1 brew uninstall sheldon` で削除できます。個人設定や取得済みのプラグインは自動削除しません。

- `~/.config` 自体がcheckoutへのリンクなら、リンクの解除は不要です。
- `~/.config` が実ディレクトリで、`readlink ~/.config/sheldon` が旧checkoutの `.config/sheldon` を指す場合だけ、不要なリンクを `unlink ~/.config/sheldon` で外せます。個人のディレクトリや別のリンクは残してください。
- 復旧するには、移行前のリビジョンに戻して `./setup.sh` を実行し、新しいZshを開きます。

## 依存関係の公開後待機

| 管理先 | 通常の確認と待機の範囲 |
| --- | --- |
| Bun | [bunfig.toml](../packages/bun-lsp/bunfig.toml)の7日待機は、npmレジストリに対する新しいバージョン解決が対象。新たに解決するexact指定も待機対象だが、短期間に公開が集中した版に対するBunの追加判定は適用されない。公開日時情報がない版はBunを通過するため、明示的な採用はレビューで保留する。セットアップのfrozen installは既存ロックの日時を再審査しない |
| uv | `--exclude-newer '7 days'` はPyPIにある各配布ファイルのアップロード日時に適用される。日時がないファイルはuvが候補から外す。[uvが取得するPython本体](https://docs.astral.sh/uv/concepts/python-versions/#cpython-distributions)とpre-commitがhook用に作る別の環境にはこの待機は適用されない |
| Homebrew、Mason、lazy.nvim、Git hook | 公式配布元で候補の版・変更・アドバイザリーを確認する。厳密な7日待機や独自の配布物照合は設けない。日時不明の通常更新は保留し、推定日時を公開日として扱わない。HomebrewやMasonの初回導入では公式配布元がその時点で解決する版を使う |
| GitHub Actions | 完全SHA固定を維持する。Dependabotの7日待機は通常の更新PRの生成に適用される。セキュリティ更新や手動のSHA変更は、候補・公式配布元・アドバイザリーを直接確認する |

緊急のセキュリティ修正は、採用する版、アドバイザリーと理由をPRに記録して速やかに適用します。待機が妨げになる場合は、Bunの `--minimum-release-age-excludes <package>@<version>` やuvの `--exclude-newer-package <package>=false` を対象パッケージに限って一時的に使い、差分をレビューします。[Bunの待機設定](https://bun.com/docs/pm/cli/install#minimum-release-age)・[uvの待機設定](https://docs.astral.sh/uv/concepts/resolution/#dependency-cooldowns)・[Dependabotの待機設定](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#cooldown)

Bunの既知の脆弱性は `bun audit` で調べます。uvのツールにlockがある場合は `uv tool audit pre-commit` も利用できます。使用中のuvがツールのlockや監査に対応していない場合は、導入した版を `uv tool list` で確認し、[PyPAのアドバイザリー](https://github.com/pypa/advisory-database)を参照します。OS・Homebrew・Git系の依存も各配布元のアドバイザリーを確認します。CIは直接管理するformulaとCaskのdeprecated/disabledと、GitHub依存のarchived/disabledを定期的に確認します。

## ローカル検証とCI

```sh
git diff --check
pre-commit run --all-files
./tests/smoke-test.sh --before-setup
```

管理設定とCLIを導入済みの検証環境では、`./tests/smoke-test.sh --after-setup` でNeovimなどの動作を確認できます。macOSとUbuntuのCIは使い捨てrunner上でセットアップを連続実行し、再実行・設定の配備と保持・復元・主要ツールの動作を検証します。Windows版Rio、対話UI、GitHub認証は実環境の確認が必要です。[検証ワークフロー](../.github/workflows/validate.yml)

Betterleaksはコミット時にstagedの変更、CIでは作業ツリーと全到達Git履歴を走査します。ローカルで履歴を確認するには `pre-commit run betterleaks-history --hook-stage manual --all-files` を使います。依存変更時の保守状況の確認には `GITHUB_TOKEN="$(gh auth token)" ./scripts/check-dependency-eol.sh` を使います。
