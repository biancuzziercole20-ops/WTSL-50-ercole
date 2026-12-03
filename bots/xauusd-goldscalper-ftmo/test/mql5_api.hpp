// Dichiarazioni tipizzate dell'API MQL5 usata dall'EA, per compilare l'intero
// sorgente in C++ (solo controllo di sintassi e tipi, nessuna esecuzione).
// Le proprietà hanno enum distinti come in MQL5: una proprietà double passata a
// una funzione *Integer è un errore anche qui.
#pragma once
#include <climits>
#include <cmath>
#include <string>
#include <vector>

using string   = std::string;
using datetime = long;
using ulong    = unsigned long;
using uint     = unsigned int;
using ushort   = unsigned short;
using uchar    = unsigned char;

template <class T> struct MqlArr
{
   std::vector<T> v;
   T&       operator[](int i)       { return v[i]; }
   const T& operator[](int i) const { return v[i]; }
};

// ---- enum di base
enum ENUM_TIMEFRAMES { PERIOD_CURRENT = 0, PERIOD_M1 = 1, PERIOD_M15 = 15, PERIOD_H1 = 16385, PERIOD_D1 = 16408 };
enum ENUM_MA_METHOD { MODE_SMA, MODE_EMA, MODE_SMMA, MODE_LWMA };
enum ENUM_APPLIED_PRICE { PRICE_CLOSE = 1, PRICE_OPEN, PRICE_HIGH, PRICE_LOW };
enum ENUM_DAY_OF_WEEK { SUNDAY, MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY };
enum ENUM_ORDER_TYPE { ORDER_TYPE_BUY, ORDER_TYPE_SELL, ORDER_TYPE_BUY_LIMIT, ORDER_TYPE_SELL_LIMIT, ORDER_TYPE_BUY_STOP,
                       ORDER_TYPE_SELL_STOP, ORDER_TYPE_BUY_STOP_LIMIT, ORDER_TYPE_SELL_STOP_LIMIT, ORDER_TYPE_CLOSE_BY };
enum ENUM_ORDER_TYPE_FILLING { ORDER_FILLING_FOK, ORDER_FILLING_IOC, ORDER_FILLING_RETURN, ORDER_FILLING_BOC };
enum ENUM_ORDER_TYPE_TIME { ORDER_TIME_GTC, ORDER_TIME_DAY, ORDER_TIME_SPECIFIED, ORDER_TIME_SPECIFIED_DAY };
enum ENUM_ORDER_STATE { ORDER_STATE_STARTED, ORDER_STATE_PLACED, ORDER_STATE_CANCELED, ORDER_STATE_PARTIAL, ORDER_STATE_FILLED };
enum ENUM_TRADE_REQUEST_ACTIONS { TRADE_ACTION_DEAL = 1, TRADE_ACTION_PENDING, TRADE_ACTION_SLTP, TRADE_ACTION_MODIFY, TRADE_ACTION_REMOVE, TRADE_ACTION_CLOSE_BY };
enum ENUM_TRADE_TRANSACTION_TYPE { TRADE_TRANSACTION_ORDER_ADD, TRADE_TRANSACTION_ORDER_UPDATE, TRADE_TRANSACTION_ORDER_DELETE,
                                   TRADE_TRANSACTION_DEAL_ADD, TRADE_TRANSACTION_DEAL_UPDATE, TRADE_TRANSACTION_DEAL_DELETE,
                                   TRADE_TRANSACTION_HISTORY_ADD, TRADE_TRANSACTION_POSITION, TRADE_TRANSACTION_REQUEST };
enum ENUM_DEAL_TYPE { DEAL_TYPE_BUY, DEAL_TYPE_SELL, DEAL_TYPE_BALANCE, DEAL_TYPE_CREDIT, DEAL_TYPE_CHARGE, DEAL_TYPE_CORRECTION, DEAL_TYPE_BONUS };
enum ENUM_DEAL_ENTRY { DEAL_ENTRY_IN, DEAL_ENTRY_OUT, DEAL_ENTRY_INOUT, DEAL_ENTRY_OUT_BY };
enum ENUM_DEAL_REASON { DEAL_REASON_CLIENT, DEAL_REASON_MOBILE, DEAL_REASON_WEB, DEAL_REASON_EXPERT, DEAL_REASON_SL, DEAL_REASON_TP, DEAL_REASON_SO };
enum ENUM_POSITION_TYPE { POSITION_TYPE_BUY, POSITION_TYPE_SELL };
enum ENUM_SYMBOL_SWAP_MODE { SYMBOL_SWAP_MODE_DISABLED, SYMBOL_SWAP_MODE_POINTS, SYMBOL_SWAP_MODE_CURRENCY_SYMBOL,
                             SYMBOL_SWAP_MODE_CURRENCY_MARGIN, SYMBOL_SWAP_MODE_CURRENCY_DEPOSIT, SYMBOL_SWAP_MODE_INTEREST_CURRENT };
enum ENUM_CALENDAR_EVENT_IMPORTANCE { CALENDAR_IMPORTANCE_NONE, CALENDAR_IMPORTANCE_LOW, CALENDAR_IMPORTANCE_MODERATE, CALENDAR_IMPORTANCE_HIGH };

// ---- enum delle proprietà
enum ENUM_SYMBOL_INFO_DOUBLE { SYMBOL_BID, SYMBOL_ASK, SYMBOL_POINT, SYMBOL_TRADE_TICK_VALUE, SYMBOL_TRADE_TICK_SIZE,
                               SYMBOL_VOLUME_MIN, SYMBOL_VOLUME_MAX, SYMBOL_VOLUME_STEP, SYMBOL_VOLUME_LIMIT, SYMBOL_SWAP_LONG, SYMBOL_SWAP_SHORT };
enum ENUM_SYMBOL_INFO_INTEGER { SYMBOL_TRADE_STOPS_LEVEL, SYMBOL_TRADE_FREEZE_LEVEL, SYMBOL_FILLING_MODE, SYMBOL_SWAP_MODE, SYMBOL_SWAP_ROLLOVER3DAYS, SYMBOL_DIGITS };
enum ENUM_ACCOUNT_INFO_DOUBLE { ACCOUNT_BALANCE, ACCOUNT_EQUITY, ACCOUNT_MARGIN_FREE };
enum ENUM_ACCOUNT_INFO_INTEGER { ACCOUNT_LOGIN, ACCOUNT_TRADE_MODE };
enum ENUM_ACCOUNT_INFO_STRING { ACCOUNT_CURRENCY, ACCOUNT_SERVER, ACCOUNT_NAME };
enum ENUM_POSITION_PROPERTY_DOUBLE { POSITION_VOLUME, POSITION_PRICE_OPEN, POSITION_SL, POSITION_TP, POSITION_PROFIT, POSITION_SWAP };
enum ENUM_POSITION_PROPERTY_INTEGER { POSITION_TICKET, POSITION_TIME, POSITION_TYPE, POSITION_MAGIC, POSITION_IDENTIFIER };
enum ENUM_POSITION_PROPERTY_STRING { POSITION_SYMBOL, POSITION_COMMENT };
enum ENUM_ORDER_PROPERTY_DOUBLE { ORDER_VOLUME_INITIAL, ORDER_VOLUME_CURRENT, ORDER_PRICE_OPEN, ORDER_SL, ORDER_TP, ORDER_PRICE_STOPLIMIT };
enum ENUM_ORDER_PROPERTY_INTEGER { ORDER_TICKET, ORDER_TYPE, ORDER_STATE, ORDER_MAGIC, ORDER_POSITION_ID, ORDER_POSITION_BY_ID, ORDER_TIME_SETUP };
enum ENUM_ORDER_PROPERTY_STRING { ORDER_SYMBOL, ORDER_COMMENT };
enum ENUM_DEAL_PROPERTY_DOUBLE { DEAL_VOLUME, DEAL_PRICE, DEAL_COMMISSION, DEAL_SWAP, DEAL_PROFIT, DEAL_FEE };
enum ENUM_DEAL_PROPERTY_INTEGER { DEAL_TICKET, DEAL_ORDER, DEAL_TIME, DEAL_TYPE, DEAL_ENTRY, DEAL_MAGIC, DEAL_REASON, DEAL_POSITION_ID };
enum ENUM_DEAL_PROPERTY_STRING { DEAL_SYMBOL, DEAL_COMMENT };
enum ENUM_MQL_INFO_INTEGER { MQL_TESTER, MQL_OPTIMIZATION, MQL_VISUAL_MODE };
enum ENUM_MQL_INFO_STRING { MQL_PROGRAM_NAME };
enum ENUM_TERMINAL_INFO_INTEGER { TERMINAL_CONNECTED };
enum ENUM_CHART_PROPERTY_STRING { CHART_EXPERT_NAME };
enum ENUM_FILE_PROPERTY_INTEGER { FILE_MODIFY_DATE, FILE_SIZE };

// ---- costanti intere
const int INIT_SUCCEEDED = 0, INIT_FAILED = 1, INIT_PARAMETERS_INCORRECT = 2, INVALID_HANDLE = -1;
const int REASON_PROGRAM = 0, REASON_REMOVE = 1, REASON_RECOMPILE = 2, REASON_CHARTCHANGE = 3, REASON_CHARTCLOSE = 4,
          REASON_PARAMETERS = 5, REASON_ACCOUNT = 6, REASON_CLOSE = 9;
const int SYMBOL_FILLING_FOK = 1, SYMBOL_FILLING_IOC = 2;
const int FILE_READ = 1, FILE_WRITE = 2, FILE_BIN = 4, FILE_CSV = 8, FILE_TXT = 16, FILE_ANSI = 32, FILE_UNICODE = 64,
          FILE_SHARE_READ = 128, FILE_SHARE_WRITE = 256, FILE_REWRITE = 512, FILE_COMMON = 4096;
const int TIME_DATE = 1, TIME_MINUTES = 2, TIME_SECONDS = 4;
const uint TRADE_RETCODE_REQUOTE = 10004, TRADE_RETCODE_REJECT = 10006, TRADE_RETCODE_PLACED = 10008, TRADE_RETCODE_DONE = 10009,
           TRADE_RETCODE_DONE_PARTIAL = 10010, TRADE_RETCODE_ERROR = 10011, TRADE_RETCODE_TIMEOUT = 10012,
           TRADE_RETCODE_PRICE_CHANGED = 10020, TRADE_RETCODE_PRICE_OFF = 10021;
const ulong ULONG_MAX_MQL = ULONG_MAX;

// ---- strutture
struct MqlDateTime { int year, mon, day, hour, min, sec, day_of_week, day_of_year; };
struct MqlTick { datetime time; double bid, ask, last; ulong volume; long time_msc; uint flags; double volume_real; };
struct MqlTradeRequest
{
   ENUM_TRADE_REQUEST_ACTIONS action; ulong magic, order; string symbol; double volume, price, stoplimit, sl, tp;
   ulong deviation; ENUM_ORDER_TYPE type; ENUM_ORDER_TYPE_FILLING type_filling; ENUM_ORDER_TYPE_TIME type_time;
   datetime expiration; string comment; ulong position, position_by;
};
struct MqlTradeResult { uint retcode; ulong deal, order; double volume, price, bid, ask; string comment; uint request_id; int retcode_external; };
struct MqlTradeCheckResult { uint retcode; double balance, equity, profit, margin, margin_free, margin_level; string comment; };
struct MqlTradeTransaction
{
   ulong deal, order; string symbol; ENUM_TRADE_TRANSACTION_TYPE type; ENUM_ORDER_TYPE order_type; ENUM_ORDER_STATE order_state;
   ENUM_DEAL_TYPE deal_type; ENUM_ORDER_TYPE_TIME time_type; datetime time_expiration; double price, price_trigger, price_sl, price_tp, volume;
   ulong position, position_by;
};
struct MqlCalendarValue { ulong id, event_id; datetime time, period; int revision; long actual_value, prev_value, revised_prev_value, forecast_value; };
struct MqlCalendarEvent { ulong id; int type, sector, frequency, time_mode; ulong country_id; int unit;
                          ENUM_CALENDAR_EVENT_IMPORTANCE importance; int multiplier; uint digits; string source_url, event_code, name; };

// ---- variabili predefinite
extern string _Symbol;
extern double _Point;
extern int    _Digits;

// ---- funzioni
template <class T> int  ArraySize(const MqlArr<T>& a);
template <class T> int  ArrayResize(MqlArr<T>& a, int n, int reserve = 0);
template <class T> bool ArraySetAsSeries(MqlArr<T>& a, bool flag);
template <class T> bool ArraySort(MqlArr<T>& a);
template <class T> int  ArrayCopy(MqlArr<T>& dst, const MqlArr<T>& src, int dstStart = 0, int srcStart = 0, int count = -1);
int  ArrayMaximum(const MqlArr<double>& a, int start = 0, int count = -1);
int  ArrayMinimum(const MqlArr<double>& a, int start = 0, int count = -1);
template <class T> void ZeroMemory(T& v);

double AccountInfoDouble(ENUM_ACCOUNT_INFO_DOUBLE p);
long   AccountInfoInteger(ENUM_ACCOUNT_INFO_INTEGER p);
string AccountInfoString(ENUM_ACCOUNT_INFO_STRING p);
double SymbolInfoDouble(const string& s, ENUM_SYMBOL_INFO_DOUBLE p);
long   SymbolInfoInteger(const string& s, ENUM_SYMBOL_INFO_INTEGER p);
bool   SymbolInfoTick(const string& s, MqlTick& t);
bool   SymbolInfoSessionTrade(const string& s, ENUM_DAY_OF_WEEK d, uint idx, datetime& from, datetime& to);
bool   SymbolSelect(const string& s, bool select);
int    MQLInfoInteger(ENUM_MQL_INFO_INTEGER p);
string MQLInfoString(ENUM_MQL_INFO_STRING p);
int    TerminalInfoInteger(ENUM_TERMINAL_INFO_INTEGER p);

ulong  PositionGetTicket(int i);
bool   PositionSelectByTicket(ulong t);
int    PositionsTotal();
double PositionGetDouble(ENUM_POSITION_PROPERTY_DOUBLE p);
long   PositionGetInteger(ENUM_POSITION_PROPERTY_INTEGER p);
string PositionGetString(ENUM_POSITION_PROPERTY_STRING p);
ulong  OrderGetTicket(int i);
bool   OrderSelect(ulong t);
int    OrdersTotal();
double OrderGetDouble(ENUM_ORDER_PROPERTY_DOUBLE p);
long   OrderGetInteger(ENUM_ORDER_PROPERTY_INTEGER p);
string OrderGetString(ENUM_ORDER_PROPERTY_STRING p);
bool   HistorySelect(datetime from, datetime to);
bool   HistorySelectByPosition(long id);
bool   HistoryDealSelect(ulong t);
int    HistoryDealsTotal();
ulong  HistoryDealGetTicket(int i);
double HistoryDealGetDouble(ulong t, ENUM_DEAL_PROPERTY_DOUBLE p);
long   HistoryDealGetInteger(ulong t, ENUM_DEAL_PROPERTY_INTEGER p);
string HistoryDealGetString(ulong t, ENUM_DEAL_PROPERTY_STRING p);
bool   OrderCalcProfit(ENUM_ORDER_TYPE a, const string& s, double vol, double open, double close, double& profit);
bool   OrderCalcMargin(ENUM_ORDER_TYPE a, const string& s, double vol, double price, double& margin);
bool   OrderCheck(MqlTradeRequest& r, MqlTradeCheckResult& c);
bool   OrderSend(MqlTradeRequest& r, MqlTradeResult& res);

int      iMA(const string& s, ENUM_TIMEFRAMES tf, int period, int shift, ENUM_MA_METHOD m, int price);
int      iRSI(const string& s, ENUM_TIMEFRAMES tf, int period, int price);
int      iATR(const string& s, ENUM_TIMEFRAMES tf, int period);
int      iADX(const string& s, ENUM_TIMEFRAMES tf, int period);
double   iClose(const string& s, ENUM_TIMEFRAMES tf, int shift);
datetime iTime(const string& s, ENUM_TIMEFRAMES tf, int shift);
int      CopyBuffer(int h, int buf, int start, int count, MqlArr<double>& out);
int      CopyHigh(const string& s, ENUM_TIMEFRAMES tf, datetime a, datetime b, MqlArr<double>& out);
int      CopyLow(const string& s, ENUM_TIMEFRAMES tf, datetime a, datetime b, MqlArr<double>& out);
bool     IndicatorRelease(int h);

datetime TimeCurrent();
datetime TimeGMT();
datetime TimeLocal();
datetime TimeTradeServer();
string   TimeToString(datetime t, int mode = TIME_DATE | TIME_MINUTES);
bool     TimeToStruct(datetime t, MqlDateTime& d);
datetime StructToTime(MqlDateTime& d);

bool   CalendarValueHistory(MqlArr<MqlCalendarValue>& v, datetime from, datetime to = 0, const char* country = nullptr, const char* currency = nullptr);
bool   CalendarValueHistory(MqlArr<MqlCalendarValue>& v, datetime from, datetime to, const char* country, const string& currency);
bool   CalendarEventById(ulong id, MqlCalendarEvent& e);

long   ChartFirst();
long   ChartNext(long c);
long   ChartID();
string ChartSymbol(long c);
string ChartGetString(long c, ENUM_CHART_PROPERTY_STRING p);

int    FileOpen(const string& name, int flags, short delimiter = '\t', uint codepage = 0);
void   FileClose(int h);
bool   FileDelete(const string& name, int flags = 0);
bool   FileIsExist(const string& name, int flags = 0);
bool   FileIsEnding(int h);
bool   FileMove(const string& a, int fa, const string& b, int fb);
long   FileGetInteger(const string& name, ENUM_FILE_PROPERTY_INTEGER p, bool common = false);
string FileReadString(int h, int len = -1);
uint   FileWriteString(int h, const string& s, int len = -1);

bool     GlobalVariableCheck(const string& n);
double   GlobalVariableGet(const string& n);
datetime GlobalVariableSet(const string& n, double v);
bool     GlobalVariableTemp(const string& n);
bool     GlobalVariableDel(const string& n);
int      GlobalVariablesTotal();
string   GlobalVariableName(int i);
bool     GlobalVariableSetOnCondition(const string& n, double v, double check);

template <class A, class B> double MathMax(A a, B b);
template <class A, class B> double MathMin(A a, B b);
double MathAbs(double x);
double MathFloor(double x);
double MathRound(double x);
double NormalizeDouble(double v, int digits);

string DoubleToString(double v, int digits = 8);
string IntegerToString(long v, int len = 0, ushort fill = ' ');
string ShortToString(ushort c);
int    StringFind(const string& s, const string& t, int start = 0);
int    StringLen(const string& s);
string StringSubstr(const string& s, int start, int len = -1);
int    StringReplace(string& s, const string& a, const string& b);
int    StringSplit(const string& s, ushort sep, MqlArr<string>& out);
bool   StringToLower(string& s);
bool   StringToUpper(string& s);
int    StringTrimLeft(string& s);
int    StringTrimRight(string& s);
ushort StringGetCharacter(const string& s, int pos);
long   StringToInteger(const string& s);
double StringToDouble(const string& s);
datetime StringToTime(const string& s);
template <class... A> string StringFormat(const string& f, A... a);
template <class... A> void   PrintFormat(const string& f, A... a);
template <class... A> void   Print(A... a);
template <class... A> void   Alert(A... a);
template <class... A> void   Comment(A... a);
template <class T> string EnumToString(T v);
bool   SendNotification(const string& s);
void   Sleep(int ms);
int    GetLastError();
void   ResetLastError();
bool   EventSetTimer(int s);
void   EventKillTimer();

// ---- CTrade (Trade\Trade.mqh), solo i metodi usati
class CTrade
{
public:
   void   SetExpertMagicNumber(ulong magic);
   void   SetDeviationInPoints(ulong dev);
   bool   SetTypeFillingBySymbol(const string& s);
   bool   PositionClose(ulong ticket, ulong deviation = ULONG_MAX);
   bool   PositionClosePartial(ulong ticket, double volume, ulong deviation = ULONG_MAX);
   bool   PositionModify(ulong ticket, double sl, double tp);
   bool   OrderDelete(ulong ticket);
   uint   ResultRetcode() const;
   string ResultRetcodeDescription() const;
};
