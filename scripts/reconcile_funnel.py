# -*- coding: utf-8 -*-
"""
Сверка воронки заказов ИМ/FBS между DWH и EDW (Этап 6 плана - параллельный прогон).

Запускать ежедневно в течение 2 недель параллельного прогона; результат - отчёт
в scripts/reconcile_reports/ с разбивкой по дню и уровню воронки, порог 0.5%
(расхождения выше порога помечаются как ТРЕБУЕТ ВНИМАНИЯ).

Использование:
    python reconcile_funnel.py [--days N] [--out PATH]

По умолчанию сверяет последние 7 полных дней (не считая сегодня, т.к. данные
за текущий день ещё грузятся частично).
"""
import argparse
import datetime
import os
import pyodbc

THRESHOLD_PCT = 0.5  # % - выше считается расхождением, требующим разбора

DWH_CONN = ("DRIVER={ODBC Driver 17 for SQL Server};SERVER=olap;DATABASE=DWH;"
            "Trusted_Connection=yes;TrustServerCertificate=yes")
EDW_CONN = ("DRIVER={ODBC Driver 17 for SQL Server};SERVER=olap;DATABASE=EDW;"
            "Trusted_Connection=yes;TrustServerCertificate=yes")

IM_DWH_SQL = """
SELECT CAST([дата события] AS date) AS dt, [lvl], COUNT(*) AS cnt,
       SUM([кол-во]) AS qty, SUM([сумма BYN]) AS amt_byn
FROM dbo.[ВоронкаЗаказовИМtabular]
WHERE [дата события] >= ? AND [дата события] < ?
GROUP BY CAST([дата события] AS date), [lvl]
"""

IM_EDW_SQL = """
SELECT CAST([дата события] AS date) AS dt, lvl, COUNT(*) AS cnt,
       SUM([кол-во]) AS qty, SUM([сумма BYN]) AS amt_byn
FROM mart.F_EcommerceOrderFunnel
WHERE [дата события] >= ? AND [дата события] < ? AND lvl <> 0
GROUP BY CAST([дата события] AS date), lvl
"""

FBS_EDW_SQL = """
SELECT CAST([дата события] AS date) AS dt, lvl, [маркетплейс], COUNT(*) AS cnt,
       SUM([кол-во]) AS qty, SUM([сумма BYN]) AS amt_byn
FROM mart.F_FbsOrderFunnel
WHERE [дата события] >= ? AND [дата события] < ?
GROUP BY CAST([дата события] AS date), lvl, [маркетплейс]
"""


def fetch(conn_str, sql, d1, d2):
    cn = pyodbc.connect(conn_str)
    cur = cn.cursor()
    cur.execute(sql, d1, d2)
    cols = [c[0] for c in cur.description]
    rows = [dict(zip(cols, r)) for r in cur.fetchall()]
    cn.close()
    return rows


def pct_diff(a, b):
    a = float(a or 0)
    b = float(b or 0)
    if a == 0 and b == 0:
        return 0.0
    base = max(abs(a), abs(b), 1e-9)
    return abs(a - b) / base * 100.0


def compare_im(d1, d2):
    dwh = {(r['dt'], r['lvl']): r for r in fetch(DWH_CONN, IM_DWH_SQL, d1, d2)}
    edw = {(r['dt'], r['lvl']): r for r in fetch(EDW_CONN, IM_EDW_SQL, d1, d2)}
    keys = sorted(set(dwh) | set(edw))
    lines = []
    lines.append("=" * 100)
    lines.append("ВОРОНКА ИМ: DWH.dbo.ВоронкаЗаказовИМtabular vs EDW.mart.F_EcommerceOrderFunnel")
    lines.append("=" * 100)
    lines.append(f"{'дата':<12}{'lvl':>5}{'cnt DWH':>10}{'cnt EDW':>10}{'d%':>8}"
                  f"{'qty DWH':>10}{'qty EDW':>10}{'d%':>8}{'amt DWH':>14}{'amt EDW':>14}{'d%':>8}  флаг")
    flagged = 0
    for dt, lvl in keys:
        a = dwh.get((dt, lvl), {})
        b = edw.get((dt, lvl), {})
        d_cnt = pct_diff(a.get('cnt'), b.get('cnt'))
        d_qty = pct_diff(a.get('qty'), b.get('qty'))
        d_amt = pct_diff(a.get('amt_byn'), b.get('amt_byn'))
        flag = "<-- ТРЕБУЕТ ВНИМАНИЯ" if max(d_cnt, d_qty, d_amt) > THRESHOLD_PCT else ""
        if flag:
            flagged += 1
        lines.append(
            f"{str(dt):<12}{lvl:>5}{a.get('cnt', 0):>10}{b.get('cnt', 0):>10}{d_cnt:>7.2f}%"
            f"{a.get('qty', 0):>10}{b.get('qty', 0):>10}{d_qty:>7.2f}%"
            f"{a.get('amt_byn', 0):>14.2f}{b.get('amt_byn', 0):>14.2f}{d_amt:>7.2f}%  {flag}")
    lines.append(f"\nВсего строк сравнения: {len(keys)}; помечено флагом: {flagged}")
    return lines


def compare_fbs(d1, d2):
    edw = fetch(EDW_CONN, FBS_EDW_SQL, d1, d2)
    lines = []
    lines.append("=" * 100)
    lines.append("ВОРОНКА FBS (EDW.mart.F_FbsOrderFunnel) - объёмы по дням/уровням/маркетплейсам")
    lines.append("НЕТ единого источника-эталона в DWH (FBS-таблица DWH заморожена на 2026-04-06,")
    lines.append("покрывает только Kaspi) - контроль по объёмам day-over-day, без построчной сверки.")
    lines.append("=" * 100)
    lines.append(f"{'дата':<12}{'lvl':>5}{'маркетплейс':<12}{'cnt':>10}{'qty':>10}{'amt BYN':>14}")
    for r in sorted(edw, key=lambda x: (x['dt'], x['lvl'], x['маркетплейс'] or '')):
        lines.append(f"{str(r['dt']):<12}{r['lvl']:>5}{(r['маркетплейс'] or ''):<12}"
                      f"{r['cnt']:>10}{r['qty'] or 0:>10}{r['amt_byn'] or 0:>14.2f}")
    return lines


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--days', type=int, default=7)
    ap.add_argument('--out', default=None)
    args = ap.parse_args()

    d2 = datetime.date.today()  # исключительно (< d2), т.е. сегодняшний неполный день не берём
    d1 = d2 - datetime.timedelta(days=args.days)

    out_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'reconcile_reports')
    os.makedirs(out_dir, exist_ok=True)
    out_path = args.out or os.path.join(out_dir, f"reconcile_{d2.isoformat()}.txt")

    lines = [f"Сверка воронки заказов: {d1} .. {d2} (исключая сегодня)", ""]
    lines += compare_im(d1, d2)
    lines.append("")
    lines += compare_fbs(d1, d2)

    text = '\r\n'.join(lines)
    with open(out_path, 'w', encoding='utf-8', newline='') as f:
        f.write(text)
    print(f"Отчёт сохранён: {out_path}")


if __name__ == '__main__':
    main()
