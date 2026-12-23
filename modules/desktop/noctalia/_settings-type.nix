# The type of Noctalia's settings: an option for each setting that this version of
# Noctalia knows, for completion and to catch mistakes. options.py lists them.
# Settings it misses are still accepted. An option left alone is null, and is not
# written.
{
  lib,
  pkgs,
}: let
  settings =
    pkgs.runCommand "noctalia-options.json" {nativeBuildInputs = [pkgs.python3];}
    "python3 ${./options.py} ${pkgs.noctalia} ${pkgs.noctalia.src} $out";

  inherit (lib) types;

  valueType = option:
    {
      inherit (types) anything bool int number;
      string = types.str;
      strings = types.listOf types.str;
      list = types.listOf types.anything;
      attrs = types.attrsOf types.anything;
      enum = types.enum option.values;
    }.${
      option.type
    };

  mkSetting = option:
    lib.mkOption {
      type = types.nullOr (valueType option);
      default = null;
      description = lib.concatStringsSep "\n\n" (
        lib.optional (option ? description) option.description
        ++ lib.optional (option ? values) "One of: ${lib.concatMapStringsSep ", " (v: "`${v}`") option.values}."
        ++ lib.optional (option ? defaultText || option ? default) "Default: `${option.defaultText or (builtins.toJSON option.default)}`"
      );
    };

  # Tables whose entries can have any name: one entry is the model for the rest.
  # nixd completes only names it knows, so `table` also lists our bar, `widgets`.
  models = {
    bar = "default";
    "idle.behavior" = "lock";
  };

  isSetting = node: node ? type && lib.isString node.type;

  table = path: nodes: let
    name = lib.concatStringsSep "." path;
    entry = key: node:
      if isSetting node
      then mkSetting node
      else
        lib.mkOption {
          type = table (path ++ [key]) node;
          default = {};
          description = "Noctalia's `[${lib.concatStringsSep "." (path ++ [key])}]` settings.";
        };
  in
    types.submodule {
      freeformType = types.attrsOf (
        if models ? ${name}
        then table (path ++ ["<name>"]) nodes.${models.${name}}
        else types.anything
      );
      options = lib.mapAttrs entry (nodes // lib.optionalAttrs (name == "bar") {widgets = nodes.default;});
    };

  # What was set, without the options left alone.
  prune = value:
    if lib.isAttrs value && !lib.isDerivation value
    then lib.filterAttrs (_: v: v != null && v != {}) (lib.mapAttrs (_: prune) value)
    else value;
in
  lib.mkOption {
    type = table [] (
      lib.foldlAttrs
      (tree: path: option: lib.recursiveUpdate tree (lib.setAttrByPath (lib.splitString "." path) option))
      {}
      (lib.importJSON settings)
    );
    default = {};
    apply = prune;
    description = "Noctalia's settings. See <https://docs.noctalia.dev/noctalia/>.";
  }
