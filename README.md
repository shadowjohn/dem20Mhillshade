# dem20Mhillshade

桃園市 2025 版 20M DEM 產製灰階 hillshade 的可重跑流程。

## 目標

* 來源資料下載到 `data/raw/taoyuan/`。
* GDAL 中繼資料放在 `data/work/taoyuan/`。
* 最終成果保留在 repo 根目錄：
  * `taoyuan-hillshade.tif`
  * `taoyuan-hillshade-preview.png`
* 來源 zip 與中繼 GeoTIFF 不簽入版控，只追蹤設定、腳本、文件與桃園 hillshade 成品。

![桃園 hillshade 預覽](taoyuan-hillshade-preview.png)

## 資料來源

* TGOS：`2025 年版全臺灣 20 公尺網格數值地形模型 DTM 資料`
* 桃園市 DEM zip：`config/counties.json`
* 參考流程：[shadowjohn/dem20M_terrain](https://github.com/shadowjohn/dem20M_terrain)
* 3WA 筆記：[grd 20M 地形圖轉成 sqlite 可發圖資 與 tif 可轉 cesium 地形資料](https://3wa.tw/mypaper/?uid=shadow&mode=view&id=2661)
* 3WA 筆記：[dem 20 m RTree gdr 轉資料庫 可作 dem 地形高查詢](https://3wa.tw/mypaper/?uid=shadow&mode=view&id=2669)

來源座標系統為 `EPSG:3826`，也就是 `TWD97 / TM2 zone 121`。

## 必要工具

* PowerShell 7
* GDAL：目前使用 `C:\ms4w_MSSQL\GDAL`

先確認工具：

```powershell
& 'C:\ms4w_MSSQL\GDAL\gdalinfo.exe' --version
& 'C:\ms4w_MSSQL\GDAL\gdaldem.exe' --help
```

## 產製方式

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\make-taoyuan-hillshade.ps1
```

需要重建全部中繼與輸出時：

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\make-taoyuan-hillshade.ps1 -Force
```

## 產製流程

1. 讀取 `config/counties.json` 的桃園市 TGOS zip URL。
2. 下載 zip 到 `data/raw/taoyuan/`，並解壓到 `data/raw/taoyuan/extract/`。
3. 掃描 222 個 `.grd` DEM 來源檔。
4. 使用 `gdalwarp` 將每個 `.grd` 轉成 north-up GeoTIFF。
5. 若 GDAL 直接讀取稀疏 `.grd` 失敗，先補齊完整 XYZ 網格，缺值填 `-32768`，再轉成 GeoTIFF。
6. 使用 `gdalbuildvrt` 建立 `data/work/taoyuan/taoyuan-source.vrt`。
7. 使用 `gdaldem hillshade -multidirectional -compute_edges` 產出 `taoyuan-hillshade.tif`。
8. 使用 `gdal_translate` 產出 1200px 寬的 `taoyuan-hillshade-preview.png`。

目前 GDAL 版本是 `GDAL 2.4.0`。這版 `gdaldem` 不允許 `-multidirectional` 和 `-az` 同時使用，所以腳本採用 multidirectional hillshade 的預設光源設定。

## 輸出

`taoyuan-hillshade.tif`：

* 格式：GeoTIFF
* 尺寸：2601 x 3051
* Pixel size：20m
* 座標系統：`EPSG:3826`
* Band：Byte Gray
* NoData：0
* 壓縮：LZW

`taoyuan-hillshade-preview.png`：

* 1200px 寬預覽圖
* 用來快速確認 hillshade 視覺效果

## 驗證

```powershell
& 'C:\ms4w_MSSQL\GDAL\gdalinfo.exe' -stats .\taoyuan-hillshade.tif
git status --short --branch
```

已知輸出統計：

* Minimum：1
* Maximum：237
* Mean：約 170.77
* Valid percent：約 47.41
