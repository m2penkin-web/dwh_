-- Инкрементальная загрузка core.F_OnlineOrderStatusHistory из raw.FOX_OnlineOrderStatusHistory.
-- Паттерн — как у core.SP_F_OnlineOrders: delete+insert окна последних @step дней
-- по собственной дате события (а не по дате заказа).

CREATE PROCEDURE core.SP_F_OnlineOrderStatusHistory
    @step INT = -90
AS
SET NOCOUNT ON
SET TRANSACTION ISOLATION LEVEL READ COMMITTED

DECLARE @date DATE = GETDATE()

DELETE core.F_OnlineOrderStatusHistory
WHERE event_datetime >= DATEADD(dd, @step, @date)

INSERT INTO core.F_OnlineOrderStatusHistory (zakaz_id, [status], event_datetime, insert_datetime)
SELECT
    zakaz_id,
    CAST(LTRIM(RTRIM([status])) AS smallint),
    [date],
    GETDATE()
FROM raw.FOX_OnlineOrderStatusHistory
WHERE [date] >= DATEADD(dd, @step, @date)
AND LTRIM(RTRIM(ISNULL([status], ''))) <> ''
GO
