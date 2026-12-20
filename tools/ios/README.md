# 送 TestFlight：多米要親手做的三件事

打包在 GitHub 的雲端 Mac 上跑，流程在 `.github/workflows/ios.yml`，跟折線雞同一套，不用自己的 Mac。下面三件要登入 Apple 或碰到金鑰，只有你能做。

## 一、登記 App ID

1. 開 https://developer.apple.com/account/resources/identifiers/list ，按「+」，選 App IDs、App。
2. Description 填 `Homerun Heroes`。
3. Bundle ID 選 Explicit，填 `org.domyweb.baseballheroes`。送出第一版之後不能改。
4. Capabilities 不用勾，Continue、Register。

## 二、在 App Store Connect 建 app 記錄

1. 開 https://appstoreconnect.apple.com/apps ，按「+」、New App，勾 iOS。
2. Name 填 `全壘打英雄`，被用掉了就換一個，上架前還能改。
3. Primary Language 選 Chinese (Traditional)，Bundle ID 選 `org.domyweb.baseballheroes`。
4. SKU 填 `baseball-ios`，User Access 選 Full Access，Create。
5. 類別選遊戲，不要勾兒童類別。

## 三、放六個 secrets

在終端機跑 `bash .secrets/put_secrets.sh`，它會從你電腦上原本的簽章資料夾讀檔，直接放進 GitHub，畫面上不會印出內容。這支腳本不進版本庫。

要放的是 `APPLE_DIST_P12_BASE64`、`APPLE_DIST_P12_PASSWORD`、`APPLE_TEAM_ID`、`ASC_KEY_P8_BASE64`、`ASC_KEY_ID`、`ASC_ISSUER_ID`。

## 之後每出一版

1. 改 `testflight_notes.txt` 的測試說明，提交。
2. 跑 `bash tools/ios/publish.sh "這版改了什麼" tf-1`。標籤下一版用 tf-2，不能重複。

不要直接 `git push` 到公開 repo：這台電腦的歷史裡有不能公開的音檔。發布腳本只放打包要用的檔案，音檔先加密，直接推會被 `.githooks/pre-push` 擋下。解音檔的密碼在 `.secrets/audio.key`，GitHub 的 `AUDIO_KEY` 是同一個，由 Claude 放。

版號在 `export_presets.cfg` 的 `short_version`。遊戲不再用的素材列在 `publish.sh` 的 `SKIP`，不會發布出去。

上架前把 `features/ads/ads_player.gd` 的兩個測試廣告編號，和 AdMob App ID（`project.godot` 的 `admob/general/ios/app_id`，現在沒寫，用的是 Google 的測試編號）換成你的。
