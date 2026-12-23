# How to write Nix here

Read this before adding or changing anything under `modules/`. The aim is a
codebase that is easy to read, small, completes in the editor, and installs each
package once.

## Where a thing goes

| You want to | Write |
|---|---|
| Set something on every host | `flake.modules.nixos.common` |
| Set something on hosts with a screen, or for games | `flake.modules.nixos.desktop` or `.gaming` |
| Support hardware or a service only some hosts have | a name of its own, such as `flake.modules.nixos.razer`, imported in `modules/hosts/<host>/default.nix` |
| Configure a program | `flake.wrappers.<program>` |
| Give one account a program or package | `alexos.users.<name>.wrappers.<program>.enable`, or `.packages` |
| Configure Hyprland | the Lua in `modules/hyprland/lua`, the one config that reloads live |

- **One feature, one file**, in the folder for its domain, named after the feature.
  `import-tree` loads it: there is no list to add it to. A misspelled bundle name
  loads nowhere and nothing warns.
- **Keep everything about a feature in its file**, including its package, overlay and
  aliases. Not in `modules/base/system.nix` because that is where overlays are.
  The same goes for:
  - its options: declare an option in the file that reads it;
  - its secrets, beside the service that uses them;
  - its firewall ports, beside the service that listens on them;
  - its binary cache, which goes when the flake input it served goes.
- **Do not split further than features.** Neovim's on/off switches are one file,
  `modules/editor/nvf/vim/settings.nix`, not one file per plugin.
- **No Home Manager and no config files written to the home** when a NixOS option or
  a wrapper can do it.

## What a file looks like

A feature that needs nothing takes no arguments:

```nix
{
  flake.wrappers.zsh = {
    zshAliases = {
      g = "git";
      gs = "git status";
    };
  };
}
```

One that needs packages or config asks only for those:

```nix
{
  flake.modules.nixos.razer = {
    config,
    pkgs,
    ...
  }: {
    hardware.openrazer = {
      enable = true;
      users = [config.alexos.owner];
    };
    environment.systemPackages = [pkgs.polychromatic];
  };
}
```

- No `{...}:` or `_:` in front of a module that uses no arguments.
- No quotes around a name unless Nix needs them: `nixos.razer`, not `nixos."razer"`.
  `".config/btop"` and `"lock@eDP-1"` need them.
- One setting in a group goes on one line: `ui.enable = false;`.
- Repeated entries get a small local function, as `map` does for the keys in
  `modules/editor/nvf/vim/keymaps.nix`. Nothing larger until it is needed twice.
- A comment says why, never what. Leave out anything the option name already says.
- Never hard-code a user name: use `config.alexos.owner`.

## Settings

- **Write only what differs from the program's defaults.** No `enable = false` for
  something that is already off. If the default was rejected for a reason worth
  knowing, write the reason as a comment on what is used instead.
- Prefer the upstream option to a config file, and a config file to a script.
- **Keep options completing in the editor.** nixd cannot see inside a function, so write
  a wrapper's settings as a plain set when they need no `pkgs`:

  ```nix
  flake.wrappers.noctalia.settings = {
    location.auto_locate = true;
    shell.font_family = "Roboto Flex";
  };
  ```

- **Generate lists of options, never copy them by hand.** Noctalia's come from the
  installed version: see `modules/desktop/noctalia/_settings-type.nix`. The same goes
  for docs: link to the file rather than repeating its settings.

## Programs that call other programs

Name the package, so it works on any host and nothing depends on `PATH`:

```nix
cat = lib.getExe pkgs.bat;
```

Use `lib.getExe' pkgs.kitty "kitten"` when the command is not the package's main one.
For a wrapper whose config or scripts call tools by name, list them:
`runtimePkgs = [pkgs.git];`. Do not also add them to `environment.systemPackages`.

`pkgs` is an argument of the module or wrapper, not of the file around it. See
[wrappers.md](architecture/wrappers.md) for how wrappers reach the accounts.

## No package twice

- A new flake input gets `inputs.nixpkgs.follows = "nixpkgs"`. If it does not build that
  way, say why in a comment beside it.
- Before adding a package, check that no module already installs it.
- An overlay or patch changes a package's hash, and that of everything containing it, so
  it no longer comes from the NixOS cache. Avoid it. If one program needs a patched
  package, patch it in that program's file and not for the whole system, as
  `modules/editor/nvf/vim/extendedNixdOpts.nix` does with nixd, and write down what would
  let us remove it.

## Before you finish

1. `nix fmt`
2. Evaluate every host the change reaches: `reuby`, `node` and `nomad` for `common`.

   ```sh
   nix eval --raw .#nixosConfigurations.nomad.config.system.build.toplevel.drvPath
   ```

3. For a change that should only tidy up, compare that path before and after. The same
   path means the system is the same.
4. Look at the diff once more for anything that could go.
