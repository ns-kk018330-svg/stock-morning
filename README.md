# stock-morning

毎朝、指定した銘柄の株価と過去1週間（5営業日）の推移を取得する Windows 用 PowerShell スクリプトです。

対象銘柄（`StockMorning.ps1` 冒頭で変更できます）

| コード | 銘柄 |
|---|---|
| 9434 | ソフトバンク |
| 6857 | アドバンテスト |
| 8035 | 東京エレクトロン |

## 使い方

```powershell
powershell -ExecutionPolicy Bypass -File .\StockMorning.ps1
```

- コンソールに現在値・前日比・週間騰落率と日ごとの終値を表示
- `stock_report.html` にカード形式のレポートを出力してブラウザで開く（`-NoOpen` で開かない）
- `stock_history.csv` に取得結果を追記

表示する営業日数はスクリプト内の `$Days` で変更できます。

## 毎朝の自動実行

```powershell
powershell -ExecutionPolicy Bypass -File .\Register-MorningTask.ps1 -Time 08:00
```

Windows タスクスケジューラに平日指定時刻のタスク `StockMorning` を登録します。解除は次のとおりです。

```powershell
Unregister-ScheduledTask -TaskName StockMorning -Confirm:$false
```

## 注意

株価データは Yahoo Finance の非公式エンドポイントから取得しています。値は遅延があり、仕様変更で取得できなくなる場合があります。投資判断の根拠には使わないでください。
