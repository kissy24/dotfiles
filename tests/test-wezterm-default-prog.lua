-- Evaluate the real config without a GUI; only provide the WezTerm API it uses.
local function identity(value) return value end
local stub = {
    config_builder = function() return {} end,
    action = { SendKey = identity, Multiple = identity, CopyTo = identity, PasteFrom = identity },
    font = identity,
    on = function() end,
}
package.loaded.wezterm = stub
local platforms = {
    darwin = { "zsh", "-lic" },
    windows = { "wsl.exe", "--distribution", "Ubuntu-24.04", "--cd", "~", "--exec", "zsh", "-lic" },
}
for platform, expected in pairs(platforms) do
    stub.target_triple = platform == "darwin" and "aarch64-apple-darwin" or "x86_64-pc-windows-msvc"
    local config = dofile(arg[1])
    local argv = assert(config.default_prog, platform .. " default_prog missing")
    local command = table.remove(argv)
    assert(vim.deep_equal(argv, expected), platform .. ": " .. vim.inspect(argv))
    assert(type(command) == "string" and command:match("exec zsh %-l$"), platform .. " missing login-shell fallback")
    assert(vim.fn.writefile({command}, arg[2] .. "/" .. platform) == 0)
end
