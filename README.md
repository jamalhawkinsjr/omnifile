<div align="center">
  <img src="OmniPDF/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="OmniPDF App Icon" width="112" height="112" style="border-radius: 24px;" />
  <h1>OmniPDF — iOS &amp; iPadOS PDF Studio &amp; Universal File Converter</h1>
  <p><strong>Aplikasi Native SwiftUI (iOS 17+ &amp; iPadOS 17+) bergaya bersih &amp; task-first ala iLovePDF untuk Merge, Split, Compress, Edit (Apple Pencil), Sign, OCR, Protect PDF, dan Convert 45+ format file secara offline-first.</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Platform-iOS%2017%2B%20%7C%20iPadOS%2017%2B-E5322D?style=flat-square&logo=apple" alt="Platform iOS 17+ | iPadOS 17+" />
    <img src="https://img.shields.io/badge/Swift-5.9%20%7C%20SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 5.9 SwiftUI" />
    <img src="https://img.shields.io/badge/Build-GitHub%20Actions%20macOS--15-2088FF?style=flat-square&logo=githubactions&logoColor=white" alt="GitHub Actions macOS-15" />
    <img src="https://img.shields.io/badge/License-MIT-2E9E47?style=flat-square" alt="MIT License" />
  </p>
</div>

---

## Daftar Isi
- [Sorotan Fitur](#sorotan-fitur)
- [Matriks Format Universal File Converter](#matriks-format-universal-file-converter)
- [Arsitektur & Struktur Proyek](#arsitektur--struktur-proyek)
- [Cara Build `.ipa` Tanpa Mac (GitHub Actions + Sideload)](#cara-build-ipa-tanpa-mac-github-actions--sideload)
- [Cara Membuka & Run di Xcode (macOS)](#cara-membuka--run-di-xcode-macos)
- [Optional Hybrid Cloud Worker (Docker)](#optional-hybrid-cloud-worker-docker)
- [Integrasi Apple (iPadOS, Share Sheet, Shortcuts)](#integrasi-apple-ipados-share-sheet-shortcuts)
- [Privasi & Keamanan](#privasi--keamanan)
- [FAQ & Troubleshooting](#faq--troubleshooting)

---

## Sorotan Fitur

### 1. PDF Studio & Editor Lengkap (100% On-Device)
| Kategori | Fitur |
| :--- | :--- |
| **Merge, Split & Organize** | Gabungkan banyak PDF + foto (`HEIC/JPG/PNG`) + file teks menjadi 1 PDF; pisahkan per rentang halaman (`1-3, 5, 7-9`) atau per halaman; urutkan, putar 90°, crop margin, sisipkan halaman kosong A4, dan tambahkan penomoran halaman otomatis. |
| **Compress PDF** | 3 preset bergaya iLovePDF: **Extreme Compression (72 DPI)**, **Recommended Compression (150 DPI)**, dan **Less Compression (300 DPI)** dengan progress bar real-time dan perbandingan ukuran sebelum/sesudah. |
| **Edit & Sign PDF** | Edit dengan **Apple PencilKit** (`PKCanvasView` + `PKToolPicker`), sisipkan kotak teks, buat & tempel tanda tangan digital, tambahkan **Watermark** diagonal ke semua halaman. |
| **Permanent Redaction** | Hapus permanen teks/angka sensitif (NIK, nomor rekening) dengan rasterisasi halaman sehingga teks asli tidak bisa lagi disalin dari layer PDF. |
| **Scanner & Vision OCR** | Scan dokumen kertas multi-halaman dengan deteksi tepi otomatis (**VisionKit**) + **Apple Vision OCR** multi-bahasa (Indonesia, Inggris, auto-detect) untuk membuat PDF *searchable* & *copyable*. |
| **Security & Vault** | Enkripsi kata sandi **AES-256** (Open & Owner Password), Unlock PDF, hapus metadata tersembunyi & flatten anotasi, serta **Private Vault** terlindungi **Face ID / Touch ID**. |

### 2. Pengalaman Native iOS & iPadOS
- **iPadOS**: Header navigasi cepat + grid 4 kolom + **2-Pane Split Workspace** ala iLovePDF (kanvas dokumen di kiri, panel aksi & tombol merah utama di kanan) + dukungan penuh **Apple Pencil** dan **Keyboard Shortcuts** (`⌘M`, `⌘E`, `⌘K`, `⇧⌘P`).
- **iOS (iPhone)**: Grid 2 kolom yang lapang, Tab Bar bawah 4 menu (**Tools**, **Files**, **Scan**, **Convert**), dan alur 3 langkah cepat (`Pilih Tool → Pilih/Atur File → Simpan/Share`).
- **Tool Chaining**: Setelah selesai di satu tool (mis. Merge), langsung lanjutkan ke **Compress**, **Edit / Sign**, atau **Protect** dalam 1 tap dari layar hasil (*ResultDoneView*).

---

## Matriks Format Universal File Converter

Mayoritas konversi berjalan **100% On-Device (Offline & Privat)** memakai framework native Apple. Format proprietary/berat secara opsional bisa disambungkan ke **Hybrid Cloud Worker** Docker yang sudah disertakan di folder `OptionalCloudWorker/`.

| Kategori | Format Didukung | Engine |
| :--- | :--- | :--- |
| **Gambar & Grafis** | `HEIC`, `HEIF`, `JPG`, `PNG`, `TIFF`, `BMP`, `GIF`, `PDF ↔ Images` (+ opsi hapus EXIF/GPS) | **100% On-Device** (`ImageIO` + `PDFKit`) |
| **Video & GIF** | `MOV ↔ MP4 ↔ M4V`, **Video → Animated GIF**, **Ekstrak Audio (`M4A`/`WAV`)** | **100% On-Device** (`AVFoundation` + `ImageIO`) |
| **Audio & Ringtone** | `M4A`, `WAV`, `AIFF`, `CAF`, **`M4R` (iPhone Ringtone 30 detik)** | **100% On-Device** (`AVFoundation` + `AVAudioFile`) |
| **Dokumen Ringan** | `TXT`, `Markdown (.md)`, `HTML`, `RTF` ↔ `PDF / HTML / RTF / TXT` | **100% On-Device** (`UIPrintPageRenderer` + `NSAttributedString`) |
| **Data & Kode** | `JSON ↔ YAML ↔ XML ↔ CSV ↔ TOML`, `Base64` encode/decode, ekspor ke `PDF` | **100% On-Device** (Pure Swift Parsers) |
| **Arsip** | `ZIP`, `TAR`, `GZ`, `LZFSE` (+ opsi bungkus hasil batch ke 1 file ZIP) | **100% On-Device** (`Compression` + Pure Swift ZIP/TAR) |
| **3D & AR** | `USDZ ↔ OBJ ↔ STL ↔ PLY` | **100% On-Device** (`ModelIO` + `SceneKit`) |
| **Office, E-Book & Media Berat** | `DOCX/DOC/XLSX/PPTX/ODT ↔ PDF`, `EPUB/MOBI`, `MKV/WEBM/AVI/MP3/FLAC/OGG/7Z/RAR` | **Optional Cloud Worker** (`LibreOffice`, `FFmpeg`, `Calibre`, `Pandoc`, `Ghostscript`) |

---

## Arsitektur & Struktur Proyek

```text
OmniPDF/
├── .github/
│   ├── workflows/build-ios-ipa.yml      # Auto-build OmniPDF-unsigned.ipa di macOS-15
│   └── ISSUE_TEMPLATE/                  # Template Bug Report & Feature Request
├── OmniPDF.xcodeproj/                   # Proyek Xcode siap buka (+ shared scheme)
├── project.yml                          # Spesifikasi XcodeGen
├── OmniPDF/
│   ├── App/                             # OmniPDFApp, ContentView (iOS/iPadOS), AppState
│   ├── DesignSystem/                    # OmniTheme (iLovePDF red & category tokens)
│   ├── Models/                          # ToolItem (24 tools), ConversionFormat (45+ formats)
│   ├── Engines/                         # PDFEngine, PDFCompressionEngine, PDFOCREngine,
│   │                                    # ImageConverterEngine, MediaConverterEngine,
│   │                                    # DocumentDataEngine, Archive3DEngine,
│   │                                    # CloudConversionService, UniversalConverterRouter
│   ├── Views/
│   │   ├── Home/                        # ToolsHomeView (grid, search, category pills)
│   │   ├── Workspaces/                  # MergeOrganize, Compress, PDFEditor, UniversalConverter,
│   │   │                                # SecurityTools, FilesBrowser, DocumentScanner, ResultDone
│   │   └── Components/                  # PDFPageThumbnailView, SignaturePadSheet (PencilKit)
│   ├── Intents/                         # OmniPDFShortcuts (Apple Shortcuts AppIntents)
│   └── Resources/                       # Info.plist, Entitlements, Assets.xcassets (AppIcon 1024px)
├── OmniPDFShareExtension/               # Share Sheet Extension ("Open in OmniPDF")
├── OptionalCloudWorker/                 # Optional Docker worker (FastAPI + LibreOffice + FFmpeg)
├── CHANGELOG.md
├── CONTRIBUTING.md
└── LICENSE
```

---

## Cara Build `.ipa` Tanpa Mac (GitHub Actions + Sideload)

Anda **tidak membutuhkan Mac** untuk mendapatkan file `.ipa` siap install di iPhone & iPad:

1. Buka tab **Actions** pada repositori GitHub ini.
2. Pilih workflow **Build iOS & iPadOS IPA (No Mac Needed)**:
   - Workflow berjalan otomatis setiap push ke branch `main`, atau klik **Run workflow** kapan saja.
   - **Tips Apple ID Gratis**: Akun Apple ID gratis memiliki batas **3 App ID aktif**. Jika Anda ingin OmniPDF hanya memakai **1 App ID**, matikan opsi `include_share_extension` saat menjalankan workflow manual.
3. Setelah selesai (~2 menit), download salah satu file `.ipa` dari **Releases** atau tab **Actions → Artifacts**:
   - **`OmniPDF-ESign-Sideload.ipa`** *(Direkomendasikan untuk **ESign, Feather, Scarlet, TrollStore, Sideloadly, SideStore, AltStore** — bersih tanpa PlugIns/App Group mismatch dan sudah ad-hoc signed agar mudah di-resign).*
   - **`OmniPDF-Full-WithExtension.ipa`** *(Termasuk Share Sheet Extension — untuk sertifikat developer / akun yang mendukung multi App ID).*
4. **Install ke iPhone / iPad Anda (Minimal iOS 17.0 / iPadOS 17.0)**:
   - **Via ESign / Feather / Scarlet**: Import **`OmniPDF-ESign-Sideload.ipa`** → tap **Signature** → pilih sertifikat aktif Anda → Sign & Install.
   - **Via Sideloadly (Windows)**: Sambungkan iPhone/iPad via kabel USB → drag & drop `OmniPDF-ESign-Sideload.ipa` → masukkan Apple ID → klik **Start**.
   - **Via SideStore / AltStore**: Kirim `OmniPDF-ESign-Sideload.ipa` ke aplikasi Files di iPhone/iPad → buka dengan SideStore/AltStore.
5. Di iPhone/iPad: aktifkan **Developer Mode** (*Settings → Privacy & Security → Developer Mode*) dan tap **Trust** di *Settings → General → VPN & Device Management*.

---

## Cara Membuka & Run di Xcode (macOS)

```bash
open OmniPDF.xcodeproj
# atau regenerasi proyek dari project.yml jika memakai XcodeGen:
xcodegen generate && open OmniPDF.xcodeproj
```

1. Buka target **OmniPDF** → tab **Signing & Capabilities** → pilih **Team** Apple Developer Anda.
2. Pastikan **App Group** `group.com.omnipdf.studio` aktif di target **OmniPDF** dan **OmniPDFShareExtension** (sesuaikan jika Bundle ID diubah).
3. Pilih Simulator **iPad Pro / iPhone** atau perangkat fisik Anda, lalu tekan **`⌘R`**.

---

## Optional Hybrid Cloud Worker (Docker)

Jika Anda ingin mengaktifkan konversi format Office fidelity tinggi (`DOCX/XLSX/PPTX ↔ PDF`), E-Book (`EPUB/MOBI`), atau media non-native (`MKV/WEBM/MP3/FLAC`), jalankan worker self-hosted ini di PC/VPS/server Anda:

```bash
cd OptionalCloudWorker
docker compose up -d --build
```

Lalu di dalam aplikasi OmniPDF, buka **Universal Converter** → ketuk ikon **Server (`server.rack`)** di kanan atas → masukkan URL worker Anda (mis. `http://192.168.1.10:8080` atau domain HTTPS Anda).

---

## Integrasi Apple (iPadOS, Share Sheet, Shortcuts)

- **Share Sheet (`OmniPDFShareExtension`)**: Pilih file/foto/video dari Files, Photos, Mail, Safari, atau WhatsApp → ketuk **Share** → pilih **Open in OmniPDF**.
- **Apple Shortcuts (`AppIntents`)**: Cari aksi **"Merge PDFs in OmniPDF"** atau **"Compress PDF in OmniPDF"** langsung dari aplikasi **Shortcuts** bawaan iOS/iPadOS.
- **iPadOS Keyboard Shortcuts**:
  - `⌘M` — Merge PDF
  - `⇧⌘P` — Compress PDF
  - `⌘E` — Edit PDF
  - `⌘K` — Universal Converter

---

## Privasi & Keamanan

- **Offline-First**: Seluruh fungsi PDF (Merge, Split, Compress, Edit, Apple Pencil, Sign, OCR, Permanent Redact, AES-256 Lock/Unlock) dan konversi gambar/video/audio/data/arsip/3D berjalan **100% lokal di perangkat** tanpa mengirim file ke server mana pun.
- **Face ID / Touch ID Vault**: Brankas file privat di dalam aplikasi dikunci oleh `LocalAuthentication`.
- **EXIF / GPS Stripper**: Opsi bawaan untuk membersihkan lokasi GPS dan metadata kamera saat konversi gambar.

---

## FAQ & Troubleshooting

- **Sideload gagal karena batas 3 App ID (Apple ID gratis)?**  
  Jalankan ulang workflow GitHub Actions secara manual (**Run workflow**) dengan `include_share_extension = false` sehingga `.ipa` hanya memakai 1 App ID.
- **Aplikasi tidak bisa dibuka setelah 7 hari (Sideload)?**  
  Itu kebijakan Apple untuk akun Apple ID gratis. Cukup klik refresh di **SideStore** (bisa langsung dari iPhone/iPad tanpa PC) atau install ulang via **Sideloadly**.
- **Camera Scanner tidak muncul di Simulator?**  
  `VNDocumentCameraViewController` (VisionKit) hanya tersedia pada perangkat fisik iPhone/iPad yang memiliki kamera.

---

## Lisensi

Dirilis di bawah lisensi **MIT** — lihat [LICENSE](LICENSE).
