# What the git aliases call, named and behaving as in oh-my-zsh, where the
# aliases come from. For zsh and bash.
let
  functions = ''
    git_current_branch() {
      git symbolic-ref --quiet --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null
    }

    # The first of the usual names that exists, here or on the remote.
    __git_first_branch() {
      local name remote
      for name in "$@"; do
        for remote in refs/heads refs/remotes/origin refs/remotes/upstream; do
          if git show-ref -q --verify "$remote/$name"; then
            echo "$name"
            return
          fi
        done
      done
      echo "no branch named any of: $*" >&2
      return 1
    }
    git_main_branch() { __git_first_branch main trunk mainline default stable master; }
    git_develop_branch() { __git_first_branch dev devel develop development; }

    # Pulls the current branch, or the one named, with a rebase.
    ggu() { git pull --rebase origin "''${1:-$(git_current_branch)}"; }
  '';
in {
  flake.wrappers.zsh = {pkgs, ...}: {
    runtimePkgs = [pkgs.git];
    zshrc.content = functions;
  };

  flake.modules.nixos.common.programs.bash.interactiveShellInit = functions;
}
