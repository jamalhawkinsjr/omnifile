# OmniPDF — Native iOS & iPadOS PDF Studio & Universal File Converter

Aplikasi native **SwiftUI (iOS 17+ & iPadOS 17+)** dengan tampilan bersih & *task-first* bergaya **iLovePDF** untuk mengedit, menggabungkan, memisahkan, mengompresi, menandatangani, melakukan OCR, melindungi PDF, serta mengonversi berbagai format file secara *offline-first* langsung di iPhone & iPad.

## Fitur Utama

### 1. PDF Studio & Editor Lengkap (100% On-Device)
- **Merge, Split & Organize PDF**: Gabungkan beberapa PDF, foto (HEIC/JPG/PNG), dan teks menjadi 1 PDF; pisahkan per rentang halaman (`1-3, 5, 7-9`); atur urutan, putar 90°, crop margin, sisipkan halaman kosong, dan tambahkan nomor halaman.
- **Compress PDF**: 3 preset bergaya iLovePDF (**Extreme 72 DPI**, **Recommended 150 DPI**, **Less 300 DPI**) dengan progress bar dan perbandingan ukuran file sebelum/sesudah.
- **Edit & Sign PDF (Apple PencilKit)**: Coret/anotasi langsung dengan **Apple Pencil** (`PKCanvasView` + `PKToolPicker`), tambah teks, buat & tempel tanda tangan, **Permanent Redaction** (rasterisasi area tersensor agar teks asli benar-benar terhapus), dan **Watermark**.
- **Document Scanner & Vision OCR**: Scan dokumen multi-halaman lewat kamera (`VNDocumentCameraViewController`) dan jalankan **Apple Vision OCR** (Indonesia, Inggris, auto-detect) untuk membuat PDF *searchable*.
- **Security & Face ID Vault**: Enkripsi password **AES-256**, Unlock PDF, hapus metadata & flatten anotasi, serta brankas dokumen terlindungi **Face ID / Touch ID**.

### 2. Universal File Converter (On-Device + Optional Hybrid Worker)
- **Gambar (ImageIO & PDFKit — Offline)**: `HEIC`, `JPG`, `PNG`, `TIFF`, `BMP`, `GIF`, `PDF ↔ Images`, termasuk hapus metadata EXIF/GPS.
- **Video & Audio (AVFoundation — Offline)**: `MOV ↔ MP4 ↔ M4V`, **Video → Animated GIF**, ekstrak audio (`M4A`/`WAV`), serta konversi audio `WAV`, `M4A`, `AIFF`, `CAF`, `M4R` (iPhone Ringtone 30 detik).
- **Dokumen & Data Terstruktur (Offline)**: `TXT`, `Markdown`, `HTML`, `RTF` ↔ `PDF/HTML/RTF/TXT`, serta konversi dua arah `JSON ↔ YAML ↔ XML ↔ CSV ↔ TOML` & `Base64`.
- **Arsip & 3D/AR (Offline)**: Packaging `ZIP`, `TAR`, `GZ`, `LZFSE` serta konversi 3D native via **ModelIO/SceneKit** (`USDZ ↔ OBJ ↔ STL ↔ PLY`).
- **Format Proprietary/Berat (Optional Hybrid Cloud Worker)**: Folder `OptionalCloudWorker/` menyediakan 1-command Docker container (LibreOffice + FFmpeg + Calibre + ImageMagick + Ghostscript) untuk `DOCX/XLSX/PPTX ↔ PDF`, `EPUB/MOBI`, `MKV/WEBM/MP3/FLAC/7Z/RAR`.

### 3. Integrasi Native Apple
- **iPadOS Adaptive Layout**: Header navigasi atas bersih + 2-pane split workspace + keyboard shortcuts (`⌘M`, `⌘E`, `⌘K`, `⇧⌘P`).
- **iOS Adaptive Layout**: Grid 2 kolom + Tab Bar bawah 4 menu (**Tools**, **Files**, **Scan**, **Convert**).
- **Share Sheet Extension (`OmniPDFShareExtension`)**: Kirim file langsung dari Files, Photos, Mail, Safari, atau WhatsApp ke OmniPDF.
- **Apple Shortcuts (`AppIntents`)**: Aksi *Merge PDFs in OmniPDF* & *Compress PDF in OmniPDF*.

---

## Cara Build `.ipa` Tanpa Mac (Otomatis via GitHub Actions)

Proyek ini sudah dilengkapi workflow [`.github/workflows/build-ios-ipa.yml`](.github/workflows/build-ios-ipa.yml) yang berjalan di runner **macOS (`macos-15`)** milik GitHub:

1. Push folder `OmniPDF` ini ke repositori GitHub Anda (branch `main`).
2. Buka tab **Actions** di GitHub → workflow **Build iOS & iPadOS IPA (No Mac Needed)** akan otomatis berjalan (atau klik **Run workflow** secara manual).
   - *Tips Apple ID Gratis*: Jika kuota 3 App ID Anda terbatas, saat klik **Run workflow** Anda bisa matikan opsi `include_share_extension` agar hanya memakai **1 App ID**.
3. Setelah selesai (sekitar 2–4 menit), download artifact **`OmniPDF-iOS-iPadOS-IPA`** berisi **`OmniPDF-unsigned.ipa`**.
   - Jika Anda membuat tag rilis (mis. `git tag v1.0.0 && git push --tags`), `.ipa` juga otomatis dipublikasikan di halaman **Releases**.
4. Install **`OmniPDF-unsigned.ipa`** ke iPhone/iPad Anda tanpa Mac menggunakan salah satu:
   - **Sideloadly** (Windows) — hubungkan iPhone/iPad lewat USB, drag-drop `OmniPDF-unsigned.ipa`, login Apple ID, klik Start.
   - **SideStore / AltStore** — kirim `.ipa` ke iPhone/iPad lewat Files/iCloud, lalu buka dengan SideStore/AltStore.
5. Di iPhone/iPad: buka **Settings → General → VPN & Device Management**, lalu **Trust** sertifikat Apple ID Anda.

---

## Cara Membuka & Menjalankan di Xcode (Jika Punya Mac)

1. Buka file proyek langsung di Mac dengan Xcode 15.4+:
   ```bash
   open OmniPDF.xcodeproj
   ```
   *(Atau regenerasi kapan saja dengan `xcodegen generate` dari `project.yml`.)*
2. Di Xcode, pilih target **OmniPDF** → tab **Signing & Capabilities** → pilih **Team** Apple Developer Anda.
3. Pastikan **App Group** `group.com.omnipdf.studio` aktif di target **OmniPDF** dan **OmniPDFShareExtension**.
4. Pilih Simulator **iPad Pro** / **iPhone** atau perangkat fisik Anda, lalu tekan **`⌘R`**.

### (Opsional) Menjalankan Hybrid Cloud Worker
```bash
cd OptionalCloudWorker
docker build -t omnipdf-worker .
docker run -p 8080:8080 omnipdf-worker
```
Lalu masukkan URL server tersebut di ikon **Server (`server.rack`)** pada halaman **Universal Converter** di dalam aplikasi.
