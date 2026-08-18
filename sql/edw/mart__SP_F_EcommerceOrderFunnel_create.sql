-- Загрузка mart.F_EcommerceOrderFunnel из mart.VF_EcommerceOrderFunnel (инкремент по
-- окну последних @step дней, аналогично core-слою). Блок веб-трафика (lvl=0) грузится
-- в общем потоке - его "дата заказа"="дата события" (дата трафика), поэтому окно
-- применяется единообразно.

CREATE OR ALTER PROCEDURE mart.SP_F_EcommerceOrderFunnel
    @step INT = -90
AS
SET NOCOUNT ON
SET TRANSACTION ISOLATION LEVEL READ COMMITTED

DECLARE @date DATE = GETDATE()
DECLARE @floor DATE = '2025-01-01'

DELETE mart.F_EcommerceOrderFunnel
WHERE [дата заказа] >= DATEADD(dd, @step, @date) OR [дата заказа] < @floor

INSERT INTO mart.F_EcommerceOrderFunnel
SELECT * FROM mart.VF_EcommerceOrderFunnel
WHERE [дата заказа] >= DATEADD(dd, @step, @date) AND [дата заказа] >= @floor
GO
