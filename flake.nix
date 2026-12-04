{
    description = "Flake for CVA6 Development";
    inputs = {
        lowrisc-nix.url = "github:lowRISC/lowrisc-nix";

        # Use single nixpkgs based on lowrisc-nix for caching
        nixpkgs.follows = "lowrisc-nix/nixpkgs";
        
        pyproject-nix = {
            url = "github:pyproject-nix/pyproject.nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        uv2nix = {
            url = "github:pyproject-nix/uv2nix";
            inputs.pyproject-nix.follows = "pyproject-nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        pyproject-build-systems = {
            url = "github:pyproject-nix/build-system-pkgs";
            inputs.pyproject-nix.follows = "pyproject-nix";
            inputs.uv2nix.follows = "uv2nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
    };
    outputs = inputs @ {...}: let
        systems = ["x86_64-linux"];
        forEachSystem = inputs.nixpkgs.lib.genAttrs systems;
    in {
        devShells = forEachSystem (
            system: let
                pkgs = import inputs.nixpkgs {inherit system;};
                uvm = pkgs.fetchFromGitHub {
                    owner = "chipsalliance";
                    repo = "uvm-verilator";
                    tag = "uvm-2020-3.2";
                    rootDir = "src";
                    hash = "sha256-1lzbothbn1oq4CnPFS5ZXqW0EnGz3ZGIcbQXzEAAFsY=";
                };
                # Python environment locked by flows/uv.lock (via uv2nix)
                pythonEnv = (import ./nix/python.nix {inherit pkgs inputs;}).env;
                # Ruby gems and npm tools that render the specifications
                docsTools = import ./nix/docs.nix {inherit pkgs;};
                # Verilator with the UVM include directory always supplied
                verilator-uvm = pkgs.symlinkJoin {
                    name = "verilator-uvm";
                    # Verilator 5.050, the version install-verilator.sh and the CI use
                    paths = [inputs.lowrisc-nix.packages.${system}.verilator_5_050];
                    nativeBuildInputs = [pkgs.makeWrapper];
                    postBuild = ''
                        wrapProgram $out/bin/verilator --add-flags "+incdir+${uvm}"
                    '';
                };
            in {
                default = pkgs.mkShell {
                    packages = with pkgs; [
                        # Standard SV Dependencies
                        verilator-uvm
                        # Verible 0.0.4080: the release the checked-in RTL formatting matches
                        inputs.lowrisc-nix.packages.${system}.verible_0_0_4080
                        z3
                        lz4
                        zlib
                        pkg-config
                        sv-lang
                        # Recipe prerequisites: git-dependencies (git apply), zephyr-build, FPGA bootloader
                        git
                        cmake
                        ninja
                        dtc
                        # Build System
                        pythonEnv
                        uv
                        fusesoc
                    ]
                    # Specification rendering: asciidoctor and its gems, wavedrom-cli, ...
                    ++ docsTools.packages;
                    env =
                        {
                            UVM_HOME = uvm;
                            # uv (for `uv lock`) must use the Nix Python and never touch the Nix-built venv
                            UV_PYTHON_DOWNLOADS = "never";
                            UV_NO_SYNC = "1";
                        }
                        // docsTools.env;
                    # Tools such as fusesoc come from nixpkgs with Python 3.14 and leak their
                    # libraries through PYTHONPATH, shadowing the locked 3.12 environment
                    shellHook = "unset PYTHONPATH";
                };
            }
        );
    };
}
