// Strato MT5 fittizio per il solo controllo di sintassi e tipi con g++ (-fsyntax-only).
// Dichiara le API MQL5 usate dall'EA con firme e gruppi di proprieta' separati, cosi'
// g++ segnala identificatori mancanti, argomenti errati e proprieta' del gruppo sbagliato.
// Non esegue nulla e non sostituisce la compilazione F7 in MetaEditor.
#pragma once
#include <cstddef>
#include <string>
#include <sys/types.h>
#include <vector>

using string   = std::string;
typedef long           datetime;
typedef unsigned short ushort;
typedef unsigned char  uchar;
#define WRONG_VALUE (-1)

// ---------------------------------------------------------------- costanti generiche
const int INVALID_HANDLE = -1;
const int INIT_SUCCEEDED = 0, INIT_FAILED = 1, INIT_PARAMETERS_INCORRECT = 2;
const int FILE_READ = 1, FILE_WRITE = 2, FILE_BIN = 4, FILE_CSV = 8, FILE_TXT = 16, FILE_ANSI = 32,
          FILE_UNICODE = 64, FILE_SHARE_READ = 128, FILE_SHARE_WRITE = 256, FILE_REWRITE = 512, FILE_COMMON = 4096;
const int TIME_DATE = 1, TIME_MINUTES = 2, TIME_SECONDS = 4;
const int SYMBOL_FILLING_FOK = 1, SYMBOL_FILLING_IOC = 2;

extern const string _Symbol;
extern const double _Point;
extern const int    _Digits;

// ---------------------------------------------------------------- enumerazioni MQL5
enum ENUM_TIMEFRAMES { PERIOD_CURRENT = 0, PERIOD_M1 = 1, PERIOD_M5 = 5, PERIOD_M15 = 15, PERIOD_M30 = 30,
                       PERIOD_H1 = 16385, PERIOD_H4 = 16388, PERIOD_D1 = 16408 };
enum ENUM_MA_METHOD { MODE_SMA, MODE_EMA, MODE_SMMA, MODE_LWMA };
enum ENUM_APPLIED_PRICE { PRICE_CLOSE = 1, PRICE_OPEN, PRICE_HIGH, PRICE_LOW };
enum ENUM_DAY_OF_WEEK { SUNDAY, MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY };

enum ENUM_ORDER_TYPE { ORDER_TYPE_BUY, ORDER_TYPE_SELL, ORDER_TYPE_BUY_LIMIT, ORDER_TYPE_SELL_LIMIT, ORDER_TYPE_BUY_STOP,
                       ORDER_TYPE_SELL_STOP, ORDER_TYPE_BUY_STOP_LIMIT, ORDER_TYPE_SELL_STOP_LIMIT, ORDER_TYPE_CLOSE_BY };
enum ENUM_ORDER_TYPE_FILLING { ORDER_FILLING_FOK, ORDER_FILLING_IOC, ORDER_FILLING_RETURN, ORDER_FILLING_BOC };
enum ENUM_ORDER_TYPE_TIME { ORDER_TIME_GTC, ORDER_TIME_DAY, ORDER_TIME_SPECIFIED, ORDER_TIME_SPECIFIED_DAY };
enum ENUM_TRADE_REQUEST_ACTIONS { TRADE_ACTION_DEAL = 1, TRADE_ACTION_PENDING = 5, TRADE_ACTION_SLTP = 6,
                                  TRADE_ACTION_MODIFY = 7, TRADE_ACTION_REMOVE = 8, TRADE_ACTION_CLOSE_BY = 10 };
enum ENUM_POSITION_TYPE { POSITION_TYPE_BUY, POSITION_TYPE_SELL };
enum ENUM_DEAL_TYPE { DEAL_TYPE_BUY, DEAL_TYPE_SELL, DEAL_TYPE_BALANCE, DEAL_TYPE_CREDIT, DEAL_TYPE_CHARGE,
                      DEAL_TYPE_CORRECTION, DEAL_TYPE_BONUS, DEAL_TYPE_COMMISSION };
enum ENUM_DEAL_ENTRY { DEAL_ENTRY_IN, DEAL_ENTRY_OUT, DEAL_ENTRY_INOUT, DEAL_ENTRY_OUT_BY };
enum ENUM_DEAL_REASON { DEAL_REASON_CLIENT, DEAL_REASON_MOBILE, DEAL_REASON_WEB, DEAL_REASON_EXPERT, DEAL_REASON_SL,
                        DEAL_REASON_TP, DEAL_REASON_SO };
enum ENUM_TRADE_TRANSACTION_TYPE { TRADE_TRANSACTION_ORDER_ADD, TRADE_TRANSACTION_ORDER_UPDATE, TRADE_TRANSACTION_ORDER_DELETE,
                                   TRADE_TRANSACTION_DEAL_ADD, TRADE_TRANSACTION_DEAL_UPDATE, TRADE_TRANSACTION_DEAL_DELETE,
                                   TRADE_TRANSACTION_HISTORY_ADD, TRADE_TRANSACTION_REQUEST };
enum ENUM_SYMBOL_SWAP_MODE { SYMBOL_SWAP_MODE_DISABLED, SYMBOL_SWAP_MODE_POINTS, SYMBOL_SWAP_MODE_CURRENCY_SYMBOL,
                             SYMBOL_SWAP_MODE_CURRENCY_MARGIN, SYMBOL_SWAP_MODE_CURRENCY_DEPOSIT,
                             SYMBOL_SWAP_MODE_INTEREST_CURRENT, SYMBOL_SWAP_MODE_INTEREST_OPEN,
                             SYMBOL_SWAP_MODE_REOPEN_CURRENT, SYMBOL_SWAP_MODE_REOPEN_BID };
enum ENUM_CALENDAR_EVENT_IMPORTANCE { CALENDAR_IMPORTANCE_NONE, CALENDAR_IMPORTANCE_LOW, CALENDAR_IMPORTANCE_MODERATE,
                                      CALENDAR_IMPORTANCE_HIGH };

const unsigned TRADE_RETCODE_REQUOTE = 10004, TRADE_RETCODE_REJECT = 10006, TRADE_RETCODE_CANCEL = 10007,
               TRADE_RETCODE_PLACED = 10008, TRADE_RETCODE_DONE = 10009, TRADE_RETCODE_DONE_PARTIAL = 10010,
               TRADE_RETCODE_ERROR = 10011, TRADE_RETCODE_TIMEOUT = 10012, TRADE_RETCODE_INVALID = 10013,
               TRADE_RETCODE_INVALID_VOLUME = 10014, TRADE_RETCODE_INVALID_PRICE = 10015,
               TRADE_RETCODE_INVALID_STOPS = 10016, TRADE_RETCODE_TRADE_DISABLED = 10017,
               TRADE_RETCODE_MARKET_CLOSED = 10018, TRADE_RETCODE_NO_MONEY = 10019,
               TRADE_RETCODE_PRICE_CHANGED = 10020, TRADE_RETCODE_PRICE_OFF = 10021,
               TRADE_RETCODE_CONNECTION = 10031;

// gruppi di proprieta' separati: un getter con la proprieta' del gruppo sbagliato non compila
enum ENUM_ACCOUNT_INFO_INTEGER { ACCOUNT_LOGIN, ACCOUNT_TRADE_MODE, ACCOUNT_LEVERAGE, ACCOUNT_MARGIN_MODE };
enum ENUM_ACCOUNT_INFO_DOUBLE  { ACCOUNT_BALANCE, ACCOUNT_CREDIT, ACCOUNT_PROFIT, ACCOUNT_EQUITY, ACCOUNT_MARGIN,
                                 ACCOUNT_MARGIN_FREE };
enum ENUM_ACCOUNT_INFO_STRING  { ACCOUNT_NAME, ACCOUNT_SERVER, ACCOUNT_CURRENCY, ACCOUNT_COMPANY };

enum ENUM_SYMBOL_INFO_INTEGER { SYMBOL_DIGITS, SYMBOL_SPREAD, SYMBOL_TRADE_STOPS_LEVEL, SYMBOL_TRADE_FREEZE_LEVEL,
                                SYMBOL_TRADE_MODE, SYMBOL_SWAP_MODE, SYMBOL_SWAP_ROLLOVER3DAYS, SYMBOL_FILLING_MODE,
                                SYMBOL_EXPIRATION_MODE };
enum ENUM_SYMBOL_INFO_DOUBLE  { SYMBOL_BID, SYMBOL_ASK, SYMBOL_POINT, SYMBOL_TRADE_TICK_VALUE, SYMBOL_TRADE_TICK_VALUE_PROFIT,
                                SYMBOL_TRADE_TICK_VALUE_LOSS, SYMBOL_TRADE_TICK_SIZE, SYMBOL_TRADE_CONTRACT_SIZE,
                                SYMBOL_VOLUME_MIN, SYMBOL_VOLUME_MAX, SYMBOL_VOLUME_STEP, SYMBOL_VOLUME_LIMIT,
                                SYMBOL_SWAP_LONG, SYMBOL_SWAP_SHORT };

enum ENUM_POSITION_PROPERTY_INTEGER { POSITION_TICKET, POSITION_TIME, POSITION_TIME_MSC, POSITION_TYPE, POSITION_MAGIC,
                                      POSITION_IDENTIFIER, POSITION_REASON };
enum ENUM_POSITION_PROPERTY_DOUBLE  { POSITION_VOLUME, POSITION_PRICE_OPEN, POSITION_SL, POSITION_TP, POSITION_PRICE_CURRENT,
                                      POSITION_SWAP, POSITION_PROFIT };
enum ENUM_POSITION_PROPERTY_STRING  { POSITION_SYMBOL, POSITION_COMMENT, POSITION_EXTERNAL_ID };

enum ENUM_ORDER_PROPERTY_INTEGER { ORDER_TICKET, ORDER_TIME_SETUP, ORDER_TYPE, ORDER_STATE, ORDER_TIME_EXPIRATION,
                                   ORDER_TIME_DONE, ORDER_TYPE_FILLING, ORDER_TYPE_TIME, ORDER_MAGIC, ORDER_REASON,
                                   ORDER_POSITION_ID, ORDER_POSITION_BY_ID };
enum ENUM_ORDER_PROPERTY_DOUBLE  { ORDER_VOLUME_INITIAL, ORDER_VOLUME_CURRENT, ORDER_PRICE_OPEN, ORDER_SL, ORDER_TP,
                                   ORDER_PRICE_CURRENT, ORDER_PRICE_STOPLIMIT };
enum ENUM_ORDER_PROPERTY_STRING  { ORDER_SYMBOL, ORDER_COMMENT, ORDER_EXTERNAL_ID };

enum ENUM_DEAL_PROPERTY_INTEGER { DEAL_TICKET, DEAL_ORDER, DEAL_TIME, DEAL_TIME_MSC, DEAL_TYPE, DEAL_ENTRY, DEAL_MAGIC,
                                  DEAL_REASON, DEAL_POSITION_ID };
enum ENUM_DEAL_PROPERTY_DOUBLE  { DEAL_VOLUME, DEAL_PRICE, DEAL_COMMISSION, DEAL_SWAP, DEAL_PROFIT, DEAL_FEE, DEAL_SL, DEAL_TP };
enum ENUM_DEAL_PROPERTY_STRING  { DEAL_SYMBOL, DEAL_COMMENT, DEAL_EXTERNAL_ID };

enum ENUM_MQL_INFO_INTEGER { MQL_TESTER, MQL_OPTIMIZATION, MQL_VISUAL_MODE, MQL_TRADE_ALLOWED };
enum ENUM_MQL_INFO_STRING  { MQL_PROGRAM_NAME, MQL_PROGRAM_PATH };
enum ENUM_TERMINAL_INFO_INTEGER { TERMINAL_CONNECTED, TERMINAL_TRADE_ALLOWED };
enum ENUM_FILE_PROPERTY_INTEGER { FILE_EXISTS, FILE_CREATE_DATE, FILE_MODIFY_DATE, FILE_ACCESS_DATE, FILE_SIZE };
enum ENUM_CHART_PROPERTY_STRING { CHART_COMMENT, CHART_EXPERT_NAME, CHART_SCRIPT_NAME };
enum ENUM_STATISTICS { STAT_PROFIT, STAT_TRADES, STAT_PROFIT_FACTOR, STAT_RECOVERY_FACTOR };

// ---------------------------------------------------------------- strutture MQL5
struct MqlDateTime { int year, mon, day, hour, min, sec, day_of_week, day_of_year; };
struct MqlTick { datetime time; double bid, ask, last; ulong volume; long time_msc; uint flags; double volume_real; };
struct MqlTradeRequest
{
   ENUM_TRADE_REQUEST_ACTIONS action; ulong magic; ulong order; string symbol; double volume; double price;
   double stoplimit; double sl; double tp; ulong deviation; ENUM_ORDER_TYPE type; ENUM_ORDER_TYPE_FILLING type_filling;
   ENUM_ORDER_TYPE_TIME type_time; datetime expiration; string comment; ulong position; ulong position_by;
};
struct MqlTradeResult { uint retcode; ulong deal; ulong order; double volume; double price; double bid; double ask;
                        string comment; uint request_id; int retcode_external; };
struct MqlTradeCheckResult { uint retcode; double balance, equity, profit, margin, margin_free, margin_level; string comment; };
struct MqlTradeTransaction { ulong deal; ulong order; string symbol; ENUM_TRADE_TRANSACTION_TYPE type; ENUM_ORDER_TYPE order_type;
                             ENUM_DEAL_TYPE deal_type; double price, price_sl, price_tp, volume; ulong position, position_by; };
struct MqlCalendarValue { ulong id; ulong event_id; datetime time; datetime period; int revision; long actual_value,
                          prev_value, revised_prev_value, forecast_value; int impact_type; };
struct MqlCalendarEvent { ulong id; int type, sector, frequency, time_mode; ulong country_id; int unit;
                          ENUM_CALENDAR_EVENT_IMPORTANCE importance; int multiplier; uint digits; string source_url, event_code, name; };

// ---------------------------------------------------------------- funzioni generiche
template<class A, class B> auto MathMax(A a, B b) -> decltype(a + b);
template<class A, class B> auto MathMin(A a, B b) -> decltype(a + b);
double MathFloor(double); double MathRound(double); double MathAbs(double);
int MathRand(); void MathSrand(uint);
double NormalizeDouble(double, int);
template<class T> void ZeroMemory(T &v);
template<class T> int ArraySize(const std::vector<T> &a);
template<class T> int ArrayResize(std::vector<T> &a, int n, int reserve = 0);
template<class T> bool ArraySort(std::vector<T> &a);
template<class T> int ArrayMaximum(const std::vector<T> &a, int start = 0, int count = -1);
template<class T> int ArrayMinimum(const std::vector<T> &a, int start = 0, int count = -1);
template<class T> bool ArraySetAsSeries(std::vector<T> &a, bool flag);

template<class... A> void Print(const A &...);
template<class... A> void Alert(const A &...);
template<class... A> void Comment(const A &...);
template<class... A> string StringFormat(const string &fmt, const A &...);
template<class... A> void PrintFormat(const string &fmt, const A &...);

int    StringFind(const string &s, const string &sub, int start = 0);
string StringSubstr(const string &s, int start, int length = -1);
int    StringLen(const string &s);
int    StringReplace(string &s, const string &find, const string &rep);
int    StringSplit(const string &s, ushort sep, std::vector<string> &out);
int    StringTrimLeft(string &s);
int    StringTrimRight(string &s);
bool   StringToUpper(string &s);
bool   StringToLower(string &s);
long   StringToInteger(const string &s);
double StringToDouble(const string &s);
datetime StringToTime(const string &s);
ushort StringGetCharacter(const string &s, int pos);
string IntegerToString(long v, int len = 0, ushort fill = ' ');
string DoubleToString(double v, int digits = 8);
string TimeToString(datetime t, int mode = TIME_DATE | TIME_MINUTES);

datetime TimeCurrent(); datetime TimeTradeServer(); datetime TimeGMT(); datetime TimeLocal();
bool TimeToStruct(datetime t, MqlDateTime &dt);
datetime StructToTime(MqlDateTime &dt);
uint GetTickCount(); ulong GetTickCount64(); void Sleep(int ms);
int GetLastError();
bool EventSetTimer(int seconds); void EventKillTimer();
bool SendNotification(const string &text);
int  MQLInfoInteger(ENUM_MQL_INFO_INTEGER p);
string MQLInfoString(ENUM_MQL_INFO_STRING p);
int  TerminalInfoInteger(ENUM_TERMINAL_INFO_INTEGER p);
double TesterStatistics(ENUM_STATISTICS s);
long ChartFirst(); long ChartNext(long id); long ChartID();
string ChartSymbol(long id = 0);
string ChartGetString(long id, ENUM_CHART_PROPERTY_STRING p, int sub = 0);

// ---------------------------------------------------------------- conto, simbolo, indicatori
long   AccountInfoInteger(ENUM_ACCOUNT_INFO_INTEGER p);
double AccountInfoDouble(ENUM_ACCOUNT_INFO_DOUBLE p);
string AccountInfoString(ENUM_ACCOUNT_INFO_STRING p);
double SymbolInfoDouble(const string &s, ENUM_SYMBOL_INFO_DOUBLE p);
long   SymbolInfoInteger(const string &s, ENUM_SYMBOL_INFO_INTEGER p);
bool   SymbolInfoTick(const string &s, MqlTick &t);
bool   SymbolInfoSessionTrade(const string &s, ENUM_DAY_OF_WEEK d, uint idx, datetime &from, datetime &to);
int iMA(const string &s, ENUM_TIMEFRAMES tf, int period, int shift, ENUM_MA_METHOD m, ENUM_APPLIED_PRICE p);
int iRSI(const string &s, ENUM_TIMEFRAMES tf, int period, ENUM_APPLIED_PRICE p);
int iATR(const string &s, ENUM_TIMEFRAMES tf, int period);
int iADX(const string &s, ENUM_TIMEFRAMES tf, int period);
bool IndicatorRelease(int h);
int CopyBuffer(int h, int buffer, int start, int count, std::vector<double> &out);
int CopyHigh(const string &s, ENUM_TIMEFRAMES tf, datetime start, datetime stop, std::vector<double> &out);
int CopyLow(const string &s, ENUM_TIMEFRAMES tf, datetime start, datetime stop, std::vector<double> &out);
double iClose(const string &s, ENUM_TIMEFRAMES tf, int shift);
double iOpen(const string &s, ENUM_TIMEFRAMES tf, int shift);
double iHigh(const string &s, ENUM_TIMEFRAMES tf, int shift);
double iLow(const string &s, ENUM_TIMEFRAMES tf, int shift);
datetime iTime(const string &s, ENUM_TIMEFRAMES tf, int shift);

// ---------------------------------------------------------------- trading e storico
bool OrderCalcProfit(ENUM_ORDER_TYPE t, const string &s, double vol, double open, double close, double &profit);
bool OrderCalcMargin(ENUM_ORDER_TYPE t, const string &s, double vol, double price, double &margin);
bool OrderCheck(MqlTradeRequest &r, MqlTradeCheckResult &c);
bool OrderSend(MqlTradeRequest &r, MqlTradeResult &res);
int   PositionsTotal(); ulong PositionGetTicket(int i); bool PositionSelectByTicket(ulong t);
long   PositionGetInteger(ENUM_POSITION_PROPERTY_INTEGER p);
double PositionGetDouble(ENUM_POSITION_PROPERTY_DOUBLE p);
string PositionGetString(ENUM_POSITION_PROPERTY_STRING p);
int   OrdersTotal(); ulong OrderGetTicket(int i); bool OrderSelect(ulong t);
long   OrderGetInteger(ENUM_ORDER_PROPERTY_INTEGER p);
double OrderGetDouble(ENUM_ORDER_PROPERTY_DOUBLE p);
string OrderGetString(ENUM_ORDER_PROPERTY_STRING p);
bool HistorySelect(datetime from, datetime to);
bool HistorySelectByPosition(long id);
int  HistoryDealsTotal(); ulong HistoryDealGetTicket(int i); bool HistoryDealSelect(ulong t);
long   HistoryDealGetInteger(ulong t, ENUM_DEAL_PROPERTY_INTEGER p);
double HistoryDealGetDouble(ulong t, ENUM_DEAL_PROPERTY_DOUBLE p);
string HistoryDealGetString(ulong t, ENUM_DEAL_PROPERTY_STRING p);
int  HistoryOrdersTotal(); ulong HistoryOrderGetTicket(int i); bool HistoryOrderSelect(ulong t);
long   HistoryOrderGetInteger(ulong t, ENUM_ORDER_PROPERTY_INTEGER p);
double HistoryOrderGetDouble(ulong t, ENUM_ORDER_PROPERTY_DOUBLE p);
string HistoryOrderGetString(ulong t, ENUM_ORDER_PROPERTY_STRING p);

// ---------------------------------------------------------------- variabili globali e file
bool     GlobalVariableCheck(const string &n);
double   GlobalVariableGet(const string &n);
datetime GlobalVariableSet(const string &n, double v);
bool     GlobalVariableDel(const string &n);
bool     GlobalVariableTemp(const string &n);
bool     GlobalVariableSetOnCondition(const string &n, double v, double check);
int      GlobalVariablesTotal();
string   GlobalVariableName(int i);
void     GlobalVariablesFlush();
int    FileOpen(const string &name, int flags, short delim = '\t', uint codepage = 0);
void   FileClose(int h);
bool   FileIsEnding(int h);
string FileReadString(int h, int len = -1);
uint   FileWriteString(int h, const string &s, int len = -1);
bool   FileDelete(const string &name, int common = 0);
bool   FileMove(const string &src, int common, const string &dst, int mode);
bool   FileIsExist(const string &name, int common = 0);
long   FileGetInteger(const string &name, ENUM_FILE_PROPERTY_INTEGER p, bool common = false);

// ---------------------------------------------------------------- calendario
bool CalendarValueHistory(std::vector<MqlCalendarValue> &v, datetime from, datetime to, const char *country = nullptr,
                          const string &currency = "");
bool CalendarEventById(ulong id, MqlCalendarEvent &e);

// ---------------------------------------------------------------- Trade\Trade.mqh (sottoinsieme usato)
class CTrade
{
public:
   void SetExpertMagicNumber(ulong m);
   void SetDeviationInPoints(ulong d);
   bool SetTypeFillingBySymbol(const string &s);
   void SetAsyncMode(bool a);
   bool PositionClose(ulong ticket, ulong deviation = (ulong)-1);
   bool PositionModify(ulong ticket, double sl, double tp);
   bool OrderDelete(ulong ticket);
   uint ResultRetcode() const;
   string ResultRetcodeDescription() const;
};
