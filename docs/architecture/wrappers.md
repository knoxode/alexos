# Wrapped programs

Programs carry their config: the package is the program plus its settings, so
nothing has to be linked into a home directory. Built with
[nix-wrapper-modules](https://github.com/nix-community/nix-wrapper-modules);
`modules/flake/wrappers.nix` connects it to the hosts and accounts.

Hyprland is not wrapped. Its Lua has to reload live from the checkout; see
[hyprland.md](hyprland.md).

| Program | File | Who gets it |
|---|---|---|
| zsh, tmux | `modules/shell/zsh/zsh.nix`, `modules/shell/tmux.nix` | every account and root |
| ghostty | `modules/desktop/ghostty/ghostty.nix` | every account |
| noctalia | `modules/desktop/noctalia/settings.nix` | every account, with its own paths |
| btop, codex, fastfetch, yazi | `modules/shell/`, `modules/editor/codex/` | accounts that enable it |

## One definition, three uses

```nix
flake.wrappers.btop = {wlib, ...}: {
  imports = [wlib.wrapperModules.btop];
  settings.vim_keys = true;
};
```

1. **Anywhere**: `nix run .#btop`, or `nix run github:knoxode/alexos#btop` on a
   machine that has none of this installed. `.#tmux` starts our zsh, which brings
   its prompt, fzf and zoxide.
2. **For one account**: `alexos.users.<name>.wrappers.btop.enable = true`. The
   wrapper's other options are there too, and change it for that account only:
   `alexos.users.<name>.wrappers.btop.settings.vim_keys = lib.mkForce false`.
3. **For every account**: import `config.flake.wrappers.<program>.install` in the
   NixOS module and set `wrappers.<program>.enable`, as tmux does.

Any file can add to a wrapper. `modules/desktop/stylix/programs.nix` gives btop,
tmux, yazi and zsh their colours that way.

## Completion in Neovim

nixd completes a wrapper's options at `alexos.users.<name>.wrappers.<program>.` and at
`flake.wrappers.<program>.`, as plain settings or inside a function.

It is our own patched nixd (`modules/editor/nvf/vim/nixd-patches`). It completes from the
flake of the file being edited, with this host's options, or the first host's in a flake
that does not have this one. Outside any flake it uses the checkout in `alexos.repoRoot`.
Neovim restarts it when a file that declares options changes and the flake still
evaluates. A new file counts once git knows it: `git add` it.

Noctalia's options are generated when Nix evaluates them, from the Noctalia in
`flake.lock`: `modules/desktop/noctalia/options.py` asks it for every setting and
its default. A setting it misses is still accepted; one that Noctalia itself
rejects fails the build. Keep only what differs from the defaults in
`modules/desktop/noctalia/settings.nix`.

## What to know

- A running program keeps the config it was started with. Restart it after a
  switch.
- A config file in the home is ignored by a wrapped program, `~/.zshrc` included.
- `ghostty +show-config` does not know the built-in config. Read `ghostty-config`
  in the package instead.
- Still linked in the home, because the program looks nowhere else: the one
  line of Ghostty config that Noctalia looks for before it recolours running
  terminals.
- Not wrapped: bash (`nix develop` and scripts start it by path, past any wrapper),
  GTK, Qt and SSH config (read by many programs), Hermes (a service). Neovim and
  Firefox have wrappers of their own; `nix run .#neovim` is the owner's Neovim.
