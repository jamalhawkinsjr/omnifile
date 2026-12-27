# Contributing to OmniPDF

Terima kasih telah tertarik berkontribusi pada **OmniPDF**!

## Struktur Direktori
- `OmniPDF/App/` — Entry point SwiftUI, `ContentView` adaptif iOS/iPadOS, dan `AppState`.
- `OmniPDF/DesignSystem/` — Token warna & button style (`OmniTheme.swift`).
- `OmniPDF/Models/` — Katalog tool (`ToolItem`), matriks format (`ConversionFormat`), dan model workspace.
- `OmniPDF/Engines/` — Seluruh mesin pemrosesan PDF, OCR, Gambar, Video/Audio, Data, Arsip, 3D, dan router konversi.
- `OmniPDF/Views/` — Seluruh tampilan SwiftUI (`Home`, `Workspaces`, `Components`).
- `OmniPDF/Intents/` — Integrasi Apple Shortcuts (`AppIntents`).
- `OmniPDFShareExtension/` — Ekstensi Share Sheet iOS & iPadOS.
- `OptionalCloudWorker/` — Microservice Docker opsional (FastAPI + LibreOffice + FFmpeg + Calibre).

## Panduan Pengembangan
1. Pastikan setiap file baru didaftarkan pada `project.yml` (XcodeGen otomatis menyertakan folder `OmniPDF/`).
2. Utamakan pemrosesan **On-Device** menggunakan framework resmi Apple (`PDFKit`, `Vision`, `VisionKit`, `PencilKit`, `ImageIO`, `AVFoundation`, `ModelIO`, `Compression`) sebelum mengandalkan `CloudConversionService`.
3. Jaga konsistensi desain **iLovePDF-style task-first**: minim distraksi, satu tombol aksi utama berwarna `OmniTheme.brandRed`, dan selalu adaptif untuk `.compact` (iPhone) maupun `.regular` (iPad).
4. Setelah melakukan perubahan, buka Pull Request — workflow GitHub Actions `Build iOS & iPadOS IPA` akan otomatis memverifikasi kompilasi pada runner `macos-15`.
