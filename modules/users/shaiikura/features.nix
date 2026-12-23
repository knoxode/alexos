{
  flake.modules.homeManager."user-shaiikura" = {inputs, ...}: {
    imports = with inputs.self.modules.homeManager; [
      btop
      fastfetch
      opencode
      yazi
    ];
  };
}
