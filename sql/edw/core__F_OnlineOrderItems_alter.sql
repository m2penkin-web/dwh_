-- Добавление колонок, необходимых для правил количества воронки заказов
-- (соответствуют raw.FOX_OnlineOrderItems.count / count_zak / first_price,
-- которые сейчас не переносятся в core-слой).

ALTER TABLE core.F_OnlineOrderItems ADD
    [count]      int   NULL,
    count_zak    int   NULL,
    first_price  money NULL;
GO

ALTER TABLE core.F_FbsOrderItems ADD
    [count]      int   NULL,
    count_zak    int   NULL,
    first_price  money NULL;
GO
