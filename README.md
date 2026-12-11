# MusicVolumeApp（GitHub Actions 雲端編譯版）

- `MusicVolumeApp/`：Swift 原始碼與 Assets（AppIcon 目前是佔位圖，上架前請換成自己的 1024×1024 PNG，不可有透明）
- `project.yml`：XcodeGen 專案設定（會在雲端產生 .xcodeproj，不需要 Mac）
- `.github/workflows/build-unsigned.yml`：產生未簽署 .ipa，用 Sideloadly / AltStore 安裝（免費）
- `.github/workflows/testflight.yml`：簽署並上傳 TestFlight（需付費開發者帳號與 3 個 Secrets）

使用前務必修改 `project.yml` 內的 `PRODUCT_BUNDLE_IDENTIFIER`。
