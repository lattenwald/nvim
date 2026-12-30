---
id: nvi-r2ia
status: closed
deps: []
links: []
created: 2026-12-30T11:35:45Z
type: task
priority: 2
assignee: Alexander Q
tags: [ai]
---
# AI helpers: tabs and switching between running agents

Switch between running AI agents without hide, reopen, pick.

## Design

One agent visible at a time; switching swaps terminals inside the same window, split or zoomed. Nothing kills a running agent.
- Why a swap: showing the new terminal before hiding the old one resized both, so agents redrew their whole screen.
- Position, size and zoom belong to the window, not the agent: they carry over to the next agent, also after hiding or from another tabpage. They are lost if the last used agent exits.
- Crashed agents lose their tab and restart when reopened; a crash while hidden shows a notification.
- Tabs: clickable winbar listing running helpers in :AIHelperManage order, current highlighted.
- <C-,>: next running agent, wrapping.
- <C-.>: always asks. Same list and order as before, cursor on the visible agent; choosing it hides it, choosing another switches. <C-.> inside the menu confirms, so a double press hides.
- Rejected: hiding at once on <C-.> and switching only via tabs/<C-,>.
- Later: messaging between agents, planned in nvi-1kh9.

## Acceptance Criteria

Tabs, <C-,> and <C-.> work as above; hidden agents keep running; split width and zoom survive switching.

