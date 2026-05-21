# dem20Mhillshade History

## 2026-05-21 16:31 - 桃園市 hillshade SUCCESS

* 來源：TGOS `分幅_桃園市20MDEM(2025).zip`
* 來源大小：20,272,123 bytes
* DEM 來源檔：222 個 `.grd`
* GDAL：`GDAL 2.4.0, released 2018/12/14`
* 產製腳本：`make-taoyuan-hillshade.ps1`
* 輸出：`taoyuan-hillshade.tif`
* 預覽：`taoyuan-hillshade-preview.png`
* 結果：成功產出桃園市 multidirectional hillshade。

## 2026-05-21 16:35 - README 與自足流程整理

* 將流程改為此 repo 自帶 `config/counties.json`，不再依賴外部 clone 的 `dem20M_terrain`。
* 參考 `shadowjohn/dem20M_terrain` 的 README 結構補上目標、來源、工具、流程、輸出與驗證。
* 納入 3WA 筆記 `id=2661` 與 `id=2669` 作為 DEM `.grd` 轉檔、SQLite/RTree 查詢流程的背景參考。
* 保留來源 zip 與中繼成果在 `.gitignore`，僅簽入腳本、設定、文件與桃園 hillshade 成品。

## 2026-05-21 16:45 - 3WA 筆記草稿

* 依據本 repo 的桃園 DEM hillshade 產製流程，整理一篇可貼到 3WA 快寫筆記的文章。
* 內容包含 TGOS 來源、GDAL 工具、`.grd` 轉 north-up GeoTIFF、稀疏 XYZ fallback、VRT 合併、`gdaldem hillshade`、預覽 PNG 與驗證方式。
