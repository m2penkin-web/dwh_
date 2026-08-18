-- Аналог DWH.dbo.v_traffic (блок "0-На Сайте" воронки), но проще:
-- в stg.YAM_WebTraffic дневная гранулярность (Период='day') покрывает весь период
-- 2024-01-01..текущая дата без пробелов, поэтому легаси-логика DWH (спред недели по 7 дням
-- до 2025-08-11) здесь не нужна — просто берём дневные строки.
-- Источник='Appmetrica' -> канал 'Mobile_app' (мобильное приложение), иначе -> 'new' (сайт),
-- как в DWH.

CREATE OR ALTER VIEW core.VF_WebTraffic
AS
SELECT
    t.[Источник трафика (2 уровня)] AS traffic_source,
    t.[Посетители]                  AS visitors,
    t.[Визиты]                      AS visits,
    t.[Отказы]                      AS bounces,
    t.[Отказы, %]                   AS bounce_rate_pct,
    t.[Транзакции]                  AS transactions,
    t.[Конверсия, %]                AS conversion_rate_pct,
    CASE WHEN t.[Источник] = 'Appmetrica' THEN 'Mobile_app' ELSE 'new' END AS channel,
    CAST(t.[Дата] AS date)          AS event_date,
    CASE t.[Страна]
        WHEN N'Беларусь'   THEN 'BY'
        WHEN N'Россия'     THEN 'RU'
        WHEN N'Казахстан'  THEN 'KZ'
        WHEN N'Узбекистан' THEN 'UZ'
        ELSE NULL
    END AS country,
    N'0-На Сайте' AS funnel_step
FROM stg.YAM_WebTraffic t
WHERE t.[Период] = 'day'
GO
