# 本程式目的: 使用 PowerShell 來設定指定目錄下特定副檔名的檔案屬性為 "Always keep on this device"
# 主要利用 attrib.exe 來達成目的
# 並且讀取每個檔案的第一個 byte，確保檔案有正確的同步至本機
# 適合當重新裝機或是更換電腦後，想要確保 Calibre 書庫中的必要檔案都已經下載到本機使用

# 設定發生錯誤時立即停止
$ErrorActionPreference = "Stop"

# ================= 設定區 =================
# 1. 設定 Calibre 的根目錄 (請確保結尾不要有斜線)
$basePath = "C:\Users\Pigo\calibre 書庫"

# 2. 設定要搜尋的副檔名
$extensions = @("*.jpg", "*.opf", "*.db", "*.json")
# ==========================================

Write-Host "正在使用 PowerShell $PSVersionTable.PSVersion 執行..." -ForegroundColor Cyan
Write-Host "目標目錄: $basePath" -ForegroundColor Yellow
Write-Host "搜尋類型: $($extensions -join ', ')" -ForegroundColor Yellow

try {
    # 檢查根目錄是否存在
    if (-not (Test-Path -LiteralPath $basePath)) {
        throw "找不到根目錄: $basePath"
    }

    # 使用 -Path "$basePath\*" 搭配 -Recurse 與 -Include
    # 這種寫法是 PowerShell 搜尋大量深層檔案最標準且穩健的方式
    # -Force: 確保隱藏檔也能被找到
    $files = Get-ChildItem -Path "$basePath\*" -Recurse -Include $extensions -File -Force -ErrorAction Stop

    if ($files.Count -eq 0) {
        Write-Host "警告: 在該目錄下找不到任何符合的檔案。" -ForegroundColor Magenta
    }
	
	$firstByte = $null # 用於儲存結果

    foreach ($file in $files) {
        $filePath = $file.FullName
        
        Write-Host "正在設定: $filePath" -NoNewline

        # 呼叫 attrib.exe 設定 +p (Pinned / Always keep on this device)
        # 使用 & 運算子執行外部命令，並將路徑包在引號中以防路徑有空白
        & attrib.exe +p "$filePath"

        # 檢查 attrib 指令的回傳碼 (0 代表成功)
        if ($LASTEXITCODE -ne 0) {
            Write-Host " [失敗]" -ForegroundColor Red
            # 拋出錯誤以進入 catch區塊並停止程式
            throw "無法設定檔案屬性 (ExitCode: $LASTEXITCODE): $filePath"
        } else {
            Write-Host " [成功]" -ForegroundColor Green
        }
		
		# 1. 建立 FileStream，只讀取 (Open, Read)
		$stream = [System.IO.FileStream]::new($filePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read)
		
		# 2. 讀取單一個 Byte。ReadByte() 會返回 -1 如果到達檔案結尾
		$byteValue = $stream.ReadByte()
		
		# 3. 檢查讀取是否成功
		if ($byteValue -ne -1) {
			# 成功讀取到 byte 值
			# 注意: ReadByte() 返回的是一個整數 (Int32)，需要時可以轉型為 byte
			$firstByte = [byte]$byteValue
		}
		
		
    }

    Write-Host "`n----------------------------------------" -ForegroundColor Cyan
    Write-Host "所有作業已完成，共處理 $($files.Count) 個檔案。" -ForegroundColor Cyan
}
catch {
    Write-Host "`n!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!" -ForegroundColor Red
    Write-Host "程式發生錯誤，已強制中斷！" -ForegroundColor Red
    Write-Host "錯誤訊息: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!" -ForegroundColor Red
    exit 1
}
finally {
    # 4. 關鍵步驟：確保串流被關閉和釋放資源 (Dispose)
    if ($stream) {
        $stream.Dispose()
    }
}
