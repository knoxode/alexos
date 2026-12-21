# Plymouth theme "owl-nixos": adi1090x's animated owl with the NixOS snowflake
# under it. The upstream theme is copied unchanged apart from the extra sprite
# appended to owl.script and the two paths in owl.plymouth, which upstream
# bakes in as its own store path.
{
  runCommand,
  adi1090x-plymouth-themes,
  nixos-icons,
}: let
  owl = adi1090x-plymouth-themes.override {selected_themes = ["owl"];};
in
  runCommand "plymouth-theme-owl-nixos" {} ''
    dir=$out/share/plymouth/themes/owl-nixos
    mkdir -p $dir
    cp ${owl}/share/plymouth/themes/owl/*.png $dir/
    cp ${owl}/share/plymouth/themes/owl/owl.script $dir/owl-nixos.script
    chmod u+w $dir/owl-nixos.script
    cp ${nixos-icons}/share/icons/hicolor/256x256/apps/nix-snowflake-white.png $dir/nixos-logo.png

    cat >> $dir/owl-nixos.script <<'EOF'

    //------------------------------------- NixOS logo -----------------------------------
    logo.image = Image("nixos-logo.png");
    logo.h = screen.h / 10;
    logo.scaled = logo.image.Scale(logo.h * logo.image.GetWidth() / logo.image.GetHeight(), logo.h);
    logo.sprite = Sprite(logo.scaled);
    logo.sprite.SetX(screen.half.w - logo.scaled.GetWidth() / 2);
    logo.sprite.SetY(screen.h - logo.h - screen.h / 12);
    EOF

    cat > $dir/owl-nixos.plymouth <<EOF
    [Plymouth Theme]
    Name=owl-nixos
    Description=Animated owl with the NixOS logo
    ModuleName=script

    [script]
    ImageDir=$dir
    ScriptFile=$dir/owl-nixos.script
    EOF
  ''
