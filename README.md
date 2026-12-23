# 萬物圖鑑 Omnidex

拍下身邊的任何東西，喚醒住在裡面的物靈。AI 會替牠取名、寫圖鑑、畫插圖，你可以養成、進化、送給好友，再帶去對戰。

[![預告片](docs/media/trailer.jpg)](docs/media/trailer.mp4)

[看 51 秒預告片](https://youtu.be/4eGuWDHa_4c)　[看 3 分鐘操作影片，照 7 項功能示範](https://youtu.be/Xoa9lHrJVIU)　[讀開發過程的文章](https://medium.com/p/50a8c0cabee1)

| 拍下來 | 帶去打架 | 打完摸摸牠 | 三隻變一隻 |
|---|---|---|---|
| ![捕捉](docs/gif/capture.gif) | ![對戰](docs/gif/battle.gif) | ![陪伴](docs/gif/partner.gif) | ![進化](docs/gif/evolve.gif) |

## 拉下來就能跑

需要 Xcode 26 以上、iOS 26 以上。

```bash
git clone https://github.com/wei0731-95/Omnidex.git
open Omnidex/Omnidex.xcodeproj
```

1. 等 Xcode 左下角的套件下載完（Firebase 比較大，第一次要幾分鐘，**請先在有網路的地方做完**）。
2. 上方選擇你的 iPhone 或模擬器，按 ▶︎。
3. 裝到實機時，Xcode 要登入原本的 Apple ID。第一次開啟如果被擋，到 iPhone 的「設定 → 一般 → VPN 與裝置管理」信任開發者。

已經拉過的話，更新只要 `git pull`。專案檔和 Firebase 設定都在 repo 裡，不用另外執行 XcodeGen。

### 用哪一台展示

| | 實機 | 模擬器 |
|---|---|---|
| 相機拍照、辨識物品、去背 | ✅ | ❌ 沒有相機，只能從相簿選，會被當成「神秘物品」 |
| 觸覺回饋 | ✅ | ❌ |
| AI 命名、博士聊天、AI 插圖 | 需要支援 Apple Intelligence 的機型，並已開啟 | 看 Mac 是否支援，不支援時改用預設文字 |
| 其他功能 | ✅ | ✅ |

## Demo 順序（約 5 分鐘）

1. **登入**：註冊或登入 Email 帳號。沒有網路就按「先用離線模式試玩」。
2. **載入示範資料**：「我的 → 示範資料 → 一鍵載入」，馬上有 8 隻物靈、戰報和捕獲地點。
3. **捕捉**：按中間的金色相機拍一個杯子或鞋子，看辨識、鑑定、揭曉。
4. **圖鑑**：點開卡片，翻面看原照片，看技能標籤。
5. **夥伴時光**：點圖鑑最上面的夥伴卡，摸摸牠、餵糖果，看好感度和升級演出。
6. **博士**：問「我有哪些火屬性的物靈？」，AI 會真的去查你的圖鑑。
7. **對戰**：挑戰阿哲。長按招式看說明，試試換人，能量集滿放必殺技。
8. **背包內鬥**：讓自己的物靈打淘汰賽，押冠軍。
9. **我的**：統計圖表、捕獲地圖、成就。
10. **其他**：把系統語言切成英文或日文；到主畫面加入小工具。

> 備案：展示前先在同一台裝置上完整走過一遍。現場網路不穩時，用離線模式加示範資料也能展示大部分功能。

## 老師的要求用在哪裡

依據：彼得潘〈#261 大學的 SwiftUI iOS App 課程期末專題（資工系）〉。逐項的程式行號在 [作業需求對照.md](作業需求對照.md)。

| # | 要求 | 用在哪裡 | 主要檔案 |
|---|---|---|---|
| 1 | AI 功能 | Apple Foundation Models：物靈命名與描述、博士聊天（會用工具查圖鑑）、AI 戰報。另外還有 Image Playground 插圖、Vision 辨識與去背 | `MonsterGenerator.swift`、`DoctorService.swift`、`ArtGenerator.swift`、`VisionService.swift` |
| 2 | 登入功能 | Firebase Auth 的 Email 註冊、登入、忘記密碼、登出 | `CloudService.swift`、`AuthView.swift` |
| 3 | SwiftData | 物靈、任務、戰報、好友共 4 個 `@Model`，每個帳號一份資料庫 | `Monster.swift`、`GameRecords.swift` |
| 4 | TipKit | 5 個操作提示：首次捕捉、翻面、送卡、防守隊伍、問博士 | `Tips.swift` |
| 5 | SPM 第三方套件 | Pow、ConfettiSwiftUI、Lottie、Vortex、Inferno、Glur、Firebase | `project.yml` |
| 6 | 多國語言 | 繁中、英文、日文，連 AI 產生的內容也會跟著語言 | `Localizable.xcstrings` |
| 7 | 其他特別功能 | Firestore 好友與非同步對戰、Widget、Swift Charts、MapKit、天氣、Metal 著色器、Core Haptics | `CloudService.swift`、`OmnidexWidget/`、`ProfileView.swift` |

## 選用：用自己的顯卡畫物靈

![照片轉成物靈的三種程度](docs/photo-to-spirit.jpg)

在「我的 → 顯卡插圖」打開開關，填上家裡電腦的位址，拍到的物品就會由那台電腦的 ComfyUI 畫成物靈。最左邊是輸入的圖，往右依序越來越像物靈（這三張輸入圖是用 AI 生的示範圖，不是實拍）。

- 電腦要先開著 ComfyUI（啟動時加 `--listen 0.0.0.0`），並裝好 Z-Image 或 SDXL 模型。
- 手機要在同一個 Wi‑Fi；在外面要用 Tailscale。
- 沒開或連不到時，會自動用原本的方式出圖，不影響展示。

## 專案結構

```
Omnidex/App        App 進入點與狀態
Omnidex/Engine     規則：對戰、稀有度、任務、內鬥（純邏輯，有單元測試）
Omnidex/Services   AI、雲端、天氣、音效、觸覺
Omnidex/Views      畫面
OmnidexWidget      主畫面小工具
OmnidexTests       單元測試（⌘U）
docs               介紹網頁、預告片、GIF
宣傳素材            操作影片、上架宣傳圖、文章封面與草稿
Firebase           Firestore 規則
tools              生圖與匯入素材的腳本
```

改了 `project.yml` 或新增檔案後，才需要執行 `xcodegen generate`。改了 `docs/index.html` 的文字後，要重跑 `tools/site_fonts.sh`（網頁字型只留用到的字）。

## 授權

- 字型：源泉圓體、霞鶩文楷、jf 粉圓（SIL Open Font License 1.1）。
- 預告片音樂：Determined Pursuit，Emma_MA；操作影片音樂：Adventurer's Path，Vitalezzz（都是 CC0，[OpenGameArt](https://opengameart.org)）。音效是 App 自己合成的。
- 宣傳素材裡的實物照片：[WordPress Photo Directory](https://wordpress.org/photos/)（CC0）。
- 物靈插圖：內建的以 Gemini 和 Z-Image 生成；示範影片裡的「啜杯」由 Image Playground 生成。

影片和 GIF 錄自 iOS 模擬器。模擬器沒有相機，拍照那段用一張馬克杯照片代替鏡頭畫面，畫面上的地點也是模擬的，辨識、去背、取名和插圖的結果是事先在 Mac 上跑出來的。
