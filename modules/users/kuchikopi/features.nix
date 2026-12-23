{
  flake.modules.homeManager."user-kuchikopi" = {inputs, ...}: {
    imports = with inputs.self.modules.homeManager; [
      btop
      fastfetch
      opencode
      yazi
    ];
  };
}
