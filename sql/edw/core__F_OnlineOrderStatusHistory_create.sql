-- Новая таблица: core.F_OnlineOrderStatusHistory
-- Аналог DWH.fact.www_zakaz_history — история переходов заказа по статусам.
-- Источник: raw.FOX_OnlineOrderStatusHistory (25.9 млн строк, status хранится как
-- nvarchar(40) с пробелами-заполнителями, требует TRIM+CAST).
-- Нужна для расчёта уровней воронки 2-7 и 99 (min(date) по конкретному статусу).

CREATE TABLE core.F_OnlineOrderStatusHistory (
    zakaz_id        int         NOT NULL,
    [status]        smallint    NOT NULL,
    event_datetime  datetime    NOT NULL,
    insert_datetime datetime    NOT NULL
);
GO

CREATE CLUSTERED INDEX IX_F_OnlineOrderStatusHistory_zakaz_status
    ON core.F_OnlineOrderStatusHistory (zakaz_id, [status]);
GO
