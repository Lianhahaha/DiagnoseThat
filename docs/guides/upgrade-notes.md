# Upgrade notes

## To 1.5.0

- Installer: `DiagnoseThat-Setup-1.5.0-windows-x64.exe`
- Product stamp is **`1.5.0`** (UI, DiagnoseThatService)
- GPU load can read higher than in 1.4: it is now summed per engine like Task Manager
- Only one DiagnoseThat runs per Windows session; starting it again shows the running one

## To 1.4.3

- Installer: `DiagnoseThat-Setup-1.4.3-windows-x64.exe`
- Product stamp is **`1.4.3`** (UI, DiagnoseThatService)
- The uninstaller now closes a running DiagnoseThat from the install folder before removing it

## To 1.4.2

- Installer: `DiagnoseThat-Setup-1.4.2-windows-x64.exe`
- Product stamp is **`1.4.2`** (UI, DiagnoseThatService)
- New log files start with a UTF-8 byte order mark; today's existing file is unchanged

## To 1.4.1

- Installer: `DiagnoseThat-Setup-1.4.1-windows-x64.exe`
- Product stamp is **`1.4.1`** (UI, DiagnoseThatService)
- Assistant ports: defaults 11434 (Ollama) and 1234 (LM Studio); change them in Settings → Privacy → Assistant
- Disk health is refreshed every 5 minutes, so it can take a moment to appear after the service starts

## To 1.4.0

- Installer: `DiagnoseThat-Setup-1.4.0-windows-x64.exe`
- Product stamp is **`1.4.0`** (UI, DiagnoseThatService)
- Exports are written to **Downloads\DiagnoseThat** (earlier ones stay in Documents\DiagnoseThat)
- *Mask personal details in exports* is on by default (Settings → Privacy)
- Notification repeat interval default is 60 minutes; a value you set yourself is kept

## To 1.3.0

- Installer: `DiagnoseThat-Setup-1.3.0-windows-x64.exe`
- Product stamp is **`1.3.0`** (UI, DiagnoseThatService)
- **AI Integration (DiagnoseThatMCP) is removed** ([ADR-013](../architecture/decisions/ADR-013-remove-diagnosethatmcp.md)); the local **Assistant** stays
- Setup closes any running DiagnoseThatMCP and deletes `DiagnoseThatMCP.exe`, `runtime\` and `mcp\` (~100 MB)
- On first launch DiagnoseThat removes the `diagnosethat` entries it had added to AI client configs (backups are kept next to each file)
- Leftovers from earlier installs are cleaned up: `service\DiagnoseThatService.pdb` and `redist\`

## To 1.2.0

- Installer: `DiagnoseThat-Setup-1.2.0-windows-x64.exe`
- Product stamp is **`1.2.0`** (UI, DiagnoseThatService, DiagnoseThatMCP)
- Midnight redesign ([ADR-012](../architecture/decisions/ADR-012-midnight-visual-identity.md)); no settings migration required
- After upgrading from **1.1.0**:
  1. Confirm Diagnose → Service shows **1.2.0**
  2. The accent starts on lime once; pick another under **Settings → Appearance** if you prefer
  3. If you use MCP: **Settings → AI Integration → Unregister → Register**

## To 1.1.0

- Installer: `DiagnoseThat-Setup-1.1.0-windows-x64.exe`
- Product stamp is **`1.1.0`** (UI, DiagnoseThatService, DiagnoseThatMCP)
- After upgrading from **1.0.0**:
  1. Confirm Diagnostics → App / Service show **1.1.0**
  2. Open **Assistant** from the sidebar to select Local AI provider/model if desired
  3. If you use MCP: **Settings → AI Integration → Unregister → Register**

## To 1.0.0 (stable)

- Installer: `DiagnoseThat-Setup-1.0.0-windows-x64.exe`
- Product stamp is **`1.0.0`** (no beta label)
- DiagnoseThatMCP **1.0.0** (bundled private Node — no system Node.js)
- After upgrading from any **0.3.x-beta**:
  1. Confirm DiagnoseThatService is Running (Diagnostics → Service)
  2. **Settings → AI Integration → Unregister → Register** so Cursor / Claude point at the new `DiagnoseThatMCP.exe`
  3. Fully quit and reopen AI clients

## Historical betas

### 0.3.2-beta

- DiagnoseThatMCP `0.7.2`: named-pipe instance limit 32, Claude Store config path, underscore MCP tool wire names

### 0.3.1-beta

- DiagnoseThatMCP private Node runtime — **no system Node.js**. Re-Register after upgrading from **0.3.0-beta**

### 0.3.0-beta

- MCP M2–M7 productization (AI Integration page, policy file, registration)

Full notes: [docs/releases/](../releases/).
