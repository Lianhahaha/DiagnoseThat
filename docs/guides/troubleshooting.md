# Troubleshooting

## DiagnoseThat offline

- Start DiagnoseThatService from **Diagnostics → Service**
- Confirm `\\.\pipe\DiagnoseThatService` is not blocked by third-party security tools

## AI clients show a "diagnosethat" server that fails to start

AI Integration (DiagnoseThatMCP) was removed in 1.3. DiagnoseThat removes the entries it
added to Claude Desktop, Cursor, VS Code, Windsurf and Cline configs the first
time 1.3 starts, backing up each file as `*.diagnosethat-backup-*`. If an entry you
added yourself remains, delete the `diagnosethat` server from that client's MCP
settings.
