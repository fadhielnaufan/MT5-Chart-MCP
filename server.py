r"""
MT5 Chart MCP Server
Connects AI assistants (Antigravity / Claude / etc.) to MetaTrader 5 Desktop
via MT5ChartBridge.mq5 using MT5's shared Common\Files directory.
"""

from __future__ import annotations

import json
import os
import threading
import time
from pathlib import Path
from typing import Any

try:
    from mcp.server.mcpserver import MCPServer as _MCPServer
except ImportError:
    from mcp.server.fastmcp import FastMCP as _MCPServer  # type: ignore

mcp = _MCPServer("mt5-chart")

_LOCK = threading.Lock()


def _common_files_dir() -> Path:
    custom = os.environ.get("MT5_COMMON_FILES_DIR")
    if custom:
        p = Path(custom)
    else:
        appdata = os.environ.get("APPDATA", "")
        p = Path(appdata) / "MetaQuotes" / "Terminal" / "Common" / "Files"
    p.mkdir(parents=True, exist_ok=True)
    return p


def _sanitize(text: str) -> str:
    return str(text).replace("|", "/").replace("\r", " ").replace("\n", " ").strip()


def _send_command(command_line: str, timeout_sec: float = 5.0) -> dict[str, Any]:
    with _LOCK:
        base = _common_files_dir()
        cmd_file = base / "MT5ChartMCP_cmd.txt"
        resp_file = base / "MT5ChartMCP_resp.json"

        # Clear stale response
        if resp_file.exists():
            try:
                resp_file.unlink()
            except OSError:
                pass

        # Write command file
        cmd_file.write_text(command_line + "\n", encoding="utf-8")

        # Wait for MT5ChartBridge.mq5 to execute and write response
        deadline = time.monotonic() + timeout_sec
        while time.monotonic() < deadline:
            if resp_file.exists():
                time.sleep(0.05)  # allow MT5 to finish closing file handle
                try:
                    raw = resp_file.read_text(encoding="utf-8", errors="replace").strip()
                    resp_file.unlink(missing_ok=True)
                    if raw:
                        return json.loads(raw)
                except (OSError, json.JSONDecodeError):
                    time.sleep(0.05)
                    continue
            time.sleep(0.05)

        return {
            "ok": False,
            "error": (
                "Timeout menunggu respons dari MT5ChartBridge.mq5. "
                "Pastikan MT5 Desktop terbuka dan EA MT5ChartBridge sudah dipasang di salah satu chart."
            ),
            "common_files_dir": str(base),
        }


@mcp.tool()
def mt5_account_info() -> dict[str, Any]:
    """Get MT5 account summary and verify that MT5ChartBridge.mq5 is connected."""
    return _send_command("ACCOUNT")


@mcp.tool()
def mt5_get_candles(symbol: str = "XAUUSD", timeframe: str = "H1", count: int = 120) -> dict[str, Any]:
    """Fetch live OHLCV candle data from MT5 Desktop for technical analysis.

    Args:
        symbol: Trading symbol (e.g. 'XAUUSD', 'EURUSD', or 'CURRENT'). Broker suffixes like XAUUSDm are auto-resolved.
        timeframe: One of M1, M5, M15, M30, H1, H4, D1, W1, MN1.
        count: Number of recent candles to fetch (10-500).
    """
    count = max(10, min(500, int(count)))
    return _send_command(f"CANDLES|{_sanitize(symbol)}|{_sanitize(timeframe).upper()}|{count}", timeout_sec=8.0)


@mcp.tool()
def mt5_draw_hline(
    symbol: str,
    name: str,
    price: float,
    label: str = "",
    color: str = "#8C6D6D",
    width: int = 1,
    style: int = 1,
) -> dict[str, Any]:
    """Draw a horizontal Support/Resistance line on the MT5 chart.

    Args:
        symbol: Trading symbol (e.g. 'XAUUSD').
        name: Unique short ID for the object (e.g. 'RES_1', 'SUP_1'). Prefix 'AI_' is added automatically.
        price: Exact price level.
        label: Text label displayed on the line (e.g. 'Resistance H1').
        color: Hex RGB color string (e.g. '#FF4444' for resistance, '#2ECC71' for support).
        width: Line thickness (1-5).
        style: MQL5 line style (0=solid, 1=dash, 2=dot).
    """
    lbl = label or name
    return _send_command(
        f"HLINE|{_sanitize(symbol)}|{_sanitize(name)}|{price}|{_sanitize(lbl)}|{_sanitize(color)}|{int(width)}|{int(style)}"
    )


@mcp.tool()
def mt5_draw_zone(
    symbol: str,
    name: str,
    start_time: int,
    price1: float,
    end_time: int,
    price2: float,
    label: str = "",
    color: str = "#2A473E",
    fill: bool = True,
) -> dict[str, Any]:
    """Draw a Supply/Demand, Order Block, or FVG rectangle zone on the MT5 chart.

    Args:
        symbol: Trading symbol (e.g. 'XAUUSD').
        name: Unique short ID (e.g. 'DEMAND_1', 'SUPPLY_1').
        start_time: Start candle UNIX timestamp (from mt5_get_candles 't' field).
        price1: Upper or lower price bound of the zone.
        end_time: End UNIX timestamp (pass 0 to automatically extend into the future).
        price2: Opposite price bound of the zone.
        label: Text label shown on the zone (e.g. 'Demand H1').
        color: Hex RGB color (e.g. '#2ECC71' for Demand, '#E74C3C' for Supply, '#3498DB' for FVG).
        fill: True for filled rectangle, False for outline only.
    """
    lbl = label or name
    return _send_command(
        f"ZONE|{_sanitize(symbol)}|{_sanitize(name)}|{int(start_time)}|{price1}|{int(end_time)}|{price2}|{_sanitize(lbl)}|{_sanitize(color)}|{1 if fill else 0}"
    )


@mcp.tool()
def mt5_draw_trendline(
    symbol: str,
    name: str,
    time1: int,
    price1: float,
    time2: int,
    price2: float,
    label: str = "",
    color: str = "#8C8573",
    width: int = 1,
    ray_right: bool = True,
) -> dict[str, Any]:
    """Draw a trendline connecting two swing points on the MT5 chart.

    Args:
        symbol: Trading symbol (e.g. 'XAUUSD').
        name: Unique short ID (e.g. 'TL_UP_1').
        time1: First swing UNIX timestamp.
        price1: First swing price.
        time2: Second swing UNIX timestamp.
        price2: Second swing price.
        label: Tooltip/label text.
        color: Hex RGB color (default '#F1C40F').
        width: Line thickness (1-5).
        ray_right: Extend line infinitely to the right.
    """
    lbl = label or name
    return _send_command(
        f"TREND|{_sanitize(symbol)}|{_sanitize(name)}|{int(time1)}|{price1}|{int(time2)}|{price2}|{_sanitize(lbl)}|{_sanitize(color)}|{int(width)}|{1 if ray_right else 0}"
    )


@mcp.tool()
def mt5_clear_drawings(symbol: str = "ALL") -> dict[str, Any]:
    """Remove all AI-created drawings (prefix 'AI_') from a symbol chart or ALL open charts."""
    return _send_command(f"CLEAR|{_sanitize(symbol)}")


@mcp.tool()
def mt5_send_push(message: str) -> dict[str, Any]:
    """Send a Push Notification summary to MT5 iOS via MT5 Desktop."""
    return _send_command(f"PUSH|{_sanitize(message)}")


if __name__ == "__main__":
    mcp.run()
