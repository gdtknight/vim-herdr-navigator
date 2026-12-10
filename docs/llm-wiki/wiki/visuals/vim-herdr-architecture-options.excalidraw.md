---
id: vim-herdr-navigator-finalized-architecture-and-ipc-layers
type: excalidraw
excalidraw-plugin: parsed
tags:
  - excalidraw
  - architecture
  - adr
  - ipc
  - c99
  - herdr
  - neovim
  - vim
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[vim-herdr-navigator-architecture-adr]]"
  - "[[herdr-ipc-and-routing]]"
  - "[[neovim-lua-plugin-architecture]]"
---
==⚠ Switch to EXCALIDRAW VIEW in the MORE OPTIONS menu of this document. ⚠==

# Excalidraw Data
## Text Elements
Herdr TUI & Server (Protocol 22) ^grp-title-grp-herdr

Outer Key Router (bin/herdr-nav) ^grp-title-grp-router

Hybrid Editor Plugin (Neovim + Vim) ^grp-title-grp-editor

config.toml / herdr-plugin.toml
plugin_action or shell
ctrl+h / j / k / l ^herdr-keys-text

native/herdr_nav.c (C99)
~5.8ms / 0 deps / 16.8KB
POSIX sh Fallback (~18ms) ^c99-router-text

Herdr Socket API (v22)
1 req/conn NDJSON (~0.5ms)
process_info / send_keys / focus / zoom ^herdr-api-text

plugin/herdr_navigator.vim
has('nvim-0.10') 자동 분기 ^plugin-entry-text

lua/herdr_navigator/
navigator + zoom + save
Floating + Terminal + checkhealth ^nvim-lua-text

autoload/herdr_navigator.vim
Classic Vim 8+/9+
ch_open unix (~0.5ms) -> --focus-only ^vim-script-text

3-Tier Transport Router
1. Direct Socket (~0.5ms)
2. herdr-nav --focus-only (~5.8ms)
3. Stale-safe CLI / TMUX ^mux-adapter-text

trigger ^edge-0-herdr-keys-to-c99-router-label

process_info -> send_keys/focus ^edge-1-c99-router-to-herdr-api-label

PTY ctrl+hjkl ^edge-2-herdr-api-to-plugin-entry-label

Neovim 0.10+ ^edge-3-plugin-entry-to-nvim-lua-label

Classic Vim ^edge-4-plugin-entry-to-vim-script-label

at edge ^edge-5-nvim-lua-to-mux-adapter-label

at edge ^edge-6-vim-script-to-mux-adapter-label

pane.focus_direction ^edge-7-mux-adapter-to-herdr-api-label

## Element Links
^herdr-keys: [[src-herdr-default-config]]
^c99-router: [[vim-herdr-navigator-architecture-adr]]
^herdr-api: [[src-herdr-api-schema-v22]]
^plugin-entry: [[neovim-lua-plugin-architecture]]
^nvim-lua: [[edge-and-zoom-semantics]]
^vim-script: [[vim-herdr-navigator-architecture-adr]]
^mux-adapter: [[herdr-ipc-and-routing]]

%%
## Drawing
```json
{
  "type": "excalidraw",
  "version": 2,
  "source": "https://excalidraw.com",
  "elements": [
    {
      "id": "grp-grp-herdr",
      "type": "rectangle",
      "x": 56.0,
      "y": 102.0,
      "width": 1233.6,
      "height": 148.0,
      "angle": 0,
      "strokeColor": "#0c8599",
      "backgroundColor": "#f8f9fa",
      "fillStyle": "solid",
      "strokeWidth": 1,
      "strokeStyle": "dashed",
      "roughness": 1,
      "opacity": 60,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 1014815248,
      "version": 1,
      "versionNonce": 1014815249,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false
    },
    {
      "id": "grp-title-grp-herdr",
      "type": "text",
      "x": 68.0,
      "y": 112.0,
      "width": 259.8,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#0c8599",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 1663115217,
      "version": 1,
      "versionNonce": 1663115218,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Herdr TUI & Server (Protocol 22)",
      "originalText": "Herdr TUI & Server (Protocol 22)",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "left",
      "verticalAlign": "top",
      "containerId": null,
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "grp-grp-router",
      "type": "rectangle",
      "x": 481.7,
      "y": 102.0,
      "width": 308.0,
      "height": 148.0,
      "angle": 0,
      "strokeColor": "#6741d9",
      "backgroundColor": "#f8f9fa",
      "fillStyle": "solid",
      "strokeWidth": 1,
      "strokeStyle": "dashed",
      "roughness": 1,
      "opacity": 60,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 268810454,
      "version": 1,
      "versionNonce": 268810455,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false
    },
    {
      "id": "grp-title-grp-router",
      "type": "text",
      "x": 493.7,
      "y": 112.0,
      "width": 259.8,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#6741d9",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 112601686,
      "version": 1,
      "versionNonce": 112601687,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Outer Key Router (bin/herdr-nav)",
      "originalText": "Outer Key Router (bin/herdr-nav)",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "left",
      "verticalAlign": "top",
      "containerId": null,
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "grp-grp-editor",
      "type": "rectangle",
      "x": 1351.6,
      "y": 36.0,
      "width": 1346.5,
      "height": 280.0,
      "angle": 0,
      "strokeColor": "#2f9e44",
      "backgroundColor": "#f8f9fa",
      "fillStyle": "solid",
      "strokeWidth": 1,
      "strokeStyle": "dashed",
      "roughness": 1,
      "opacity": 60,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 421968715,
      "version": 1,
      "versionNonce": 421968716,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false
    },
    {
      "id": "grp-title-grp-editor",
      "type": "text",
      "x": 1363.6,
      "y": 46.0,
      "width": 284.2,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#2f9e44",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 261433803,
      "version": 1,
      "versionNonce": 261433804,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Hybrid Editor Plugin (Neovim + Vim)",
      "originalText": "Hybrid Editor Plugin (Neovim + Vim)",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "left",
      "verticalAlign": "top",
      "containerId": null,
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "herdr-keys",
      "type": "rectangle",
      "x": 80.0,
      "y": 146.0,
      "width": 315.7,
      "height": 80.0,
      "angle": 0,
      "strokeColor": "#1971c2",
      "backgroundColor": "#d0ebff",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 1286851214,
      "version": 1,
      "versionNonce": 1286851215,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "herdr-keys-text",
          "type": "text"
        },
        {
          "id": "edge-0-herdr-keys-to-c99-router",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[src-herdr-default-config]]",
      "locked": false
    },
    {
      "id": "herdr-keys-text",
      "type": "text",
      "x": 94.0,
      "y": 156.0,
      "width": 287.7,
      "height": 60.0,
      "angle": 0,
      "strokeColor": "#1e1e1e",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 787373683,
      "version": 1,
      "versionNonce": 787373684,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "config.toml / herdr-plugin.toml\nplugin_action or shell\nctrl+h / j / k / l",
      "originalText": "config.toml / herdr-plugin.toml\nplugin_action or shell\nctrl+h / j / k / l",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "herdr-keys",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "c99-router",
      "type": "rectangle",
      "x": 505.7,
      "y": 146.0,
      "width": 260.0,
      "height": 80.0,
      "angle": 0,
      "strokeColor": "#6741d9",
      "backgroundColor": "#e5dbff",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 456188417,
      "version": 1,
      "versionNonce": 456188418,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "c99-router-text",
          "type": "text"
        },
        {
          "id": "edge-0-herdr-keys-to-c99-router",
          "type": "arrow"
        },
        {
          "id": "edge-1-c99-router-to-herdr-api",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[vim-herdr-navigator-architecture-adr]]",
      "locked": false
    },
    {
      "id": "c99-router-text",
      "type": "text",
      "x": 519.7,
      "y": 156.0,
      "width": 232.0,
      "height": 60.0,
      "angle": 0,
      "strokeColor": "#1e1e1e",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 789863298,
      "version": 1,
      "versionNonce": 789863299,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "native/herdr_nav.c (C99)\n~5.8ms / 0 deps / 16.8KB\nPOSIX sh Fallback (~18ms)",
      "originalText": "native/herdr_nav.c (C99)\n~5.8ms / 0 deps / 16.8KB\nPOSIX sh Fallback (~18ms)",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "c99-router",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "herdr-api",
      "type": "rectangle",
      "x": 875.7,
      "y": 146.0,
      "width": 389.9,
      "height": 80.0,
      "angle": 0,
      "strokeColor": "#0c8599",
      "backgroundColor": "#c5f6fa",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 1915080915,
      "version": 1,
      "versionNonce": 1915080916,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "herdr-api-text",
          "type": "text"
        },
        {
          "id": "edge-1-c99-router-to-herdr-api",
          "type": "arrow"
        },
        {
          "id": "edge-2-herdr-api-to-plugin-entry",
          "type": "arrow"
        },
        {
          "id": "edge-7-mux-adapter-to-herdr-api",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[src-herdr-api-schema-v22]]",
      "locked": false
    },
    {
      "id": "herdr-api-text",
      "type": "text",
      "x": 889.7,
      "y": 156.0,
      "width": 361.9,
      "height": 60.0,
      "angle": 0,
      "strokeColor": "#1e1e1e",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 684848872,
      "version": 1,
      "versionNonce": 684848873,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Herdr Socket API (v22)\n1 req/conn NDJSON (~0.5ms)\nprocess_info / send_keys / focus / zoom",
      "originalText": "Herdr Socket API (v22)\n1 req/conn NDJSON (~0.5ms)\nprocess_info / send_keys / focus / zoom",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "herdr-api",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "plugin-entry",
      "type": "diamond",
      "x": 1375.6,
      "y": 142.8,
      "width": 363.6,
      "height": 86.4,
      "angle": 0,
      "strokeColor": "#c2255c",
      "backgroundColor": "#ffdeeb",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 1865355641,
      "version": 1,
      "versionNonce": 1865355642,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "plugin-entry-text",
          "type": "text"
        },
        {
          "id": "edge-2-herdr-api-to-plugin-entry",
          "type": "arrow"
        },
        {
          "id": "edge-3-plugin-entry-to-nvim-lua",
          "type": "arrow"
        },
        {
          "id": "edge-4-plugin-entry-to-vim-script",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[neovim-lua-plugin-architecture]]",
      "locked": false
    },
    {
      "id": "plugin-entry-text",
      "type": "text",
      "x": 1436.8,
      "y": 166.0,
      "width": 241.3,
      "height": 40.0,
      "angle": 0,
      "strokeColor": "#1e1e1e",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 365922611,
      "version": 1,
      "versionNonce": 365922612,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "plugin/herdr_navigator.vim\nhas('nvim-0.10') 자동 분기",
      "originalText": "plugin/herdr_navigator.vim\nhas('nvim-0.10') 자동 분기",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "plugin-entry",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "nvim-lua",
      "type": "rectangle",
      "x": 1867.8,
      "y": 80.0,
      "width": 334.2,
      "height": 80.0,
      "angle": 0,
      "strokeColor": "#2f9e44",
      "backgroundColor": "#d3f9d8",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 449510470,
      "version": 1,
      "versionNonce": 449510471,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "nvim-lua-text",
          "type": "text"
        },
        {
          "id": "edge-3-plugin-entry-to-nvim-lua",
          "type": "arrow"
        },
        {
          "id": "edge-5-nvim-lua-to-mux-adapter",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[edge-and-zoom-semantics]]",
      "locked": false
    },
    {
      "id": "nvim-lua-text",
      "type": "text",
      "x": 1881.8,
      "y": 90.0,
      "width": 306.2,
      "height": 60.0,
      "angle": 0,
      "strokeColor": "#1e1e1e",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 353039129,
      "version": 1,
      "versionNonce": 353039130,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "lua/herdr_navigator/\nnavigator + zoom + save\nFloating + Terminal + checkhealth",
      "originalText": "lua/herdr_navigator/\nnavigator + zoom + save\nFloating + Terminal + checkhealth",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "nvim-lua",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "vim-script",
      "type": "rectangle",
      "x": 1849.2,
      "y": 212.0,
      "width": 371.4,
      "height": 80.0,
      "angle": 0,
      "strokeColor": "#6741d9",
      "backgroundColor": "#e5dbff",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 551182842,
      "version": 1,
      "versionNonce": 551182843,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "vim-script-text",
          "type": "text"
        },
        {
          "id": "edge-4-plugin-entry-to-vim-script",
          "type": "arrow"
        },
        {
          "id": "edge-6-vim-script-to-mux-adapter",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[vim-herdr-navigator-architecture-adr]]",
      "locked": false
    },
    {
      "id": "vim-script-text",
      "type": "text",
      "x": 1863.2,
      "y": 222.0,
      "width": 343.4,
      "height": 60.0,
      "angle": 0,
      "strokeColor": "#1e1e1e",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 219925047,
      "version": 1,
      "versionNonce": 219925048,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "autoload/herdr_navigator.vim\nClassic Vim 8+/9+\nch_open unix (~0.5ms) -> --focus-only",
      "originalText": "autoload/herdr_navigator.vim\nClassic Vim 8+/9+\nch_open unix (~0.5ms) -> --focus-only",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "vim-script",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "mux-adapter",
      "type": "rectangle",
      "x": 2330.6,
      "y": 136.0,
      "width": 343.5,
      "height": 100.0,
      "angle": 0,
      "strokeColor": "#e8590c",
      "backgroundColor": "#ffe8cc",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 3
      },
      "seed": 1293912392,
      "version": 1,
      "versionNonce": 1293912393,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "mux-adapter-text",
          "type": "text"
        },
        {
          "id": "edge-5-nvim-lua-to-mux-adapter",
          "type": "arrow"
        },
        {
          "id": "edge-6-vim-script-to-mux-adapter",
          "type": "arrow"
        },
        {
          "id": "edge-7-mux-adapter-to-herdr-api",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[herdr-ipc-and-routing]]",
      "locked": false
    },
    {
      "id": "mux-adapter-text",
      "type": "text",
      "x": 2344.6,
      "y": 146.0,
      "width": 315.5,
      "height": 80.0,
      "angle": 0,
      "strokeColor": "#1e1e1e",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 1301531807,
      "version": 1,
      "versionNonce": 1301531808,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "3-Tier Transport Router\n1. Direct Socket (~0.5ms)\n2. herdr-nav --focus-only (~5.8ms)\n3. Stale-safe CLI / TMUX",
      "originalText": "3-Tier Transport Router\n1. Direct Socket (~0.5ms)\n2. herdr-nav --focus-only (~5.8ms)\n3. Stale-safe CLI / TMUX",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "mux-adapter",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-0-herdr-keys-to-c99-router",
      "type": "arrow",
      "x": 395.7,
      "y": 186.0,
      "width": 110.0,
      "height": 0.0,
      "angle": 0,
      "strokeColor": "#495057",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 2
      },
      "seed": 353779847,
      "version": 1,
      "versionNonce": 353779848,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-0-herdr-keys-to-c99-router-label",
          "type": "text"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false,
      "points": [
        [
          0,
          0
        ],
        [
          110.0,
          0.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "herdr-keys",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "c99-router",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-0-herdr-keys-to-c99-router-label",
      "type": "text",
      "x": 422.3,
      "y": 177.2,
      "width": 56.8,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#343a40",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 1039193835,
      "version": 1,
      "versionNonce": 1039193836,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "trigger",
      "originalText": "trigger",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-0-herdr-keys-to-c99-router",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-1-c99-router-to-herdr-api",
      "type": "arrow",
      "x": 765.7,
      "y": 186.0,
      "width": 110.0,
      "height": 0.0,
      "angle": 0,
      "strokeColor": "#495057",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 2
      },
      "seed": 1700139137,
      "version": 1,
      "versionNonce": 1700139138,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-1-c99-router-to-herdr-api-label",
          "type": "text"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false,
      "points": [
        [
          0,
          0
        ],
        [
          110.0,
          0.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "c99-router",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "herdr-api",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-1-c99-router-to-herdr-api-label",
      "type": "text",
      "x": 694.9,
      "y": 177.2,
      "width": 251.7,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#343a40",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 476039762,
      "version": 1,
      "versionNonce": 476039763,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "process_info -> send_keys/focus",
      "originalText": "process_info -> send_keys/focus",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-1-c99-router-to-herdr-api",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-2-herdr-api-to-plugin-entry",
      "type": "arrow",
      "x": 1265.6,
      "y": 186.0,
      "width": 110.0,
      "height": 0.0,
      "angle": 0,
      "strokeColor": "#495057",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 2
      },
      "seed": 1691933662,
      "version": 1,
      "versionNonce": 1691933663,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-2-herdr-api-to-plugin-entry-label",
          "type": "text"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false,
      "points": [
        [
          0,
          0
        ],
        [
          110.0,
          0.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "herdr-api",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "plugin-entry",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-2-herdr-api-to-plugin-entry-label",
      "type": "text",
      "x": 1267.8,
      "y": 177.2,
      "width": 105.6,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#343a40",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 1053729678,
      "version": 1,
      "versionNonce": 1053729679,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "PTY ctrl+hjkl",
      "originalText": "PTY ctrl+hjkl",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-2-herdr-api-to-plugin-entry",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-3-plugin-entry-to-nvim-lua",
      "type": "arrow",
      "x": 1739.2,
      "y": 186.0,
      "width": 128.6,
      "height": 66.0,
      "angle": 0,
      "strokeColor": "#495057",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 2
      },
      "seed": 2063000301,
      "version": 1,
      "versionNonce": 2063000302,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-3-plugin-entry-to-nvim-lua-label",
          "type": "text"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false,
      "points": [
        [
          0,
          0
        ],
        [
          128.6,
          -66.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "plugin-entry",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "nvim-lua",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-3-plugin-entry-to-nvim-lua-label",
      "type": "text",
      "x": 1754.8,
      "y": 144.2,
      "width": 97.4,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#343a40",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 193788678,
      "version": 1,
      "versionNonce": 193788679,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Neovim 0.10+",
      "originalText": "Neovim 0.10+",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-3-plugin-entry-to-nvim-lua",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-4-plugin-entry-to-vim-script",
      "type": "arrow",
      "x": 1739.2,
      "y": 186.0,
      "width": 110.0,
      "height": 66.0,
      "angle": 0,
      "strokeColor": "#495057",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "dashed",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 2
      },
      "seed": 555337814,
      "version": 1,
      "versionNonce": 555337815,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-4-plugin-entry-to-vim-script-label",
          "type": "text"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false,
      "points": [
        [
          0,
          0
        ],
        [
          110.0,
          66.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "plugin-entry",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "vim-script",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-4-plugin-entry-to-vim-script-label",
      "type": "text",
      "x": 1749.5,
      "y": 210.2,
      "width": 89.3,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#343a40",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 1405951523,
      "version": 1,
      "versionNonce": 1405951524,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Classic Vim",
      "originalText": "Classic Vim",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-4-plugin-entry-to-vim-script",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-5-nvim-lua-to-mux-adapter",
      "type": "arrow",
      "x": 2202.0,
      "y": 120.0,
      "width": 128.6,
      "height": 66.0,
      "angle": 0,
      "strokeColor": "#495057",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 2
      },
      "seed": 955336681,
      "version": 1,
      "versionNonce": 955336682,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-5-nvim-lua-to-mux-adapter-label",
          "type": "text"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false,
      "points": [
        [
          0,
          0
        ],
        [
          128.6,
          66.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "nvim-lua",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "mux-adapter",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-5-nvim-lua-to-mux-adapter-label",
      "type": "text",
      "x": 2237.9,
      "y": 144.2,
      "width": 56.8,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#343a40",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 1175701731,
      "version": 1,
      "versionNonce": 1175701732,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "at edge",
      "originalText": "at edge",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-5-nvim-lua-to-mux-adapter",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-6-vim-script-to-mux-adapter",
      "type": "arrow",
      "x": 2220.6,
      "y": 252.0,
      "width": 110.0,
      "height": 66.0,
      "angle": 0,
      "strokeColor": "#495057",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "dashed",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 2
      },
      "seed": 1021663729,
      "version": 1,
      "versionNonce": 1021663730,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-6-vim-script-to-mux-adapter-label",
          "type": "text"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false,
      "points": [
        [
          0,
          0
        ],
        [
          110.0,
          -66.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "vim-script",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "mux-adapter",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-6-vim-script-to-mux-adapter-label",
      "type": "text",
      "x": 2247.2,
      "y": 210.2,
      "width": 56.8,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#343a40",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 1325470308,
      "version": 1,
      "versionNonce": 1325470309,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "at edge",
      "originalText": "at edge",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-6-vim-script-to-mux-adapter",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-7-mux-adapter-to-herdr-api",
      "type": "arrow",
      "x": 2330.6,
      "y": 186.0,
      "width": 1065.0,
      "height": 0.0,
      "angle": 0,
      "strokeColor": "#495057",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": {
        "type": 2
      },
      "seed": 1707683274,
      "version": 1,
      "versionNonce": 1707683275,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-7-mux-adapter-to-herdr-api-label",
          "type": "text"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false,
      "points": [
        [
          0,
          0
        ],
        [
          -1065.0,
          0.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "mux-adapter",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "herdr-api",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-7-mux-adapter-to-herdr-api-label",
      "type": "text",
      "x": 1716.9,
      "y": 177.2,
      "width": 162.4,
      "height": 17.5,
      "angle": 0,
      "strokeColor": "#343a40",
      "backgroundColor": "transparent",
      "fillStyle": "solid",
      "strokeWidth": 2,
      "strokeStyle": "solid",
      "roughness": 1,
      "opacity": 100,
      "groupIds": [],
      "frameId": null,
      "roundness": null,
      "seed": 144317489,
      "version": 1,
      "versionNonce": 144317490,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "pane.focus_direction",
      "originalText": "pane.focus_direction",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-7-mux-adapter-to-herdr-api",
      "lineHeight": 1.25,
      "autoResize": true
    }
  ],
  "appState": {
    "gridSize": 20,
    "viewBackgroundColor": "#ffffff"
  },
  "files": {}
}
```
%%
