# ============================================================
# FRONTEND BUILDERS
# ============================================================

# FRAS -------------------------------------------------------
FROM node:20-alpine AS fras-frontend-builder

RUN apk add --no-cache git

WORKDIR /app

RUN git clone --depth 1 https://github.com/vinaykatikireddy/facial-recognition-attendance-system.git facial-recognition-attendance-system

WORKDIR /app/facial-recognition-attendance-system/frontend

RUN npm ci
RUN npm run build


# WEBPROBE --------------------------------------------
FROM node:20-alpine AS webprobe-frontend-builder

RUN apk add --no-cache git

WORKDIR /app

RUN git clone --depth 1 https://github.com/vinaykatikireddy/webprobe.git webprobe

WORKDIR /app/webprobe/frontend

RUN npm ci

ARG VITE_WP_BASE_URL
ENV VITE_WP_BASE_URL=${VITE_WP_BASE_URL}

RUN npm run build


# ============================================================
# FINAL IMAGE
# ============================================================
FROM python:3.11-slim

WORKDIR /app

# Install system packages
RUN apt-get update && apt-get install -y --no-install-recommends \
    git \
    nginx \
    supervisor \
    curl \
    libxcb1 \
    libxext6 \
    libsm6 \
    libxrender1 \
    ffmpeg \
    libgl1 \
    gcc \
    python3-dev \
    fuse-overlayfs \
    libglib2.0-0 \
    libpango-1.0-0 \
    libpango1.0-dev \
    libharfbuzz-dev \
    shared-mime-info \
    libgdk-pixbuf-xlib-2.0-0 \
    libpangocairo-1.0-0 \
    default-jre-headless \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Install OWASP ZAP (headless daemon)
ARG ZAP_VERSION=2.17.1
RUN mkdir -p /opt/zap \
    && curl -fsSL "https://github.com/zaproxy/zaproxy/releases/download/v${ZAP_VERSION}/ZAP_${ZAP_VERSION}_Linux.tar.gz" -o /tmp/zap.tar.gz \
    && tar -xzf /tmp/zap.tar.gz -C /opt/zap --strip-components=1 \
    && rm -f /tmp/zap.tar.gz

# ============================================================
# COPY APPLICATION SOURCE CODE
# ============================================================

COPY --from=fras-frontend-builder \
    /app/facial-recognition-attendance-system \
    /app/facial-recognition-attendance-system

COPY --from=webprobe-frontend-builder \
    /app/webprobe \
    /app/webprobe

# ============================================================
# SETUP BACKENDS WITH VENVs
# ============================================================

# FRAS -------------------------------------------------------

RUN python3 -m venv /opt/venv-fras

RUN /opt/venv-fras/bin/pip install --no-cache-dir -r /app/facial-recognition-attendance-system/backend/requirements.txt


# WEBPROBE --------------------------------------------

RUN python3 -m venv /opt/venv-webprobe

RUN /opt/venv-webprobe/bin/pip install --no-cache-dir --upgrade pip setuptools wheel poetry

WORKDIR /app/webprobe/backend

ENV VIRTUAL_ENV=/opt/venv-webprobe
ENV PATH="/opt/venv-webprobe/bin:$PATH"

ENV POETRY_VIRTUALENVS_CREATE=false

RUN /opt/venv-webprobe/bin/python -m pip install --upgrade pip setuptools wheel attrs
RUN poetry install --only main --no-root --no-interaction --no-ansi

# ============================================================
# COPY BUILT FRONTENDS
# ============================================================
COPY --from=fras-frontend-builder /app/facial-recognition-attendance-system/frontend/dist /var/www/fras

COPY --from=webprobe-frontend-builder /app/webprobe/frontend/dist /var/www/webprobe


# ============================================================
# CONFIGURATION FILES
# ============================================================
COPY nginx.conf /etc/nginx/nginx.conf

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf

# BLOG and STATIC files
COPY blog /app/blog
COPY static /app/static

# ID Card
RUN git clone --depth 1 https://github.com/vinaykatikireddy/college-id-card-generator /app/static/id-card

# ============================================================
# PORTS
# ============================================================
EXPOSE 80
EXPOSE 7860


CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf"]
