# 藍牙雷達（附近藍牙裝置偵測 App）

一支 Android App（Flutter 寫成，之後也能編給 iPhone），會持續掃描附近正在廣播的藍牙低功耗 (BLE) 裝置，並依訊號強度估算距離。

## 功能

- 即時列出附近藍牙裝置：名稱、裝置位址、訊號強度 (dBm)
- 估算距離：「非常近 (<1m)／近 (1–3m)／中等 (3–8m)／遠 (>8m)」，加上約略公尺數
- 雷達畫面：越靠近中心越近。**藍牙只能估距離、無法判斷方向**，所以點的角度只是固定排列，不是真實方位
- 沒有名稱的裝置會依製造商代碼顯示品牌（Apple、Samsung、Google…）
- 依訊號強度排序，15 秒沒收到訊號的裝置自動移除
- 可篩選「只看有名稱的裝置」

## 距離準確度

距離是用訊號強度推算的（對數距離路徑損耗公式，參考值：1 公尺 = -59 dBm、衰減係數 2.5，見 `lib/distance.dart`）。
牆壁、人體、手機放口袋都會讓訊號變弱，所以誤差常有好幾公尺。用來判斷「在不在附近、越走越近還是越遠」很有用，但不能當精準定位。

想找某台裝置時：看著它的數字走動，dBm 往 -40 靠近、距離變小，就是走對方向了。

## 安裝到 Android 手機

### 方法一：直接安裝 APK（最簡單）
1. 把 `app-release.apk` 傳到手機（LINE、Google 雲端硬碟、USB 都可以）
2. 在手機上點開它，系統會問是否允許「安裝不明來源的應用程式」，允許即可
3. 第一次開啟時允許「附近的裝置」權限（Android 11 以下會問「位置」權限，並要開啟定位服務）

### 方法二：自己用電腦編譯
1. 安裝 [Flutter](https://docs.flutter.dev/get-started/install) 和 Android Studio
2. 手機開啟「開發人員選項 → USB 偵錯」，用 USB 接上電腦
3. 在這個資料夾執行：
   ```
   flutter pub get
   flutter run --release
   ```
   或執行 `flutter build apk --release`，APK 會在 `build/app/outputs/flutter-apk/app-release.apk`

### 方法三：用 GitHub 自動編譯
把這個資料夾推到 GitHub，`.github/workflows/build-apk.yml` 會自動編譯，完成後到倉庫的 Releases 頁面下載最新的 `app-release.apk`（手機瀏覽器登入 GitHub 也能直接下載安裝）。

## 限制

- 只會看到「正在廣播」的 BLE 裝置。已連線中的耳機、舊式（傳統藍牙）裝置可能不會出現。
- iPhone、AirTag 等 Apple 裝置會定期更換隨機位址，同一台裝置可能出現成好幾筆。
- 本 App 只顯示附近正在公開廣播的裝置，請勿用來追蹤他人。
