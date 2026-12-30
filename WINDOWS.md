# YallaShip for Windows 10/11 (64-bit)

1. Download `YallaShip_Windows_x64.zip` on the Windows computer.
2. Right-click the ZIP and choose **Extract All**. Keep all files together.
3. Open the extracted folder and double-click **YallaShip.exe**.
4. Optionally create a desktop shortcut to YallaShip.exe. No Node.js, account or internet connection is needed.

The ZIP is a portable application, not an installer. Extract it before running it. The application itself is unsigned; Windows may display an unrecognized-publisher prompt. Only open the copy you obtained directly from this delivery. Windows 7/8 and 32-bit Windows are not supported.

## Transfer invoices from the website to Windows

On the website: **الفواتير المحفوظة → تنزيل نسخة احتياطية JSON**.
On Windows: **الفواتير المحفوظة → استيراد نسخة احتياطية JSON**, select that JSON file, review the preview, then choose **تنفيذ الاستيراد**.

## Transfer back from Windows to the website

Export the JSON backup on Windows, open the website and sign in, then import the same file. The format includes customers, invoices, private notes, all shipping lines and rates, payment history and order tracking information.

Imports add new invoices and skip identical invoices. Existing invoices that differ are skipped unless **استبدال الفواتير المختلفة وحالة حذف الزباين** is checked. Compare the received and outstanding amounts in the preview before enabling replacement. Replacement copies the entire incoming invoice; it does not combine two different payment histories. Invoices absent from the imported file are retained. The destination invoice ID is preserved when an invoice number already exists.

Save the automatic **before-import** JSON export when asked. The website applies records one at a time; if a connection fails, the result reports completed records. Refresh and review the file again before retrying. Windows imports are a single local transaction.

Transfer is manual, not continuous synchronization. Customer tracking links remain hosted online. Export/import desktop changes into the website to update what customers see. Public tracking tokens and login credentials are excluded from backups; existing online tracking links remain configured on the website. Archiving a customer during an import disables that customer's online link.

## Where data is saved

`%APPDATA%\YallaShip\data\yallaship-data.json`

Use **النسخ الاحتياطي والمساعدة → فتح مجلّد البيانات** to open the folder. Moving or upgrading the extracted program does not delete the database. All Windows installations for the same Windows account use this one data folder. Use separate Windows user accounts to keep separate businesses.

The previous saved database is kept as `.bak`, and the last 10 pre-import snapshots are retained in the `snapshots` folder. A corrupt database is never silently replaced with an empty one; the startup recovery dialog can restore a valid previous saved copy. Keep exported JSON backups on a separate disk or USB as protection against computer loss. Backups contain private business information; keep them private.

Printing uses **طباعة / PDF**; choose A4, your printer, or Microsoft Print to PDF. Save invoice changes before exporting backups; unsaved drafts are not invoices and are not included.

## Development

The application shares its invoice calculator and backup parser with the website. Main-process local storage uses validated atomic JSON writes; the renderer has no Node access or network access. It exposes only validated database, backup-save and fixed-folder/site actions through an isolated preload.

- `python desktop/generate.py` regenerates desktop UI/calculations from `yallaship/index.html`.
- `node test-app.cjs` verifies invoice calculations, markup and customer tracking.
- `node desktop/test-transfer.cjs` verifies backup transfer, idempotency, conflicts, transaction durability and recovery.
- The portable package contains official Electron 45.8.3 win32-x64, verified against its published SHA256 manifest. Keep the bundled Electron license and third-party notices.

The Windows executable is cross-packaged on Linux. Automated calculator and storage tests and browser UI tests are performed here; running the executable on a physical Windows machine still requires a Windows computer.
