"""Application configuration for IntelliCareer backend services."""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path
from dotenv import load_dotenv

BACKEND_DIR = Path(__file__).resolve().parents[1]
load_dotenv(dotenv_path=BACKEND_DIR / ".env", override=False)
load_dotenv(override=False)

DEFAULT_FIREBASE_PROJECT_ID = "intellicareer-8fc5f"
DEFAULT_ALLOWED_ORIGINS = (
    "http://localhost:3000",
    "http://localhost:8080",
    "http://127.0.0.1:8080",
    "https://intellicareer-8fc5f.web.app",
    "https://intellicareer-8fc5f.firebaseapp.com",
)


@dataclass(frozen=True)
class Settings:
    firebase_credentials_path: str
    firebase_project_id: str
    allowed_origins: list[str]
    firebase_storage_bucket: str = ""
    environment: str = "development"
    gemini_api_key: str = ""
    gemini_model: str = "gemini-2.5-flash"
    gemini_timeout_seconds: float = 25.0


def get_settings() -> Settings:
    raw_origins = os.getenv("ALLOWED_ORIGINS")
    if raw_origins:
        origins = [
            origin.strip()
            for origin in raw_origins.split(",")
            if origin.strip() and origin.strip() != "*"
        ]
    else:
        origins = list(DEFAULT_ALLOWED_ORIGINS)
    if not origins:
        origins = list(DEFAULT_ALLOWED_ORIGINS)

    project_id = os.getenv("FIREBASE_PROJECT_ID", "").strip() or DEFAULT_FIREBASE_PROJECT_ID
    raw_timeout = os.getenv("GEMINI_TIMEOUT_SECONDS", "").strip()
    try:
        gemini_timeout = float(raw_timeout) if raw_timeout else 25.0
    except ValueError:
        gemini_timeout = 25.0
    gemini_timeout = max(5.0, min(gemini_timeout, 60.0))

    return Settings(
        firebase_credentials_path=os.getenv("FIREBASE_CREDENTIALS_PATH", "").strip(),
        firebase_project_id=project_id,
        allowed_origins=origins,
        firebase_storage_bucket=os.getenv("FIREBASE_STORAGE_BUCKET", "").strip(),
        environment=os.getenv("ENVIRONMENT", "development").strip() or "development",
        gemini_api_key=os.getenv("GEMINI_API_KEY", "").strip(),
        gemini_model=os.getenv("GEMINI_MODEL", "").strip() or "gemini-2.5-flash",
        gemini_timeout_seconds=gemini_timeout,
    )
