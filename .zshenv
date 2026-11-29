# 管理版の.zshrcがcompinitを呼ぶ場合だけUbuntu側の二重初期化を省く。
if [[ ${ZDOTDIR:-$HOME}/.zshrc -ef ${${(%):-%x}:A:h}/.zshrc ]]; then
    skip_global_compinit=1
fi
