# Toolchain that renders the specifications (the RISC-V manuals and the CVA6
# specifications): AsciiDoctor and its gems, and the npm tools that
# asciidoctor-diagram calls. Mirrors what .readthedocs.yaml installs, with
# versions locked by nix/docs/ (regenerate with nix/docs/update.sh).
{pkgs}: let
    # .readthedocs.yaml pins Ruby 3.3 and Node 20; nixpkgs no longer ships
    # either (end of life): use its default Ruby and Node 22, the oldest LTS it
    # still has. Keep both in step with the
    # `nixpkgs#ruby` and `nixpkgs#nodejs_22` of nix/docs/update.sh, which locks them.
    ruby = pkgs.ruby;
    nodejs = pkgs.nodejs_22;

    # Gems of the Gemfile of riscv-isa-manual, built from source
    gems = pkgs.bundlerEnv {
        name = "cva6-docs-gems";
        inherit ruby;
        gemdir = ./docs;
        gemConfig =
            pkgs.defaultGemConfig
            // {
                # The mtex2MML of the gem declares a CMake minimum older than 3.5,
                # which CMake 4 refuses
                mathematical = attrs:
                    (pkgs.defaultGemConfig.mathematical attrs)
                    // {
                        CMAKE_POLICY_VERSION_MINIMUM = "3.5";
                    };
            };
    };

    # wavedrom-cli and bytefield-svg: the package.json is a list of
    # dependencies, so install them and expose the binaries of node_modules
    nodeTools = pkgs.buildNpmPackage {
        pname = "cva6-docs-node-tools";
        version = "0.0.1";
        src = ./docs;
        inherit nodejs;
        npmDepsHash = pkgs.lib.removeSuffix "\n" (builtins.readFile ./docs/npm-deps-hash);
        dontNpmBuild = true;
        # canvas (a dependency of wavedrom-cli) has no prebuilt binary offline
        nativeBuildInputs = [pkgs.pkg-config pkgs.python3];
        buildInputs = [pkgs.cairo pkgs.pango pkgs.libjpeg pkgs.giflib pkgs.librsvg];
        postInstall = ''
            mkdir -p $out/bin
            for b in $out/lib/node_modules/*/node_modules/.bin/*; do
                ln -s "$b" "$out/bin/$(basename "$b")"
            done
        '';
    };
in {
    inherit gems nodeTools;
    # What the shell needs on PATH
    packages = [
        gems
        ruby
        nodeTools
        pkgs.graphviz # asciidoctor-diagram
        pkgs.jre_headless # PlantUML of asciidoctor-diagram
        pkgs.ghostscript # rghost
        pkgs.python3 # pygments.rb
    ];
    env = {
        FONTCONFIG_FILE = pkgs.makeFontsConf {
            fontDirectories = [pkgs.dejavu_fonts pkgs.liberation_ttf];
        };
    };
}
