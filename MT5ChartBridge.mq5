//+------------------------------------------------------------------+
//|                                               MT5ChartBridge.mq5 |
//|           Local Bridge for AI MCP Server <-> MT5 Desktop Charts  |
//|   Supports: HLINE, ZONE (Rectangle), TREND, CLEAR, CANDLES, INFO |
//|   Works even when broker server disables Auto Trading!           |
//+------------------------------------------------------------------+
#property copyright "MT5ChartMCP"
#property version   "1.00"
#property description "Bridge EA for AI MCP: reads live OHLC candles & draws Support/Resistance, Zones, and Trendlines directly on MT5 charts."

input int    InpPollIntervalMs  = 250;    // Interval cek perintah AI (ms)
input bool   InpAutoOpenChart   = true;   // Buka chart baru otomatis jika pair belum terbuka
input bool   InpVerboseLog      = false;  // Tampilkan log detail di tab Experts

const string CMD_FILE           = "MT5ChartMCP_cmd.txt";
const string RESP_FILE          = "MT5ChartMCP_resp.json";
const string AI_PREFIX          = "AI_";

//+------------------------------------------------------------------+
//| Helper: Parse Hex Color "#RRGGBB" -> MQL5 color (0xBBGGRR)       |
//+------------------------------------------------------------------+
color ParseHexColor(string hex, color fallback = clrDodgerBlue)
{
   StringTrimLeft(hex);
   StringTrimRight(hex);
   if(StringSubstr(hex, 0, 1) == "#")
      hex = StringSubstr(hex, 1);
   if(StringLen(hex) != 6)
      return fallback;

   int r = HexByte(StringSubstr(hex, 0, 2));
   int g = HexByte(StringSubstr(hex, 2, 2));
   int b = HexByte(StringSubstr(hex, 4, 2));
   return (color)((b << 16) | (g << 8) | r);
}

int HexNibble(ushort ch)
{
   if(ch >= '0' && ch <= '9') return (int)(ch - '0');
   if(ch >= 'a' && ch <= 'f') return (int)(ch - 'a' + 10);
   if(ch >= 'A' && ch <= 'F') return (int)(ch - 'A' + 10);
   return 0;
}

int HexByte(string twoChars)
{
   if(StringLen(twoChars) < 2) return 0;
   return (HexNibble(StringGetCharacter(twoChars, 0)) << 4) | HexNibble(StringGetCharacter(twoChars, 1));
}

//+------------------------------------------------------------------+
//| Helper: Soft Readable Text Color (avoids clashing with fill)     |
//+------------------------------------------------------------------+
color SoftTextColor(color baseClr)
{
   int r = (int)(baseClr & 0xFF);
   int g = (int)((baseClr >> 8) & 0xFF);
   int b = (int)((baseClr >> 16) & 0xFF);
   // Blend 65% toward soft light gray (#E4E8EE) for gentle, crisp contrast
   int nr = (int)(r * 0.35 + 228 * 0.65);
   int ng = (int)(g * 0.35 + 232 * 0.65);
   int nb = (int)(b * 0.35 + 238 * 0.65);
   return (color)((nb << 16) | (ng << 8) | nr);
}

//+------------------------------------------------------------------+
//| Helper: Parse Timeframe String                                   |
//+------------------------------------------------------------------+
ENUM_TIMEFRAMES ParseTimeframe(string tf)
{
   StringToUpper(tf);
   if(tf == "M1")  return PERIOD_M1;
   if(tf == "M5")  return PERIOD_M5;
   if(tf == "M15") return PERIOD_M15;
   if(tf == "M30") return PERIOD_M30;
   if(tf == "H1")  return PERIOD_H1;
   if(tf == "H4")  return PERIOD_H4;
   if(tf == "D1")  return PERIOD_D1;
   if(tf == "W1")  return PERIOD_W1;
   if(tf == "MN1") return PERIOD_MN1;
   return PERIOD_H1;
}

//+------------------------------------------------------------------+
//| Helper: Resolve Symbol (supports broker suffixes like XAUUSDm)   |
//+------------------------------------------------------------------+
string ResolveSymbol(string requested)
{
   StringTrimLeft(requested);
   StringTrimRight(requested);
   if(requested == "" || requested == "CURRENT")
      return _Symbol;

   // Exact match first
   if(SymbolSelect(requested, true))
      return requested;

   // Case-insensitive or prefix match in Market Watch / all symbols (e.g. XAUUSD -> XAUUSDm)
   string reqUpper = requested;
   StringToUpper(reqUpper);
   int total = SymbolsTotal(false);
   for(int i = 0; i < total; i++)
   {
      string sym = SymbolName(i, false);
      string symUpper = sym;
      StringToUpper(symUpper);
      if(symUpper == reqUpper || StringFind(symUpper, reqUpper) == 0)
      {
         if(SymbolSelect(sym, true))
            return sym;
      }
   }
   return requested;
}

//+------------------------------------------------------------------+
//| Helper: Collect ALL Open Charts for Symbol (or open one)         |
//+------------------------------------------------------------------+
int FindOrOpenCharts(string sym, long &chartIDs[], ENUM_TIMEFRAMES tf = PERIOD_CURRENT)
{
   ArrayResize(chartIDs, 0);
   long chartID = ChartFirst();
   while(chartID >= 0)
   {
      if(ChartSymbol(chartID) == sym)
      {
         int sz = ArraySize(chartIDs);
         ArrayResize(chartIDs, sz + 1);
         chartIDs[sz] = chartID;
      }
      chartID = ChartNext(chartID);
   }
   if(ArraySize(chartIDs) == 0 && InpAutoOpenChart)
   {
      ENUM_TIMEFRAMES openTF = (tf == PERIOD_CURRENT) ? PERIOD_H1 : tf;
      long opened = ChartOpen(sym, openTF);
      if(opened > 0)
      {
         ArrayResize(chartIDs, 1);
         chartIDs[0] = opened;
      }
   }
   return ArraySize(chartIDs);
}

//+------------------------------------------------------------------+
//| Helper: JSON String Escape                                       |
//+------------------------------------------------------------------+
string JsonEscape(string s)
{
   StringReplace(s, "\\", "\\\\");
   StringReplace(s, "\"", "\\\"");
   StringReplace(s, "\r", "");
   StringReplace(s, "\n", "\\n");
   return s;
}

//+------------------------------------------------------------------+
//| Write JSON Response to Common\Files                              |
//+------------------------------------------------------------------+
void WriteResponse(string json)
{
   int h = FileOpen(RESP_FILE, FILE_WRITE | FILE_TXT | FILE_COMMON | FILE_ANSI);
   if(h != INVALID_HANDLE)
   {
      FileWriteString(h, json);
      FileClose(h);
   }
}

//+------------------------------------------------------------------+
//| Command Handlers                                                 |
//+------------------------------------------------------------------+
string HandleAccountInfo()
{
   string json = "{";
   json += "\"ok\":true,";
   json += "\"server\":\"" + JsonEscape(AccountInfoString(ACCOUNT_SERVER)) + "\",";
   json += "\"currency\":\"" + JsonEscape(AccountInfoString(ACCOUNT_CURRENCY)) + "\",";
   json += "\"balance\":" + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + ",";
   json += "\"equity\":" + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + ",";
   json += "\"profit\":" + DoubleToString(AccountInfoDouble(ACCOUNT_PROFIT), 2) + ",";
   json += "\"current_chart_symbol\":\"" + JsonEscape(_Symbol) + "\"";
   json += "}";
   return json;
}

string HandleGetCandles(string symRaw, string tfRaw, int count)
{
   string sym = ResolveSymbol(symRaw);
   ENUM_TIMEFRAMES tf = ParseTimeframe(tfRaw);
   if(count <= 0) count = 100;
   if(count > 500) count = 500;

   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(sym, tf, 0, count, rates);
   if(copied <= 0)
   {
      return "{\"ok\":false,\"error\":\"CopyRates failed for " + JsonEscape(sym) + " " + JsonEscape(tfRaw) + "\"}";
   }

   int digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   double bid = SymbolInfoDouble(sym, SYMBOL_BID);
   double ask = SymbolInfoDouble(sym, SYMBOL_ASK);

   string json = "{";
   json += "\"ok\":true,";
   json += "\"symbol\":\"" + JsonEscape(sym) + "\",";
   json += "\"timeframe\":\"" + JsonEscape(tfRaw) + "\",";
   json += "\"digits\":" + IntegerToString(digits) + ",";
   json += "\"bid\":" + DoubleToString(bid, digits) + ",";
   json += "\"ask\":" + DoubleToString(ask, digits) + ",";
   json += "\"server_time\":" + IntegerToString((long)TimeCurrent()) + ",";
   json += "\"candles\":[";

   for(int i = 0; i < copied; i++)
   {
      if(i > 0) json += ",";
      json += StringFormat("{\"t\":%lld,\"ts\":\"%s\",\"o\":%.*f,\"h\":%.*f,\"l\":%.*f,\"c\":%.*f,\"v\":%lld}",
                           (long)rates[i].time,
                           TimeToString(rates[i].time, TIME_DATE | TIME_MINUTES),
                           digits, rates[i].open,
                           digits, rates[i].high,
                           digits, rates[i].low,
                           digits, rates[i].close,
                           rates[i].tick_volume);
   }
   json += "]}";
   return json;
}

// HLINE|symbol|name|price|label|hexColor|width|style
string HandleDrawHLine(string &parts[], int n)
{
   if(n < 4) return "{\"ok\":false,\"error\":\"HLINE requires symbol,name,price\"}";
   string sym   = ResolveSymbol(parts[1]);
   string name  = AI_PREFIX + parts[2];
   double price = StringToDouble(parts[3]);
   string label = (n > 4) ? parts[4] : parts[2];
   color  clr   = (n > 5) ? ParseHexColor(parts[5], clrDodgerBlue) : clrDodgerBlue;
   int    width = (n > 6) ? (int)StringToInteger(parts[6]) : 2;
   int    style = (n > 7) ? (int)StringToInteger(parts[7]) : STYLE_SOLID;

   long charts[];
   int chartCount = FindOrOpenCharts(sym, charts);
   if(chartCount <= 0) return "{\"ok\":false,\"error\":\"Cannot find/open chart for " + JsonEscape(sym) + "\"}";

   for(int c = 0; c < chartCount; c++)
   {
      long chartID = charts[c];
      ObjectDelete(chartID, name);
      if(!ObjectCreate(chartID, name, OBJ_HLINE, 0, 0, price))
         continue;

      ObjectSetInteger(chartID, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(chartID, name, OBJPROP_WIDTH, MathMax(1, MathMin(5, width)));
      ObjectSetInteger(chartID, name, OBJPROP_STYLE, style);
      ObjectSetString(chartID,  name, OBJPROP_TEXT, label);
      ObjectSetString(chartID,  name, OBJPROP_TOOLTIP, label + " (" + DoubleToString(price, (int)SymbolInfoInteger(sym, SYMBOL_DIGITS)) + ")");
      ObjectSetInteger(chartID, name, OBJPROP_SELECTABLE, true);
      ObjectSetInteger(chartID, name, OBJPROP_BACK, false);

      string txtName = name + "_TXT";
      ObjectDelete(chartID, txtName);
      datetime tNow = iTime(sym, ChartPeriod(chartID), 0);
      if(tNow > 0 && label != "")
      {
         ObjectCreate(chartID, txtName, OBJ_TEXT, 0, tNow, price);
         ObjectSetString(chartID,  txtName, OBJPROP_TEXT, "  " + label);
         ObjectSetInteger(chartID, txtName, OBJPROP_COLOR, SoftTextColor(clr));
         ObjectSetInteger(chartID, txtName, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(chartID, txtName, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
         ObjectSetInteger(chartID, txtName, OBJPROP_SELECTABLE, true);
      }
      ChartRedraw(chartID);
   }
   return "{\"ok\":true,\"drawn\":\"" + JsonEscape(name) + "\",\"symbol\":\"" + JsonEscape(sym) + "\",\"charts\":" + IntegerToString(chartCount) + "}";
}

// ZONE|symbol|name|t1|p1|t2|p2|label|hexColor|fill
string HandleDrawZone(string &parts[], int n)
{
   if(n < 7) return "{\"ok\":false,\"error\":\"ZONE requires symbol,name,t1,p1,t2,p2\"}";
   string   sym   = ResolveSymbol(parts[1]);
   string   name  = AI_PREFIX + parts[2];
   datetime t1    = (datetime)StringToInteger(parts[3]);
   double   p1    = StringToDouble(parts[4]);
   datetime t2    = (datetime)StringToInteger(parts[5]);
   double   p2    = StringToDouble(parts[6]);
   string   label = (n > 7) ? parts[7] : parts[2];
   color    clr   = (n > 8) ? ParseHexColor(parts[8], clrMediumSeaGreen) : clrMediumSeaGreen;
   bool     fill  = (n > 9) ? (StringToInteger(parts[9]) != 0) : true;

   long charts[];
   int chartCount = FindOrOpenCharts(sym, charts);
   if(chartCount <= 0) return "{\"ok\":false,\"error\":\"Cannot find/open chart for " + JsonEscape(sym) + "\"}";

   for(int c = 0; c < chartCount; c++)
   {
      long chartID = charts[c];
      datetime endT = (t2 <= 0) ? (TimeCurrent() + PeriodSeconds(ChartPeriod(chartID)) * 20) : t2;

      ObjectDelete(chartID, name);
      if(!ObjectCreate(chartID, name, OBJ_RECTANGLE, 0, t1, p1, endT, p2))
         continue;

      ObjectSetInteger(chartID, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(chartID, name, OBJPROP_FILL, fill);
      ObjectSetInteger(chartID, name, OBJPROP_BACK, true);
      ObjectSetInteger(chartID, name, OBJPROP_WIDTH, 1);
      ObjectSetString(chartID,  name, OBJPROP_TEXT, label);
      ObjectSetString(chartID,  name, OBJPROP_TOOLTIP, label);
      ObjectSetInteger(chartID, name, OBJPROP_SELECTABLE, true);

      string txtName = name + "_TXT";
      ObjectDelete(chartID, txtName);
      if(label != "")
      {
         double topP = MathMax(p1, p2);
         ObjectCreate(chartID, txtName, OBJ_TEXT, 0, t1, topP);
         ObjectSetString(chartID,  txtName, OBJPROP_TEXT, " " + label);
         ObjectSetInteger(chartID, txtName, OBJPROP_COLOR, SoftTextColor(clr));
         ObjectSetInteger(chartID, txtName, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(chartID, txtName, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
         ObjectSetInteger(chartID, txtName, OBJPROP_SELECTABLE, true);
      }
      ChartRedraw(chartID);
   }
   return "{\"ok\":true,\"drawn\":\"" + JsonEscape(name) + "\",\"symbol\":\"" + JsonEscape(sym) + "\",\"charts\":" + IntegerToString(chartCount) + "}";
}

// TREND|symbol|name|t1|p1|t2|p2|label|hexColor|width|rayRight
string HandleDrawTrend(string &parts[], int n)
{
   if(n < 7) return "{\"ok\":false,\"error\":\"TREND requires symbol,name,t1,p1,t2,p2\"}";
   string   sym      = ResolveSymbol(parts[1]);
   string   name     = AI_PREFIX + parts[2];
   datetime t1       = (datetime)StringToInteger(parts[3]);
   double   p1       = StringToDouble(parts[4]);
   datetime t2       = (datetime)StringToInteger(parts[5]);
   double   p2       = StringToDouble(parts[6]);
   string   label    = (n > 7) ? parts[7] : parts[2];
   color    clr      = (n > 8) ? ParseHexColor(parts[8], clrGold) : clrGold;
   int      width    = (n > 9) ? (int)StringToInteger(parts[9]) : 2;
   bool     rayRight = (n > 10) ? (StringToInteger(parts[10]) != 0) : true;

   long charts[];
   int chartCount = FindOrOpenCharts(sym, charts);
   if(chartCount <= 0) return "{\"ok\":false,\"error\":\"Cannot find/open chart for " + JsonEscape(sym) + "\"}";

   for(int c = 0; c < chartCount; c++)
   {
      long chartID = charts[c];
      ObjectDelete(chartID, name);
      if(!ObjectCreate(chartID, name, OBJ_TREND, 0, t1, p1, t2, p2))
         continue;

      ObjectSetInteger(chartID, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(chartID, name, OBJPROP_WIDTH, MathMax(1, MathMin(5, width)));
      ObjectSetInteger(chartID, name, OBJPROP_RAY_RIGHT, rayRight);
      ObjectSetString(chartID,  name, OBJPROP_TEXT, label);
      ObjectSetString(chartID,  name, OBJPROP_TOOLTIP, label);
      ObjectSetInteger(chartID, name, OBJPROP_SELECTABLE, true);
      ChartRedraw(chartID);
   }
   return "{\"ok\":true,\"drawn\":\"" + JsonEscape(name) + "\",\"symbol\":\"" + JsonEscape(sym) + "\",\"charts\":" + IntegerToString(chartCount) + "}";
}

// CLEAR|symbol
string HandleClear(string symRaw)
{
   string sym = ResolveSymbol(symRaw);
   int removed = 0;
   long chartID = ChartFirst();
   while(chartID >= 0)
   {
      if(symRaw == "ALL" || ChartSymbol(chartID) == sym)
      {
         removed += ObjectsDeleteAll(chartID, AI_PREFIX);
         ChartRedraw(chartID);
      }
      chartID = ChartNext(chartID);
   }
   return "{\"ok\":true,\"removed\":" + IntegerToString(removed) + "}";
}

// PUSH|message
string HandlePush(string msg)
{
   bool sent = SendNotification(msg);
   return sent ? "{\"ok\":true,\"sent\":true}" : "{\"ok\":false,\"error\":\"SendNotification failed (check MetaQuotes ID)\"}";
}

//+------------------------------------------------------------------+
//| Poll & Execute Command File                                      |
//+------------------------------------------------------------------+
void ProcessCommands()
{
   if(!FileIsExist(CMD_FILE, FILE_COMMON))
      return;

   int h = FileOpen(CMD_FILE, FILE_READ | FILE_TXT | FILE_COMMON | FILE_ANSI);
   if(h == INVALID_HANDLE)
      return;

   string lines[];
   int count = 0;
   while(!FileIsEnding(h))
   {
      string line = FileReadString(h);
      StringTrimLeft(line);
      StringTrimRight(line);
      if(line != "")
      {
         ArrayResize(lines, count + 1);
         lines[count++] = line;
      }
   }
   FileClose(h);
   FileDelete(CMD_FILE, FILE_COMMON);

   if(count == 0) return;

   string lastResp = "{\"ok\":true}";
   for(int i = 0; i < count; i++)
   {
      string parts[];
      int n = StringSplit(lines[i], '|', parts);
      if(n <= 0) continue;

      string cmd = parts[0];
      StringToUpper(cmd);

      if(InpVerboseLog)
         Print("[MT5ChartBridge] Exec: ", lines[i]);

      if(cmd == "ACCOUNT")
         lastResp = HandleAccountInfo();
      else if(cmd == "CANDLES" && n >= 4)
         lastResp = HandleGetCandles(parts[1], parts[2], (int)StringToInteger(parts[3]));
      else if(cmd == "HLINE")
         lastResp = HandleDrawHLine(parts, n);
      else if(cmd == "ZONE")
         lastResp = HandleDrawZone(parts, n);
      else if(cmd == "TREND")
         lastResp = HandleDrawTrend(parts, n);
      else if(cmd == "CLEAR" && n >= 2)
         lastResp = HandleClear(parts[1]);
      else if(cmd == "PUSH" && n >= 2)
         lastResp = HandlePush(parts[1]);
      else
         lastResp = "{\"ok\":false,\"error\":\"Unknown command: " + JsonEscape(cmd) + "\"}";
   }

   WriteResponse(lastResp);
}

//+------------------------------------------------------------------+
//| Lifecycle                                                        |
//+------------------------------------------------------------------+
int OnInit()
{
   EventSetMillisecondTimer(MathMax(100, InpPollIntervalMs));
   Print("[MT5ChartBridge] Siap! Mendengarkan perintah AI di Common\\Files\\", CMD_FILE);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
}

void OnTimer()
{
   ProcessCommands();
}

void OnTick()
{
   ProcessCommands();
}
//+------------------------------------------------------------------+
