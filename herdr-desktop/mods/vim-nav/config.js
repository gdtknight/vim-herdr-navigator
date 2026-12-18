// Default key mappings forwarded to Vim/Neovim panes by vim-nav.
// Overwritten by bin/herdr-desktop-setup.sh when custom --key-* or --resize-px options are used.
export const NAV_KEYS = {
  left: "ctrl-h",
  down: "ctrl-j",
  up: "ctrl-k",
  right: "ctrl-l",
};

export const RESIZE_KEYS = {
  left: "alt-h",
  down: "alt-j",
  up: "alt-k",
  right: "alt-l",
};

export const SWAP_KEYS = {
  left: "alt-shift-h",
  down: "alt-shift-j",
  up: "alt-shift-k",
  right: "alt-shift-l",
};

export const RESIZE_PX = 40;

// Optional extra program keys/names (e.g. ["lazygit", "k9s"]) that receive keys directly.
export const PASSTHROUGH_PROGRAMS = [];
