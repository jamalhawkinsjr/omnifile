import os
import shutil
import subprocess
import tempfile
from pathlib import Path
from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.responses import FileResponse

app = FastAPI(title="OmniPDF Optional Hybrid Conversion Worker")

OFFICE_EXTS = {"docx", "doc", "odt", "rtf", "xlsx", "xls", "pptx", "ppt", "csv"}
MEDIA_EXTS = {"mp4", "mov", "mkv", "webm", "avi", "m4v", "gif", "mp3", "wav", "m4a", "flac", "ogg", "aiff", "m4r"}
EBOOK_EXTS = {"epub", "mobi", "azw3"}


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/convert")
async def convert_file(
    file: UploadFile = File(...),
    target_format: str = Form(...),
):
    target = target_format.strip().lower().lstrip(".")
    tmpdir = Path(tempfile.mkdtemp(prefix="omnipdf_"))
    try:
        src_name = Path(file.filename or "input.bin").name
        src_path = tmpdir / src_name
        with src_path.open("wb") as out:
            shutil.copyfileobj(file.file, out)

        src_ext = src_path.suffix.lower().lstrip(".")
        out_path = tmpdir / f"{src_path.stem}_converted.{target}"

        if src_ext in OFFICE_EXTS and target in {"pdf", "docx", "xlsx", "pptx", "html", "txt", "odt"}:
            subprocess.run(
                ["libreoffice", "--headless", "--convert-to", target, "--outdir", str(tmpdir), str(src_path)],
                check=True,
                timeout=120,
            )
            generated = tmpdir / f"{src_path.stem}.{target}"
            if not generated.exists():
                raise HTTPException(status_code=500, detail="LibreOffice did not produce output.")
            shutil.move(str(generated), str(out_path))
        elif src_ext == "pdf" and target == "docx":
            subprocess.run(
                ["libreoffice", "--headless", "--infilter=writer_pdf_import", "--convert-to", "docx", "--outdir", str(tmpdir), str(src_path)],
                check=True,
                timeout=120,
            )
            generated = tmpdir / f"{src_path.stem}.docx"
            shutil.move(str(generated), str(out_path))
        elif src_ext in MEDIA_EXTS or target in MEDIA_EXTS:
            subprocess.run(
                ["ffmpeg", "-y", "-i", str(src_path), str(out_path)],
                check=True,
                timeout=180,
            )
        elif src_ext in EBOOK_EXTS or target in EBOOK_EXTS:
            subprocess.run(
                ["ebook-convert", str(src_path), str(out_path)],
                check=True,
                timeout=180,
            )
        else:
            subprocess.run(
                ["convert", str(src_path), str(out_path)],
                check=True,
                timeout=120,
            )

        return FileResponse(path=str(out_path), filename=out_path.name, media_type="application/octet-stream")
    except subprocess.CalledProcessError as exc:
        raise HTTPException(status_code=500, detail=f"Conversion command failed: {exc}")
    except Exception as exc:
        raise HTTPException(status_code=500, detail=str(exc))
