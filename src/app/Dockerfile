# Build stage: install dependencies only.
FROM python:3.12-slim-bookworm AS builder
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# Final stage: app code only, non-root user, port 8080.
FROM python:3.12-slim-bookworm
RUN useradd -m appuser
WORKDIR /app
COPY --from=builder /install /usr/local
COPY main.py .
COPY items.py .
COPY static ./static
USER appuser
EXPOSE 8080
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8080"]
