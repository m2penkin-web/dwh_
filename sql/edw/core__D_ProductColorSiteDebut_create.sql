-- Временное решение для признака "новый товар" (Этап 1.5 плана), до появления
-- постоянного источника остатков сайта (raw.BX_SiteStockDaily). Кросс-БД расчёт
-- первого появления цветомодели на сайте по DWH.fact.bx_tmp_ost (187.7 млн строк,
-- та же инстанс "olap", поэтому обращение по трёхчастному имени работает напрямую).

CREATE TABLE core.D_ProductColorSiteDebut (
    model_id       int      NOT NULL,
    color_id       bigint   NOT NULL,
    first_seen_date date    NOT NULL,
    load_datetime  datetime NOT NULL
);
GO

CREATE UNIQUE CLUSTERED INDEX IX_D_ProductColorSiteDebut
    ON core.D_ProductColorSiteDebut (model_id, color_id);
GO
