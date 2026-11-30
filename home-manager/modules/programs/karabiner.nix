{
  lib,
  pkgs,
  hasGUI ? true,
  ...
}: let
  # Karabiner-Elements reads ~/.config/karabiner/karabiner.json.
  # Key names: https://karabiner-elements.pqrs.org/docs/json/
  # Use Karabiner-EventViewer to find the key_code of a physical key.
  config = {
    global = {
      show_additional_menu_items = true;
      show_profile_name_in_menu_bar = true;
    };
    profiles = [
      {
        name = "Quăng";
        selected = true;
        virtual_hid_keyboard.keyboard_type_v2 = "ansi";
        simple_modifications = [
          # § (ISO key, top left) -> ` (backtick)
          {
            from.key_code = "non_us_backslash";
            to = [{key_code = "grave_accent_and_tilde";}];
          }
        ];
        devices = [
          {
            identifiers = {
              is_keyboard = true;
              product_id = 16421;
              vendor_id = 1155;
            };
            simple_modifications = [
              {
                from.key_code = "left_command";
                to = [{key_code = "right_option";}];
              }
              {
                from.key_code = "left_option";
                to = [{key_code = "left_command";}];
              }
            ];
          }
          {
            identifiers = {
              is_keyboard = true;
              product_id = 20811;
              vendor_id = 20307;
            };
            simple_modifications = [
              {
                from.key_code = "backslash";
                to = [{key_code = "delete_or_backspace";}];
              }
              {
                from.key_code = "delete_or_backspace";
                to = [{key_code = "backslash";}];
              }
            ];
          }
        ];
      }
    ];
  };

  configFile = pkgs.writeText "karabiner.json" (builtins.toJSON config);
in
  lib.mkIf (hasGUI && pkgs.stdenv.hostPlatform.isDarwin) {
    # Copy, do not symlink: Karabiner does not detect changes to a symlinked
    # karabiner.json, and it must be able to write the file.
    home.activation.karabinerConfig = lib.hm.dag.entryAfter ["writeBoundary"] ''
      run mkdir -p "$HOME/.config/karabiner"
      run install -m 600 ${configFile} "$HOME/.config/karabiner/karabiner.json"
    '';
  }
