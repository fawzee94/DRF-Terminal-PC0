{
  description = "Hako: a text editor that draws boxes around blocks of text";

  # The system flake makes this follow its own nixpkgs-unstable, so Hako
  # runs on the very Godot already installed (nothing extra to fetch).
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      godot = pkgs.godot;
    in {
      packages.${system}.default = pkgs.stdenvNoCC.mkDerivation {
        pname = "hako";
        version = "0.1";
        # only what git tracks: no .godot cache, no MCP dev plugin
        src = self;
        nativeBuildInputs = [ godot ];

        buildPhase = ''
          runHook preBuild
          # Godot writes its settings and caches under HOME and XDG folders
          export HOME=$TMPDIR XDG_CONFIG_HOME=$TMPDIR XDG_DATA_HOME=$TMPDIR XDG_CACHE_HOME=$TMPDIR
          # the daily build has no dev tools: the MCP plugin isn't in git
          sed -i '/^MCPRuntimeProbe=/d; s|, "res://addons/godot_mcp/plugin.cfg"||' project.godot
          godot --headless --import
          mkdir -p build
          godot --headless --export-pack "Linux" build/hako.pck
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          install -Dm644 build/hako.pck $out/share/hako/hako.pck
          install -Dm644 standalone/hako.svg $out/share/icons/hicolor/scalable/apps/hako.svg
          install -Dm755 packaging/hako.sh $out/bin/hako
          substituteInPlace $out/bin/hako \
            --subst-var-by shell ${pkgs.runtimeShell} \
            --subst-var-by path ${pkgs.lib.makeBinPath [ pkgs.coreutils pkgs.jq ]} \
            --subst-var-by godot ${godot}/bin/godot \
            --subst-var-by pck $out/share/hako/hako.pck
          # "Open with" lists Hako for text; it isn't made the default
          install -Dm644 /dev/stdin $out/share/applications/hako.desktop <<EOF
          [Desktop Entry]
          Type=Application
          Name=Hako
          GenericName=Text Editor
          Comment=A text editor that draws boxes around blocks of text
          Exec=$out/bin/hako %F
          Icon=hako
          Terminal=false
          Categories=Utility;TextEditor;
          MimeType=text/plain;text/markdown;text/x-python;text/x-shellscript;application/json;application/toml;application/x-yaml;
          EOF
          runHook postInstall
        '';
      };
    };
}
