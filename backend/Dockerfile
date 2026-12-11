# NutriScan backend for cloud hosting (e.g. Render). Includes the Tesseract OCR engine.
# Secrets are NOT baked in: the host provides SUPABASE_URL (not a secret) as an environment variable.
FROM python:3.14-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends tesseract-ocr tesseract-ocr-eng libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app ./app

ENV ENVIRONMENT=production \
    PYTHONUNBUFFERED=1 \
    OMP_THREAD_LIMIT=1
# OMP_THREAD_LIMIT=1: the free server has a fraction of one CPU, so Tesseract's extra
# threads would only add overhead.
# Hosts such as Render tell the app which port to listen on through $PORT.
CMD ["sh", "-c", "uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000} --proxy-headers"]
