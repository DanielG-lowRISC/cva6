# Python environment of the flows (cook.py and the recipes), locked by
# flows/uv.lock and built with uv2nix. Update it with `uv lock --project flows`.
{
    pkgs,
    inputs,
}: let
    workspace = inputs.uv2nix.lib.workspace.loadWorkspace {workspaceRoot = ../flows;};

    pythonSet =
        (pkgs.callPackage inputs.pyproject-nix.build.packages {python = pkgs.python312;})
        .overrideScope (
            pkgs.lib.composeManyExtensions [
                inputs.pyproject-build-systems.overlays.default
                # Prefer wheels, so packages without an sdist build (nanobind-backend) work
                (workspace.mkPyprojectOverlay {sourcePreference = "wheel";})
                (final: prev: {
                    # sdist-only packages that need their build system declared
                    docopt = prev.docopt.overrideAttrs (old: {
                        nativeBuildInputs =
                            old.nativeBuildInputs
                            ++ final.resolveBuildSystem {setuptools = [];};
                    });
                    # Prebuilt wheels link against libstdc++
                    pyslang = prev.pyslang.overrideAttrs (old: {
                        buildInputs = (old.buildInputs or []) ++ [pkgs.stdenv.cc.cc.lib];
                    });
                    nanobind-backend = prev.nanobind-backend.overrideAttrs (old: {
                        buildInputs = (old.buildInputs or []) ++ [pkgs.stdenv.cc.cc.lib];
                    });
                })
            ]
        );
in {
    inherit workspace pythonSet;
    # The virtual environment with every dependency of flows/pyproject.toml
    env = pythonSet.mkVirtualEnv "cva6-flows-env" workspace.deps.default;
}
