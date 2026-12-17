# mt5-chart-mcp

**AI Technical Analysis & Auto-Draw MCP Server for MetaTrader 5 Desktop.**

Connects AI assistants (Antigravity, Claude Desktop, Cursor, etc.) directly to **MetaTrader 5 Desktop** so the AI can:
- Fetch live `OHLCV` candle data for any symbol and timeframe (automatically resolves broker suffixes like `XAUUSDm`, `XAUUSDc`, etc.).
- Draw directly on MT5 charts: **Support / Resistance (`HLINE`)**, **Supply / Demand / Order Block / FVG (`RECTANGLE`)**, and **Trendlines (`TREND`)**.
- Sync drawings across **all open chart tabs** of the same symbol (e.g., `XAUUSD` H4 and M15 simultaneously).
- Render zones with a calm, muted color palette and soft high-contrast text labels.
- Clear all AI-created drawings (`AI_*`) without touching your manual chart annotations.
- Send concise trade-plan summaries to **MT5 iOS / Android** via native Push Notifications.
- **Works even when the broker server disables Auto Trading** (100% local — reads candles and draws chart objects only, no trade execution).

---

## Project Structure

```text
MT5-Chart-MCP/
├── MT5ChartBridge.mq5   # MT5 Desktop Bridge EA (250ms polling via Common\Files)
├── server.py            # Python MCP Server (compatible with mcp 1.x & 2.x)
├── requirements.txt     # Python dependencies
├── .gitignore
└── README.md
```

---

## Prerequisites
- Windows with **MetaTrader 5 Desktop** installed.
- **Python 3.10+** (`python --version`).

---

## Installation & Setup

### 1. Install Python Dependencies
Run in the project directory:
```powershell
pip install -r requirements.txt
```

### 2. Install `MT5ChartBridge.mq5` in MT5 Desktop
1. Open **MetaTrader 5 Desktop**.
2. Go to **File -> Open Data Folder** -> navigate to `MQL5 -> Experts`.
3. Copy `MT5ChartBridge.mq5` into `MQL5\Experts\`.
4. Press **`F4`** to open **MetaEditor** -> open `MT5ChartBridge.mq5` -> press **`F7` (Compile)** and ensure `0 errors`.
5. Back in MT5 Desktop, drag **`MT5ChartBridge`** from the Navigator onto **any single chart** (one instance is enough to read candles and draw on all open symbol charts).
6. Verify the **Experts** tab logs:
   ```text
   [MT5ChartBridge] Siap! Mendengarkan perintah AI di Common\Files\MT5ChartMCP_cmd.txt
   ```

### 3. Register the MCP Server in Your AI Client
Add the following entry to your MCP configuration (`mcp_config.json`), adjusting the path to `server.py` as needed:

```json
{
  "mcpServers": {
    "mt5-chart": {
      "command": "python",
      "args": [
        "C:/path/to/MT5-Chart-MCP/server.py"
      ]
    }
  }
}
```
*(Optional: set `"env": { "MT5_COMMON_FILES_DIR": "C:/custom/path/to/Common/Files" }` if your MT5 Common Files folder is in a non-standard location.)*

Reload or restart your AI client to activate the `mt5-chart` MCP tools.

---

## Available MCP Tools

| Tool | Description |
| :--- | :--- |
| `mt5_account_info` | Verify bridge connectivity and return account info (server, currency, balance, equity) |
| `mt5_get_candles` | Fetch live OHLCV candles (`symbol`, `timeframe`: `M1`–`MN1`, `count`: `10`–`500`) |
| `mt5_draw_hline` | Draw a horizontal line (Support, Resistance, Liquidity, CHoCH, Equilibrium) |
| `mt5_draw_zone` | Draw a rectangle zone (Supply, Demand, Order Block, FVG; `end_time=0` extends forward) |
| `mt5_draw_trendline` | Draw a trendline between two swing points |
| `mt5_clear_drawings` | Remove all AI-created drawings (`AI_*`) for a specific symbol or `"ALL"` |
| `mt5_send_push` | Send a Push Notification summary (max 255 chars) to MT5 iOS / Android |

---

## Example Prompts
- *"Analyze XAUUSD H4 and M15 using Supply & Demand + SMC, and draw the key zones on my chart."*
- *"Re-analyze XAUUSD, remove invalidated zones, and find fresh setups."*
- *"Analyze EURUSD H1, draw the trendline and unmitigated FVGs using muted colors."*
- *"Send the key entry, SL, and TP levels for XAUUSD to my phone via MT5 Push Notification."*
- *"Clear all AI drawings on XAUUSD."*

---

## Troubleshooting
- **Timeout waiting for `MT5ChartBridge.mq5`**: Make sure MT5 Desktop is running and `MT5ChartBridge` is attached to at least one chart (check the *Experts* tab).
- **Push Notifications not arriving on mobile**: Ensure your **MetaQuotes ID** from MT5 iOS/Android is configured under `MT5 Desktop -> Tools -> Options -> Notifications` and **Enable Push Notifications** is checked.
