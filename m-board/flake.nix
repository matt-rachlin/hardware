{
  description = "m-board: a board designed in KiCad (open source), sourced from Mouser, Digi-Key or LCSC, etched at home or made by a fab house";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/d407951447dcd00442e97087bf374aad70c04cea";   # the same pin as m-sys on 2026-10-22, so kicad is one store path on the desk
  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in {
      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [ kicad gerbv just python313 ruff freerouting ];   # freerouting: the open-source autorouter
        # tools/panel.py drives KiCad's own Python bindings (pcbnew); they live in kicad.base for this python
        shellHook = "export PYTHONPATH=${pkgs.kicad.base}/lib/python3.13/site-packages:$PYTHONPATH";
      };
    };
}
