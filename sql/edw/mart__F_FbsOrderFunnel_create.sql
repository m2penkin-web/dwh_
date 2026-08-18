DROP TABLE IF EXISTS mart.F_FbsOrderFunnel;
GO

SELECT TOP (0) * INTO mart.F_FbsOrderFunnel FROM mart.VF_FbsOrderFunnel;
GO

CREATE CLUSTERED INDEX IX_F_FbsOrderFunnel_order_lvl
    ON mart.F_FbsOrderFunnel ([дата заказа], lvl);
GO
