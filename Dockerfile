# ---- builder: crear ruedas para dependencias ----
FROM python:3.14-slim AS builder
RUN apt-get update && \
    apt-get install -y --no-install-recommends build-essential gcc libpq-dev && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /wheels
COPY requirements.txt .
RUN pip install --upgrade pip setuptools wheel && \
    pip wheel --wheel-dir /wheels -r requirements.txt

# ---- final: imagen runtime ligera ----
FROM python:3.14-slim

# crear un usuario no-root (mejor para seguridad)
RUN useradd --create-home appuser

WORKDIR /app

# Copiar wheels desde builder e instalar sin acceso a internet (más reproducible)
COPY --from=builder /wheels /wheels
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-index --find-links=/wheels -r requirements.txt && \
    rm -rf /wheels

# Copiamos el código del proyecto
COPY . .

# Cambiamos al directorio donde está manage.py
WORKDIR /app/core

ENV DJANGO_SETTINGS_MODULE=core.settings
ENV PYTHONUNBUFFERED=1

# Asegúrate en settings.py que STATIC_ROOT esté definido, p.e.:
# STATIC_ROOT = BASE_DIR / "static"

# --- Aquí ejecutamos collectstatic durante el build ---
# Ejecutar como root (antes de cambiar a appuser) para que pueda escribir en /app/static
RUN python manage.py collectstatic --no-input || true

# Crear directorio para staticfiles y asignar permisos al usuario no-root
RUN mkdir -p /app/static && chown -R appuser:appuser /app

# Cambiar a usuario no-root
USER appuser

EXPOSE 8000

CMD ["gunicorn", "core.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "3"]