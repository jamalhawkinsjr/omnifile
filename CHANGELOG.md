# Changelog

Semua perubahan penting pada proyek **OmniPDF** dicatat di dokumen ini mengikuti format [Keep a Changelog](https://keepachangelog.com/id-ID/1.1.0/).

## [1.0.5] - 2026-12-27

### Improved
- **Textbox Seukuran Teks Asli (Tight-Fit)** ([`PDFTextExtractorEngine.swift`](OmniPDF/Engines/PDFTextExtractorEngine.swift), [`PDFEditorView.swift`](OmniPDF/Views/Workspaces/PDFEditorView.swift), [`PDFEngine.swift`](OmniPDF/Engines/PDFEngine.swift)):
  - Menghitung batas kotak teks per-karakter (`PDFPage.characterBounds(at:)`) tanpa spasi kosong berlebih atau penggabungan paragraf yang melebar.
  - Textbox hasil edit dan `"New Text"` kini otomatis menyusut/melebar pas seukuran teks aslinya (bukan kotak besar 55% lebar halaman).

## [1.0.4] - 2026-12-27

### Improved & Added
- **Tampilan Edit Text PDF Jauh Lebih Rapi & Presisi 1:1 (0px Meleset)** ([`PDFEditorView.swift`](OmniPDF/Views/Workspaces/PDFEditorView.swift)):
  - Mengganti `PDFView` (yang menambah margin internal penyebab kotak seleksi bergeser) dengan render bitmap retina `cropBox` presisi 1:1 + kontrol **Zoom 100%–250%** & pan.
  - Menghilangkan kotak biru ramai di seluruh halaman: blok non-aktif kini memakai garis bantu tipis halus, hanya blok yang di-tap yang disorot rapi; dock edit di iPhone dibuat ringkas dengan drawer format yang dapat dibuka/tutup agar layar PDF tetap lega.
  - Penggabungan fragmen teks satu baris & paragraf lebih rapi di [`PDFTextExtractorEngine.swift`](OmniPDF/Engines/PDFTextExtractorEngine.swift).
- **Identifikasi Font PDF Asli (`PDFFontMatcher` + `CGPDFPage` BaseFont)**:
  - Membaca kamus font `/Resources -> /Font -> /BaseFont` pada halaman PDF + `attributedString` dominan, menghilangkan prefix subset (`ABCDEF+`), lalu mencocokkan otomatis ke font iOS yang persis sama (*Exact Font Match*) atau paling mendekati (*Calibri → SF Pro, Cambria → Charter, Garamond → Baskerville, Roboto/Open Sans → Helvetica Neue*, dll.) beserta indikator nama font asli PDF.
- **25 Pilihan Font Lengkap + Custom Color Picker** ([`FontPickerSheet.swift`](OmniPDF/Views/Components/FontPickerSheet.swift), [`PDFTextBlockModel.swift`](OmniPDF/Models/PDFTextBlockModel.swift)):
  - 25 font native iOS/iPadOS dikelompokkan dalam **Sans-Serif (11)**, **Serif (9)**, **Monospace (2)**, dan **Script & Display (3)** dengan pencarian & live preview langsung di font aslinya, plus 8 warna preset & `ColorPicker` bebas.

## [1.0.3] - 2026-12-27

### Fixed
- **Perbaikan Popup File Picker di iOS & iPadOS** ([`DocumentPickerSheet.swift`](OmniPDF/Views/Components/DocumentPickerSheet.swift)):
  - Mengganti SwiftUI `.fileImporter` (yang memakai `asCopy: false` dan rawan konflik `.sheet` di iOS 17/18 & ESign) dengan native `UIDocumentPickerViewController(forOpeningContentTypes:asCopy:true)`.
  - Memperluas filter `UTType` (`[.data, .content, .pdf, ...]`) tanpa abstract `.item` agar semua file di *On My iPhone/iPad*, *iCloud Drive*, *Downloads*, *Google Drive*, dan *WhatsApp* selalu aktif (tidak abu-abu) sambil tetap bisa membuka folder.
  - Menyatukan seluruh `.sheet` bertumpuk pada `PDFEditorView` & `UniversalConverterView` ke dalam satu enum `ActiveSheet`.
  - Memperkuat `AppState.importToSandbox` dengan `NSFileCoordinator` & fallback byte-copy.

## [1.0.2] - 2026-12-27

### Added
- **Edit Text PDF bergaya Adobe Acrobat** ([`PDFEditorView.swift`](OmniPDF/Views/Workspaces/PDFEditorView.swift), [`PDFTextExtractorEngine.swift`](OmniPDF/Engines/PDFTextExtractorEngine.swift), [`PDFTextBlockModel.swift`](OmniPDF/Models/PDFTextBlockModel.swift)):
  - Deteksi otomatis seluruh blok teks yang sudah ada pada halaman PDF (vector PDF via `PDFKit` + fallback otomatis **Apple Vision OCR** untuk PDF hasil scan) lengkap dengan kotak seleksi biru putus-putus.
  - Tap blok teks mana saja untuk mengedit isi teks secara langsung (live preview 1:1 di atas halaman PDF), ubah jenis font (**Sans / Serif / Mono**), ukuran font (`8–48 pt`), **Bold / Italic / Underline**, rata teks (**Left / Center / Right**), dan warna teks.
  - **Auto Background Color Matching**: mengambil sampel warna latar belakang asli di sekitar blok teks sehingga teks lama tertutup mulus (bahkan pada sel tabel berwarna) dan diganti dengan teks vektor baru yang tajam & selectable saat disimpan.
  - Geser (*drag*) blok teks untuk memindahkan posisi, hapus blok teks lama, reset ke teks asli, atau tambah blok teks baru.

## [1.0.1] - 2026-12-27

### Fixed
- Menambahkan build khusus **`OmniPDF-ESign-Sideload.ipa`** (tanpa `PlugIns/` & App Group mismatch, sudah ad-hoc signed, dan `LSRequiresIPhoneOS = true`) agar bisa langsung di-sign & install melalui **ESign, Feather, Scarlet, TrollStore, Sideloadly, SideStore, dan AltStore**.

## [1.0.0] - 2026-12-27

### Added
- **UI/UX Adaptif Bergaya iLovePDF untuk iOS 17+ & iPadOS 17+**:
  - Header navigasi cepat + 2-pane split workspace + keyboard shortcuts (`⌘M`, `⌘E`, `⌘K`, `⇧⌘P`) di **iPadOS**.
  - Grid tool 2 kolom + Tab Bar bawah 4 menu (**Tools**, **Files**, **Scan**, **Convert**) di **iOS**.
  - 24 tool berkode warna kategori dengan pencarian instan dan layar selesai (*ResultDoneView*) bergaya iLovePDF lengkap dengan *tool chaining*.
- **PDF Studio & Editor Native (100% On-Device)**:
  - Merge PDF (termasuk auto-konversi gambar/teks ke halaman PDF), Split PDF by range, Organize, Rotate 90°, Crop margins, sisipkan halaman kosong, dan penomoran halaman.
  - Compress PDF dengan 3 preset (**Extreme 72 DPI**, **Recommended 150 DPI**, **Less 300 DPI**).
  - Edit PDF dengan **Apple PencilKit** (`PKCanvasView` + `PKToolPicker`), tambah teks, pad tanda tangan, **Permanent Redaction** (rasterisasi permanen), dan Watermark.
  - Document Scanner via **VisionKit** + **Apple Vision OCR** multi-bahasa yang menghasilkan PDF *searchable*.
  - Security Suite: enkripsi password **AES-256**, Unlock PDF, hapus metadata & flatten, serta **Face ID / Touch ID Vault**.
- **Universal File Converter (45+ Format)**:
  - On-Device: Gambar (`HEIC/JPG/PNG/TIFF/BMP/GIF/PDF` + EXIF strip), Video (`MOV/MP4/M4V/GIF` + ekstrak audio), Audio (`M4A/WAV/AIFF/CAF/M4R Ringtone`), Dokumen (`HTML/MD/RTF/TXT/PDF`), Data (`JSON/YAML/XML/CSV/TOML/Base64`), Arsip (`ZIP/TAR/GZ/LZFSE`), dan 3D (`USDZ/OBJ/STL/PLY`).
  - Optional Hybrid Cloud Worker (`OptionalCloudWorker/`): Docker container dengan LibreOffice, FFmpeg, Pandoc, Calibre, Ghostscript, dan ImageMagick untuk format proprietary/berat (`DOCX/XLSX/PPTX/EPUB/MKV/MP3/7Z/RAR`).
- **Integrasi Sistem Apple & CI/CD**:
  - `OmniPDFShareExtension` (Share Sheet dari Files, Photos, Mail, Safari, WhatsApp).
  - `OmniPDFShortcuts` (`AppIntents` untuk Apple Shortcuts).
  - GitHub Actions workflow (`build-ios-ipa.yml`) untuk build otomatis `OmniPDF-unsigned.ipa` di runner `macos-15` tanpa memerlukan Mac.
