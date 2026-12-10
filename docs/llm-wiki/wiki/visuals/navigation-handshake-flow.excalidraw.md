---
id: ctrl-h-j-k-l-bidirectional-handshake-flow
type: excalidraw
excalidraw-plugin: parsed
tags:
  - excalidraw
  - handshake
  - navigation
  - architecture
created: 2026-12-10
updated: 2026-12-10
sources:
  - "[[bidirectional-navigation-handshake]]"
  - "[[nvim-detection-strategies]]"
  - "[[edge-and-zoom-semantics]]"
---
==⚠ Switch to EXCALIDRAW VIEW in the MORE OPTIONS menu of this document. ⚠==

# Excalidraw Data
## Text Elements
Stage A: Herdr Outer Intercept ^grp-title-grp-outer

Stage B: Neovim Inner Navigation & Edge Delegation ^grp-title-grp-inner

사용자 키 입력
Ctrl+h / j / k / l ^n-input-text

Herdr TUI
keys.command 인터셉트 ^n-herdr-intercept-text

포커스 pane에
Neovim 활성? ^n-check-nvim-text

Herdr pane.focus_direction
인접 Pane 포커스 이동 ^n-herdr-focus-text

Herdr pane.send_keys
Neovim PTY로 키 포워딩 ^n-send-keys-text

Neovim navigator.lua
wincmd h/j/k/l 실행 ^n-nvim-wincmd-text

Split 외곽 경계
(창 ID 불변)? ^n-check-edge-text

Neovim 내부 Split
이동 완료 ^n-nvim-done-text

Zoom / Floating
이탈 허용? ^n-check-policy-text

이동 차단
(현재 창 유지) ^n-blocked-text

Neovim → Herdr IPC
save_on_switch 후
pane.focus_direction ^n-nvim-to-herdr-text

direct key ^edge-0-n-input-to-n-herdr-intercept-label

route ^edge-1-n-herdr-intercept-to-n-check-nvim-label

No (shell/agent) ^edge-2-n-check-nvim-to-n-herdr-focus-label

Yes (nvim) ^edge-3-n-check-nvim-to-n-send-keys-label

PTY bytes ^edge-4-n-send-keys-to-n-nvim-wincmd-label

compare win_id ^edge-5-n-nvim-wincmd-to-n-check-edge-label

No (moved) ^edge-6-n-check-edge-to-n-nvim-done-label

Yes (at edge) ^edge-7-n-check-edge-to-n-check-policy-label

No ^edge-8-n-check-policy-to-n-blocked-label

Yes ^edge-9-n-check-policy-to-n-nvim-to-herdr-label

## Element Links
^n-herdr-intercept: [[herdr]]
^n-check-nvim: [[nvim-detection-strategies]]
^n-herdr-focus: [[herdr-ipc-and-routing]]
^n-send-keys: [[herdr-ipc-and-routing]]
^n-nvim-wincmd: [[neovim-lua-plugin-architecture]]
^n-check-edge: [[edge-and-zoom-semantics]]
^n-nvim-done: [[neovim]]
^n-check-policy: [[edge-and-zoom-semantics]]
^n-blocked: [[edge-and-zoom-semantics]]
^n-nvim-to-herdr: [[herdr-ipc-and-routing]]

%%
## Drawing
```json
{
  "type": "excalidraw",
  "version": 2,
  "source": "https://excalidraw.com",
  "elements": [
    {
      "id": "grp-grp-outer",
      "type": "rectangle",
      "x": 56.0,
      "y": 36.0,
      "width": 594.5,
      "height": 676.4,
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
      "seed": 1137908852,
      "version": 1,
      "versionNonce": 1137908853,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false
    },
    {
      "id": "grp-title-grp-outer",
      "type": "text",
      "x": 68.0,
      "y": 46.0,
      "width": 243.6,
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
      "seed": 479123885,
      "version": 1,
      "versionNonce": 479123886,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Stage A: Herdr Outer Intercept",
      "originalText": "Stage A: Herdr Outer Intercept",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "left",
      "verticalAlign": "top",
      "containerId": null,
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "grp-grp-inner",
      "type": "rectangle",
      "x": 98.9,
      "y": 754.4,
      "width": 508.7,
      "height": 714.8,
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
      "seed": 1513758700,
      "version": 1,
      "versionNonce": 1513758701,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false
    },
    {
      "id": "grp-title-grp-inner",
      "type": "text",
      "x": 110.9,
      "y": 764.4,
      "width": 406.0,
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
      "seed": 90692149,
      "version": 1,
      "versionNonce": 90692150,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Stage B: Neovim Inner Navigation & Edge Delegation",
      "originalText": "Stage B: Neovim Inner Navigation & Edge Delegation",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "left",
      "verticalAlign": "top",
      "containerId": null,
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-input",
      "type": "rectangle",
      "x": 255.8,
      "y": 80.0,
      "width": 195.0,
      "height": 64.0,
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
      "seed": 1675443173,
      "version": 1,
      "versionNonce": 1675443174,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-input-text",
          "type": "text"
        },
        {
          "id": "edge-0-n-input-to-n-herdr-intercept",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": null,
      "locked": false
    },
    {
      "id": "n-input-text",
      "type": "text",
      "x": 269.8,
      "y": 92.0,
      "width": 167.0,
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
      "seed": 1874885761,
      "version": 1,
      "versionNonce": 1874885762,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "사용자 키 입력\nCtrl+h / j / k / l",
      "originalText": "사용자 키 입력\nCtrl+h / j / k / l",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-input",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-herdr-intercept",
      "type": "rectangle",
      "x": 244.6,
      "y": 254.0,
      "width": 217.3,
      "height": 64.0,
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
      "seed": 1693856567,
      "version": 1,
      "versionNonce": 1693856568,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-herdr-intercept-text",
          "type": "text"
        },
        {
          "id": "edge-0-n-input-to-n-herdr-intercept",
          "type": "arrow"
        },
        {
          "id": "edge-1-n-herdr-intercept-to-n-check-nvim",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[herdr]]",
      "locked": false
    },
    {
      "id": "n-herdr-intercept-text",
      "type": "text",
      "x": 258.6,
      "y": 266.0,
      "width": 189.3,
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
      "seed": 429645788,
      "version": 1,
      "versionNonce": 429645789,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Herdr TUI\nkeys.command 인터셉트",
      "originalText": "Herdr TUI\nkeys.command 인터셉트",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-herdr-intercept",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-check-nvim",
      "type": "diamond",
      "x": 245.2,
      "y": 428.0,
      "width": 216.0,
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
      "seed": 1599836725,
      "version": 1,
      "versionNonce": 1599836726,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-check-nvim-text",
          "type": "text"
        },
        {
          "id": "edge-1-n-herdr-intercept-to-n-check-nvim",
          "type": "arrow"
        },
        {
          "id": "edge-2-n-check-nvim-to-n-herdr-focus",
          "type": "arrow"
        },
        {
          "id": "edge-3-n-check-nvim-to-n-send-keys",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[nvim-detection-strategies]]",
      "locked": false
    },
    {
      "id": "n-check-nvim-text",
      "type": "text",
      "x": 295.7,
      "y": 451.2,
      "width": 115.1,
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
      "seed": 2074006481,
      "version": 1,
      "versionNonce": 2074006482,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "포커스 pane에\nNeovim 활성?",
      "originalText": "포커스 pane에\nNeovim 활성?",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-check-nvim",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-herdr-focus",
      "type": "rectangle",
      "x": 80.0,
      "y": 624.4,
      "width": 269.3,
      "height": 64.0,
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
      "seed": 1324735808,
      "version": 1,
      "versionNonce": 1324735809,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-herdr-focus-text",
          "type": "text"
        },
        {
          "id": "edge-2-n-check-nvim-to-n-herdr-focus",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[herdr-ipc-and-routing]]",
      "locked": false
    },
    {
      "id": "n-herdr-focus-text",
      "type": "text",
      "x": 94.0,
      "y": 636.4,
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
      "seed": 1325857233,
      "version": 1,
      "versionNonce": 1325857234,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Herdr pane.focus_direction\n인접 Pane 포커스 이동",
      "originalText": "Herdr pane.focus_direction\n인접 Pane 포커스 이동",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-herdr-focus",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-send-keys",
      "type": "rectangle",
      "x": 401.3,
      "y": 624.4,
      "width": 225.2,
      "height": 64.0,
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
      "seed": 1725226957,
      "version": 1,
      "versionNonce": 1725226958,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-send-keys-text",
          "type": "text"
        },
        {
          "id": "edge-3-n-check-nvim-to-n-send-keys",
          "type": "arrow"
        },
        {
          "id": "edge-4-n-send-keys-to-n-nvim-wincmd",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[herdr-ipc-and-routing]]",
      "locked": false
    },
    {
      "id": "n-send-keys-text",
      "type": "text",
      "x": 415.3,
      "y": 636.4,
      "width": 197.2,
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
      "seed": 239704492,
      "version": 1,
      "versionNonce": 239704493,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Herdr pane.send_keys\nNeovim PTY로 키 포워딩",
      "originalText": "Herdr pane.send_keys\nNeovim PTY로 키 포워딩",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-send-keys",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-nvim-wincmd",
      "type": "rectangle",
      "x": 246.4,
      "y": 798.4,
      "width": 213.6,
      "height": 64.0,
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
      "seed": 414168566,
      "version": 1,
      "versionNonce": 414168567,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-nvim-wincmd-text",
          "type": "text"
        },
        {
          "id": "edge-4-n-send-keys-to-n-nvim-wincmd",
          "type": "arrow"
        },
        {
          "id": "edge-5-n-nvim-wincmd-to-n-check-edge",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[neovim-lua-plugin-architecture]]",
      "locked": false
    },
    {
      "id": "n-nvim-wincmd-text",
      "type": "text",
      "x": 260.4,
      "y": 810.4,
      "width": 185.6,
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
      "seed": 536578035,
      "version": 1,
      "versionNonce": 536578036,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Neovim navigator.lua\nwincmd h/j/k/l 실행",
      "originalText": "Neovim navigator.lua\nwincmd h/j/k/l 실행",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-nvim-wincmd",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-check-edge",
      "type": "diamond",
      "x": 244.2,
      "y": 972.4,
      "width": 218.2,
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
      "seed": 127977368,
      "version": 1,
      "versionNonce": 127977369,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-check-edge-text",
          "type": "text"
        },
        {
          "id": "edge-5-n-nvim-wincmd-to-n-check-edge",
          "type": "arrow"
        },
        {
          "id": "edge-6-n-check-edge-to-n-nvim-done",
          "type": "arrow"
        },
        {
          "id": "edge-7-n-check-edge-to-n-check-policy",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[edge-and-zoom-semantics]]",
      "locked": false
    },
    {
      "id": "n-check-edge-text",
      "type": "text",
      "x": 286.4,
      "y": 995.6,
      "width": 133.6,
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
      "seed": 2067366508,
      "version": 1,
      "versionNonce": 2067366509,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Split 외곽 경계\n(창 ID 불변)?",
      "originalText": "Split 외곽 경계\n(창 ID 불변)?",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-check-edge",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-nvim-done",
      "type": "rectangle",
      "x": 122.9,
      "y": 1180.0,
      "width": 183.0,
      "height": 64.0,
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
      "seed": 258246436,
      "version": 1,
      "versionNonce": 258246437,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-nvim-done-text",
          "type": "text"
        },
        {
          "id": "edge-6-n-check-edge-to-n-nvim-done",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[neovim]]",
      "locked": false
    },
    {
      "id": "n-nvim-done-text",
      "type": "text",
      "x": 136.9,
      "y": 1192.0,
      "width": 155.0,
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
      "seed": 1620465758,
      "version": 1,
      "versionNonce": 1620465759,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Neovim 내부 Split\n이동 완료",
      "originalText": "Neovim 내부 Split\n이동 완료",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-nvim-done",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-check-policy",
      "type": "diamond",
      "x": 357.9,
      "y": 1168.8,
      "width": 225.7,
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
      "seed": 1728082738,
      "version": 1,
      "versionNonce": 1728082739,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-check-policy-text",
          "type": "text"
        },
        {
          "id": "edge-7-n-check-edge-to-n-check-policy",
          "type": "arrow"
        },
        {
          "id": "edge-8-n-check-policy-to-n-blocked",
          "type": "arrow"
        },
        {
          "id": "edge-9-n-check-policy-to-n-nvim-to-herdr",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[edge-and-zoom-semantics]]",
      "locked": false
    },
    {
      "id": "n-check-policy-text",
      "type": "text",
      "x": 401.1,
      "y": 1192.0,
      "width": 139.2,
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
      "seed": 289971997,
      "version": 1,
      "versionNonce": 289971998,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Zoom / Floating\n이탈 허용?",
      "originalText": "Zoom / Floating\n이탈 허용?",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-check-policy",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-blocked",
      "type": "rectangle",
      "x": 140.4,
      "y": 1373.2,
      "width": 160.0,
      "height": 64.0,
      "angle": 0,
      "strokeColor": "#c92a2a",
      "backgroundColor": "#ffe3e3",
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
      "seed": 1474432482,
      "version": 1,
      "versionNonce": 1474432483,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-blocked-text",
          "type": "text"
        },
        {
          "id": "edge-8-n-check-policy-to-n-blocked",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[edge-and-zoom-semantics]]",
      "locked": false
    },
    {
      "id": "n-blocked-text",
      "type": "text",
      "x": 158.9,
      "y": 1385.2,
      "width": 123.0,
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
      "seed": 1576967581,
      "version": 1,
      "versionNonce": 1576967582,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "이동 차단\n(현재 창 유지)",
      "originalText": "이동 차단\n(현재 창 유지)",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-blocked",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "n-nvim-to-herdr",
      "type": "rectangle",
      "x": 352.4,
      "y": 1365.2,
      "width": 213.6,
      "height": 80.0,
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
      "seed": 1658808896,
      "version": 1,
      "versionNonce": 1658808897,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "n-nvim-to-herdr-text",
          "type": "text"
        },
        {
          "id": "edge-9-n-check-policy-to-n-nvim-to-herdr",
          "type": "arrow"
        }
      ],
      "updated": 1,
      "link": "[[herdr-ipc-and-routing]]",
      "locked": false
    },
    {
      "id": "n-nvim-to-herdr-text",
      "type": "text",
      "x": 366.4,
      "y": 1375.2,
      "width": 185.6,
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
      "seed": 2026618657,
      "version": 1,
      "versionNonce": 2026618658,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Neovim → Herdr IPC\nsave_on_switch 후\npane.focus_direction",
      "originalText": "Neovim → Herdr IPC\nsave_on_switch 후\npane.focus_direction",
      "fontSize": 16,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "n-nvim-to-herdr",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-0-n-input-to-n-herdr-intercept",
      "type": "arrow",
      "x": 353.2,
      "y": 144.0,
      "width": 0.0,
      "height": 110.0,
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
      "seed": 455921442,
      "version": 1,
      "versionNonce": 455921443,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-0-n-input-to-n-herdr-intercept-label",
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
          0.0,
          110.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-input",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-herdr-intercept",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-0-n-input-to-n-herdr-intercept-label",
      "type": "text",
      "x": 312.6,
      "y": 190.2,
      "width": 81.2,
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
      "seed": 2120416945,
      "version": 1,
      "versionNonce": 2120416946,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "direct key",
      "originalText": "direct key",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-0-n-input-to-n-herdr-intercept",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-1-n-herdr-intercept-to-n-check-nvim",
      "type": "arrow",
      "x": 353.2,
      "y": 318.0,
      "width": 0.0,
      "height": 110.0,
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
      "seed": 451021828,
      "version": 1,
      "versionNonce": 451021829,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-1-n-herdr-intercept-to-n-check-nvim-label",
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
          0.0,
          110.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-herdr-intercept",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-check-nvim",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-1-n-herdr-intercept-to-n-check-nvim-label",
      "type": "text",
      "x": 332.9,
      "y": 364.2,
      "width": 40.6,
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
      "seed": 1825972229,
      "version": 1,
      "versionNonce": 1825972230,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "route",
      "originalText": "route",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-1-n-herdr-intercept-to-n-check-nvim",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-2-n-check-nvim-to-n-herdr-focus",
      "type": "arrow",
      "x": 353.2,
      "y": 514.4,
      "width": 138.6,
      "height": 110.0,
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
      "seed": 1609707567,
      "version": 1,
      "versionNonce": 1609707568,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-2-n-check-nvim-to-n-herdr-focus-label",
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
          -138.6,
          110.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-check-nvim",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-herdr-focus",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-2-n-check-nvim-to-n-herdr-focus-label",
      "type": "text",
      "x": 219.0,
      "y": 560.6,
      "width": 129.9,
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
      "seed": 360545248,
      "version": 1,
      "versionNonce": 360545249,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "No (shell/agent)",
      "originalText": "No (shell/agent)",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-2-n-check-nvim-to-n-herdr-focus",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-3-n-check-nvim-to-n-send-keys",
      "type": "arrow",
      "x": 353.2,
      "y": 514.4,
      "width": 160.6,
      "height": 110.0,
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
      "seed": 1428931246,
      "version": 1,
      "versionNonce": 1428931247,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-3-n-check-nvim-to-n-send-keys-label",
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
          160.6,
          110.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-check-nvim",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-send-keys",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-3-n-check-nvim-to-n-send-keys-label",
      "type": "text",
      "x": 392.9,
      "y": 560.6,
      "width": 81.2,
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
      "seed": 1768320338,
      "version": 1,
      "versionNonce": 1768320339,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Yes (nvim)",
      "originalText": "Yes (nvim)",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-3-n-check-nvim-to-n-send-keys",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-4-n-send-keys-to-n-nvim-wincmd",
      "type": "arrow",
      "x": 513.9,
      "y": 688.4,
      "width": 160.6,
      "height": 110.0,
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
      "seed": 917506697,
      "version": 1,
      "versionNonce": 917506698,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-4-n-send-keys-to-n-nvim-wincmd-label",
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
          -160.6,
          110.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-send-keys",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-nvim-wincmd",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-4-n-send-keys-to-n-nvim-wincmd-label",
      "type": "text",
      "x": 397.0,
      "y": 734.6,
      "width": 73.1,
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
      "seed": 646402707,
      "version": 1,
      "versionNonce": 646402708,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "PTY bytes",
      "originalText": "PTY bytes",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-4-n-send-keys-to-n-nvim-wincmd",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-5-n-nvim-wincmd-to-n-check-edge",
      "type": "arrow",
      "x": 353.2,
      "y": 862.4,
      "width": 0.0,
      "height": 110.0,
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
      "seed": 1616478472,
      "version": 1,
      "versionNonce": 1616478473,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-5-n-nvim-wincmd-to-n-check-edge-label",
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
          0.0,
          110.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-nvim-wincmd",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-check-edge",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-5-n-nvim-wincmd-to-n-check-edge-label",
      "type": "text",
      "x": 296.4,
      "y": 908.6,
      "width": 113.7,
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
      "seed": 757346861,
      "version": 1,
      "versionNonce": 757346862,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "compare win_id",
      "originalText": "compare win_id",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-5-n-nvim-wincmd-to-n-check-edge",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-6-n-check-edge-to-n-nvim-done",
      "type": "arrow",
      "x": 353.2,
      "y": 1058.8,
      "width": 138.8,
      "height": 121.2,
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
      "seed": 994437850,
      "version": 1,
      "versionNonce": 994437851,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-6-n-check-edge-to-n-nvim-done-label",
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
          -138.8,
          121.2
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-check-edge",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-nvim-done",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-6-n-check-edge-to-n-nvim-done-label",
      "type": "text",
      "x": 243.3,
      "y": 1110.6,
      "width": 81.2,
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
      "seed": 299114586,
      "version": 1,
      "versionNonce": 299114587,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "No (moved)",
      "originalText": "No (moved)",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-6-n-check-edge-to-n-nvim-done",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-7-n-check-edge-to-n-check-policy",
      "type": "arrow",
      "x": 353.2,
      "y": 1058.8,
      "width": 117.5,
      "height": 110.0,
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
      "seed": 850625950,
      "version": 1,
      "versionNonce": 850625951,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-7-n-check-edge-to-n-check-policy-label",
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
          117.5,
          110.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-check-edge",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-check-policy",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-7-n-check-edge-to-n-check-policy-label",
      "type": "text",
      "x": 359.2,
      "y": 1105.0,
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
      "seed": 849607244,
      "version": 1,
      "versionNonce": 849607245,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Yes (at edge)",
      "originalText": "Yes (at edge)",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-7-n-check-edge-to-n-check-policy",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-8-n-check-policy-to-n-blocked",
      "type": "arrow",
      "x": 470.8,
      "y": 1255.2,
      "width": 250.3,
      "height": 118.0,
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
      "seed": 112816095,
      "version": 1,
      "versionNonce": 112816096,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-8-n-check-policy-to-n-blocked-label",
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
          -250.3,
          118.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-check-policy",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-blocked",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-8-n-check-policy-to-n-blocked-label",
      "type": "text",
      "x": 325.6,
      "y": 1305.5,
      "width": 40.0,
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
      "seed": 366276832,
      "version": 1,
      "versionNonce": 366276833,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "No",
      "originalText": "No",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-8-n-check-policy-to-n-blocked",
      "lineHeight": 1.25,
      "autoResize": true
    },
    {
      "id": "edge-9-n-check-policy-to-n-nvim-to-herdr",
      "type": "arrow",
      "x": 470.8,
      "y": 1255.2,
      "width": 11.5,
      "height": 110.0,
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
      "seed": 1257054343,
      "version": 1,
      "versionNonce": 1257054344,
      "isDeleted": false,
      "boundElements": [
        {
          "id": "edge-9-n-check-policy-to-n-nvim-to-herdr-label",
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
          -11.5,
          110.0
        ]
      ],
      "lastCommittedPoint": null,
      "startBinding": {
        "elementId": "n-check-policy",
        "focus": 0,
        "gap": 4
      },
      "endBinding": {
        "elementId": "n-nvim-to-herdr",
        "focus": 0,
        "gap": 4
      },
      "startArrowhead": null,
      "endArrowhead": "arrow",
      "elbowed": false
    },
    {
      "id": "edge-9-n-check-policy-to-n-nvim-to-herdr-label",
      "type": "text",
      "x": 445.0,
      "y": 1301.5,
      "width": 40.0,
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
      "seed": 306534797,
      "version": 1,
      "versionNonce": 306534798,
      "isDeleted": false,
      "boundElements": null,
      "updated": 1,
      "link": null,
      "locked": false,
      "text": "Yes",
      "originalText": "Yes",
      "fontSize": 14,
      "fontFamily": 1,
      "textAlign": "center",
      "verticalAlign": "middle",
      "containerId": "edge-9-n-check-policy-to-n-nvim-to-herdr",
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
