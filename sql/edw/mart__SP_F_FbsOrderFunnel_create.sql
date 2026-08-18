CREATE OR ALTER PROCEDURE mart.SP_F_FbsOrderFunnel
    @step INT = -90
AS
SET NOCOUNT ON
SET TRANSACTION ISOLATION LEVEL READ COMMITTED

DECLARE @date DATE = GETDATE()
DECLARE @floor DATE = '2025-01-01'

DELETE mart.F_FbsOrderFunnel
WHERE [дата заказа] >= DATEADD(dd, @step, @date) OR [дата заказа] < @floor

INSERT INTO mart.F_FbsOrderFunnel
SELECT * FROM mart.VF_FbsOrderFunnel
WHERE [дата заказа] >= DATEADD(dd, @step, @date) AND [дата заказа] >= @floor
GO
