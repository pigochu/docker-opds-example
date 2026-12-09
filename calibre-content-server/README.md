# Calibre Content Server on QNAP Container Station

在 QNAP Container Station 執行 Calibre Content Server，提供書庫的網頁與 OPDS 服務。書庫由其他電腦上的 Calibre 更新，QNAP 則透過 Qsync 同步。

Content Server 不一定會自動反映外部程式對書庫資料庫的更新。本設定使用 `inotifywait` 監看各書庫的 `metadata.db`，偵測到異動後重啟 Content Server。同時以 overlayfs 提供可寫入的暫存層，避免 Content Server 修改原始書庫。

## 環境範例

- QNAP 使用者：`pigo`，UID 為 `500`。
- Qsync 書庫根目錄：`/share/homes/pigo/.Qsync/calibre 書庫`。
- 書庫目錄：`漫畫` 和 `漫畫-升頻版`。

請依自己的 QNAP 使用者和書庫位置調整設定。

## 設定

將 [docker-compose.yml](docker-compose.yml) 的內容貼到 Container Station 建立應用程式。建立前請檢查以下設定。

### 書庫位置與名稱

在 `environment` 中將 `QSYNC_LIBRARY_PATH` 改成 QNAP 上的書庫根目錄。

```yaml
environment:
  QSYNC_LIBRARY_PATH: &qsync-library-path "/share/homes/pigo/.Qsync/calibre 書庫"
```

YAML anchor 會將 QNAP 路徑傳給 volume 設定，並以唯讀方式掛載到容器內的 `/books-ro`。

在 `CALIBRE_LIBRARIES` 每行輸入一個書庫目錄名稱，至少設定一個；名稱可以包含空白。這些目錄必須位於上面掛載的書庫根目錄下，且各自包含 `metadata.db`。

```yaml
environment:
  CALIBRE_LIBRARIES: |-
    漫畫
    漫畫-升頻版
```

啟動腳本會將這份清單同時用於啟動 Content Server 和監看各書庫的 `metadata.db`。

### Calibre 版本與 image 修訂號

修改 `image` 來設定版本，格式為 `calibre-content-server:<Calibre 版本>-r<修訂號>`：

```yaml
image: &image calibre-content-server:9.20.0-r1
```

此設定會建置以 `lscr.io/linuxserver/calibre:9.20.0` 為基礎的 image。升級 Calibre 時，例如將 tag 改為 `9.21.0-r1`，就會改用 `9.21.0` 作為基礎版本。`r1` 是自建 image 的修訂號；修改 `dockerfile_inline` 但不變更 Calibre 版本時，可以將它改為 `r2`，讓 image 名稱改變。

YAML anchor 會把完整 image 名稱傳給建置參數 `IMAGE_REF`，再由 Dockerfile 拆出 Calibre 版本。建置需要支援 `dockerfile_inline` 的 Compose，以及支援 Dockerfile 變數拆解語法的 BuildKit frontend。

### 連接埠與使用者資料

預設將 QNAP 的 `8880` 連接埠對應到容器的 `8880`，可使用 `http://<QNAP 位址>:8880` 存取。

`CALIBRE_ENABLE_AUTH` 控制使用者認證，預設為 `"true"`：

```yaml
environment:
  CALIBRE_ENABLE_AUTH: "true"
```

啟用時，Content Server 使用 `/config/users.sqlite` 作為使用者資料庫。改為 `"false"` 可關閉認證；設定值必須是 `"true"` 或 `"false"`。`config` volume 用於保存容器的設定資料。

### 管理認證使用者

請先確認 `calibre-content-server` 容器正在執行，再選擇以下其中一種方式管理使用者。

#### 方式一：使用 Container Station

1. 在 Container Station 左側選單點選「容器」。
2. 找到 `calibre-content-server`，在「動作」選單中點選「執行」，進入容器的 Bash 終端機。
3. 執行以下指令：

   ```bash
   calibre-server --userdb /config/users.sqlite --manage-users
   ```

#### 方式二：透過 SSH 使用 Docker

此方式需要以 QNAP 管理員身分登入 SSH，並執行 Docker 指令。

1. 從電腦以管理員帳號連線到 QNAP，將 `<QNAP 位址>` 換成 NAS 的 IP 位址或主機名稱：

   ```bash
   ssh admin@<QNAP 位址>
   ```

   若使用其他管理員帳號，請將 `admin` 換成該帳號。

2. 在 QNAP 的 SSH 終端機執行：

   ```bash
   docker exec -it calibre-content-server calibre-server --userdb /config/users.sqlite --manage-users
   ```

不論使用哪種方式，接著都可依照互動式選單建立、修改或刪除使用者，以及設定使用權限。指令使用的資料庫與啟用認證時 Content Server 使用的是同一個檔案。

更多選項請參考 [Calibre 官方使用者管理說明](https://manual.calibre-ebook.com/server.html#managing-user-accounts-from-the-command-line-only)。

## 運作方式

1. 原始書庫以唯讀方式掛載到 `/books-ro`。容器建立 tmpfs 和 overlayfs，再將合併後的書庫掛載到 `/books`，提供 Content Server 存取。
2. `SYS_ADMIN` capability 讓容器可以執行掛載操作。overlayfs 的寫入層位於暫存空間，不會寫回原始書庫。
3. `inotifywait` 監看清單中各書庫的 `metadata.db` 的 `attrib` 事件。偵測到事件時，腳本會停止 Content Server、清除 overlayfs 的暫存寫入層，再重新掛載並啟動服務。

這份設定依賴同步程式對 `metadata.db` 產生 `attrib` 事件；若書庫更新後沒有反映，請先檢查 Container Station 的日誌及同步程式產生的事件。
