# mt5-chart-mcp

**AI Technical Analysis & Auto-Draw MCP Server for MetaTrader 5 Desktop.**

Menghubungkan AI Assistant (Antigravity, Claude Desktop, Cursor, dll.) langsung ke **MetaTrader 5 Desktop** agar AI bisa:
- Membaca data candle live (`OHLCV`) dari pair & timeframe apa saja (otomatis mendeteksi suffix broker seperti `XAUUSDm`, `XAUUSDc`, dll.).
- Menggambar langsung ke chart MT5: **Support / Resistance (`HLINE`)**, **Supply / Demand / Order Block / FVG (`RECTANGLE`)**, dan **Trendline (`TREND`)**.
- Menggambar serentak ke **semua tab chart** dengan simbol yang sama (misal `XAUUSD` H4 & M15 sekaligus).
- Memakai palet warna kalem/muted + teks label kontras lembut agar nyaman di mata.
- Menghapus semua gambar buatan AI (`AI_*`) tanpa mengganggu garis manual kamu.
- Mengirim ringkasan level analisa ke **MT5 iOS / Android** lewat Push Notification.
- **Tetap berjalan meskipun server broker menonaktifkan Auto Trading** (100% lokal, hanya membaca candle & menggambar objek chart).

---

## Struktur Project

```text
MT5ChartMCP/
├── MT5ChartBridge.mq5   # Bridge EA untuk MT5 Desktop (polling 250ms via Common\Files)
├── server.py            # Python MCP Server (kompatibel mcp 1.x & 2.x)
├── requirements.txt     # Dependency Python
├── .gitignore
└── README.md
```

---

## Prasyarat
- Windows dengan **MetaTrader 5 Desktop** ter-install.
- **Python 3.10+** (`python --version`).

---

## Cara Instalasi & Penggunaan

### 1. Install Dependency Python
Buka PowerShell / Terminal di folder project ini, lalu jalankan:
```powershell
pip install -r requirements.txt
```

### 2. Pasang `MT5ChartBridge.mq5` di MT5 Desktop
1. Buka **MetaTrader 5 Desktop**.
2. Klik **File -> Open Data Folder** -> masuk ke `MQL5 -> Experts`.
3. Copy file `MT5ChartBridge.mq5` ke dalam folder `MQL5\Experts\`.
4. Tekan **`F4`** untuk membuka **MetaEditor** -> buka `MT5ChartBridge.mq5` -> tekan **`F7` (Compile)** hingga `0 errors`.
5. Kembali ke MT5 Desktop -> drag **`MT5ChartBridge`** dari Navigator ke **1 chart** mana saja (cukup 1 chart, otomatis bisa membaca & menggambar ke semua chart pair lain).
6. Pastikan di tab **Experts** muncul pesan:
   ```text
   [MT5ChartBridge] Siap! Mendengarkan perintah AI di Common\Files\MT5ChartMCP_cmd.txt
   ```

### 3. Daftarkan MCP Server di AI Client (Antigravity / Claude Desktop / Cursor)
Tambahkan konfigurasi berikut ke file `mcp_config.json` (sesuaikan path folder `server.py` jika dipindahkan):

```json
{
  "mcpServers": {
    "mt5-chart": {
      "command": "python",
      "args": [
        "c:/Users/nosine/Documents/ipafile/MT5ChartMCP/server.py"
      ]
    }
  }
}
```
*(Opsional: jika ingin mengubah lokasi folder `Common\Files` MT5 secara manual, tambahkan `"env": { "MT5_COMMON_FILES_DIR": "C:/path/to/Common/Files" }`.)*

Reload / restart MCP server di AI client kamu.

---

## Daftar MCP Tools

| Tool | Fungsi |
| :--- | :--- |
| `mt5_account_info` | Cek koneksi bridge & info akun (server, currency, balance, equity) |
| `mt5_get_candles` | Tarik data candle live (`symbol`, `timeframe`: `M1`–`MN1`, `count`: `10`–`500`) |
| `mt5_draw_hline` | Gambar garis horizontal Support / Resistance / Liquidity / CHoCH |
| `mt5_draw_zone` | Gambar kotak zona Supply / Demand / Order Block / FVG (`end_time=0` otomatis memanjang ke kanan) |
| `mt5_draw_trendline` | Gambar trendline antar swing point |
| `mt5_clear_drawings` | Hapus semua objek gambar buatan AI (`AI_*`) pada pair tertentu atau `"ALL"` |
| `mt5_send_push` | Kirim ringkasan analisa lewat Push Notification ke MT5 iOS/Android |

---

## Contoh Prompt
- *"Analisa XAUUSD H4 dan M15 pakai metode Supply & Demand + SMC, lalu gambarkan zona penting di chart."*
- *"Update analisa XAUUSD, hapus zona yang sudah tidak dipakai dan carikan setup baru."*
- *"Analisa EURUSD H1, gambarin trendline & area FVG, pakai warna yang kalem."*
- *"Kirim ringkasan level entry & SL/TP XAUUSD ini ke HP aku lewat Push Notif MT5."*
- *"Hapus semua gambar AI di XAUUSD."*

---

## Troubleshooting
- **Timeout menunggu respons dari `MT5ChartBridge.mq5`**: Pastikan MT5 Desktop sedang terbuka dan EA `MT5ChartBridge` terpasang di minimal 1 chart (cek tab *Experts*).
- **Push Notification tidak masuk ke HP**: Pastikan **MetaQuotes ID** dari MT5 iOS/Android sudah dimasukkan di `MT5 Desktop -> Tools -> Options -> Notifications`.
