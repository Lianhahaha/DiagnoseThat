# ADR-013: Remove AI Integration (DiagnoseThatMCP)

**Status:** **Accepted** (2026-10-13)

**Date:** 2026-10-13

**Supersedes:** [ADR-010](ADR-010-mcp-first-class-product.md) — DiagnoseThatMCP as a first-class product component

---

## Context

DiagnoseThat has two AI features:

| Feature | What it does | Runtime |
|---------|--------------|---------|
| **Assistant** | In-app chat with a local model (Ollama / LM Studio), localhost only | Dart, inside `DiagnoseThat.exe` |
| **AI Integration (DiagnoseThatMCP)** | MCP server so external clients (Claude Desktop, Cursor, VS Code, Windsurf, Cline) can query DiagnoseThat diagnostics | Node.js, shipped as a private runtime |

DiagnoseThatMCP accounted for about **100 MB** of the ~150 MB install (Node runtime 68 MB, server and dependencies 34 MB) and for a large share of packaging, CI and support work: a second IPC client, a status daemon, client registration in third-party config files, and recurring bugs (pipe-slot leaks, daemon lifecycle, path quoting).

The product owner decided that the local Assistant is the AI story for DiagnoseThat, and that the MCP bridge does not justify its size and maintenance cost.

## Decision

1. Remove DiagnoseThatMCP from the product: no Node runtime, no MCP server, no Settings → AI Integration, no Diagnose → MCP.
2. Remove `apps/diagnosethat_mcp`, the `DiagnoseThatMCP.exe` launcher, its packaging and verification scripts, and the CI job. The code remains in git history (tag `v1.2.0`).
3. Keep the **Assistant** unchanged. Its status tool is renamed `mcp_self` → `diagnosethat_status`.
4. Migrate existing installs cleanly:
   - **Setup (classic):** closes running DiagnoseThatMCP processes (Restart Manager via `RegisterExtraCloseApplicationsResource`) and deletes `DiagnoseThatMCP.exe`, `DiagnoseThatMCP.cmd`, `runtime\` and `mcp\`.
   - **App, first launch (classic and Store):** `LegacyMcpCleanup` removes the `diagnosethat` server entries DiagnoseThat added to AI client configs — only entries recorded as `registeredByPulse` in `%LOCALAPPDATA%\diagnosethat\mcp\client-registrations.json`, after backing up each file — then deletes `%LOCALAPPDATA%\diagnosethat\mcp` and `logs\pulsemcp`.
   - **Store build:** strips any stale DiagnoseThatMCP files from the MSIX staging folder.

## Consequences

**Positive**

- Install size drops by ~100 MB (classic) and the Store package shrinks accordingly.
- One IPC client (the app) instead of three kinds; fewer moving parts in packaging and CI.
- No third-party config files are written by DiagnoseThat any more.

**Negative**

- Users of Claude Desktop, Cursor, VS Code, Windsurf or Cline lose the DiagnoseThat tools in those apps. The local Assistant remains.
- Reports first-class work (R4) can no longer reuse the DiagnoseThatMCP TypeScript report writers; Reports stay on the Dart generators.

**Neutral**

- If an external integration is wanted again, a future ADR should prefer an approach without a bundled runtime (for example a small native MCP server) over reintroducing Node.js.

## Related

- [ADR-010](ADR-010-mcp-first-class-product.md) (superseded)
- [33 — MCP bridge](../33-mcp-bridge.md) (historical)
- `apps/diagnosethat_app/lib/application/legacy_mcp_cleanup.dart`
