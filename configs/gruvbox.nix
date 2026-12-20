{ pkgs, ... }:
{
  configs.gruvbox = {
    after = [
      "global"
    ];
    plugins = [ pkgs.vimPlugins.gruvbox-nvim ];
    setup = { };
    lua = [
      ''
        -- Give the line number column the same background as the sign column,
        -- so the whole gutter forms a visible edge against the buffer text.
        -- On the cursor line the gutter takes the text background instead.
        local function set_bg(group, bg)
          local hl = vim.api.nvim_get_hl(0, { name = group, link = false })
          hl.bg = bg
          vim.api.nvim_set_hl(0, group, hl)
        end
        local function gutter_edge()
          local sign = vim.api.nvim_get_hl(0, { name = "SignColumn", link = false })
          local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
          set_bg("LineNr", sign.bg)
          for _, group in ipairs({ "CursorLineNr", "CursorLineSign", "CursorLineFold" }) do
            set_bg(group, normal.bg)
          end
          -- Signs inherit the column background (so it changes on the cursor line).
          for _, color in ipairs({ "Red", "Green", "Yellow", "Blue", "Purple", "Aqua", "Orange" }) do
            set_bg("Gruvbox" .. color .. "Sign", nil)
          end
        end
        vim.api.nvim_create_autocmd("ColorScheme", { callback = gutter_edge })
      ''
    ];
    vim = [ "colorscheme gruvbox" ];
  };
}
