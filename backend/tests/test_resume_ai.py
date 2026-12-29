"""Unit and API tests for IntelliCareer AI Resume Builder Gemini backend endpoints."""

from __future__ import annotations

import json
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.gemini_resume_service import GeminiResumeService, GeminiServiceError
from app.main import create_app
from app.models import AccountStatus, UserRole


class FakeAuthFirebaseService:
    def __init__(self) -> None:
        self.users: dict[str, dict[str, Any]] = {
            "student-1": {
                "uid": "student-1",
                "name": "Ananya Menon",
                "email": "ananya@college.edu",
                "role": UserRole.STUDENT.value,
                "accountStatus": AccountStatus.APPROVED.value,
            },
            "student-2": {
                "uid": "student-2",
                "name": "Rahul Nair",
                "email": "rahul@college.edu",
                "role": UserRole.STUDENT.value,
                "accountStatus": AccountStatus.APPROVED.value,
            },
            "pending-student": {
                "uid": "pending-student",
                "name": "Pending Student",
                "email": "pending@college.edu",
                "role": UserRole.STUDENT.value,
                "accountStatus": AccountStatus.PENDING.value,
            },
            "advisor-1": {
                "uid": "advisor-1",
                "name": "Dr. Priya",
                "email": "priya@college.edu",
                "role": UserRole.STAFF_ADVISOR.value,
                "accountStatus": AccountStatus.APPROVED.value,
            },
        }

    def require_approved_user(self, token: str) -> dict[str, Any]:
        from app.firebase_service import FirebaseServiceError

        mapping = {
            "student-1-token": "student-1",
            "student-2-token": "student-2",
            "pending-token": "pending-student",
            "advisor-token": "advisor-1",
        }
        uid = mapping.get(token)
        if not uid:
            raise FirebaseServiceError("Invalid token.", 401)
        user = self.users[uid]
        if user["accountStatus"] != AccountStatus.APPROVED.value:
            raise FirebaseServiceError("Approved account status is required.", 403)
        return user


SAMPLE_RESUME_CONTENT = {
    "personal_info": {"full_name": "Ananya Menon", "email": "ananya@college.edu"},
    "education": [{"degree": "B.Tech", "department": "Computer Science", "cgpa": 8.75}],
    "technical_skills": {
        "programming_languages": ["Python", "Dart"],
        "frameworks_and_tools": ["Flutter"],
        "other_skills": [],
    },
    "projects": [
        {
            "id": "p1",
            "title": "Resume Tool",
            "description": "Built a resume tool in Flutter.",
            "technologies": ["Flutter"],
        }
    ],
    "experience": [],
    "certifications": [],
    "training": [],
    "active_sections": ["personal_info", "education", "technical_skills", "projects"],
}


def _make_settings(api_key: str = "secret-gemini-key") -> Settings:
    return Settings(
        firebase_credentials_path="",
        firebase_project_id="intellicareer-8fc5f",
        allowed_origins=["http://localhost:8080"],
        gemini_api_key=api_key,
        gemini_model="gemini-2.5-flash",
    )


def test_resume_ai_requires_auth_student_role_and_ownership() -> None:
    app = create_app(
        service=FakeAuthFirebaseService(),  # type: ignore[arg-type]
        resume_ai_service=GeminiResumeService(_make_settings(api_key="")),
    )
    client = TestClient(app)

    # Missing auth
    assert (
        client.post(
            "/api/resume/assist-summary",
            json={"resumeContent": SAMPLE_RESUME_CONTENT},
        ).status_code
        == 401
    )

    # Pending student rejected
    assert (
        client.post(
            "/api/resume/assist-summary",
            headers={"Authorization": "Bearer pending-token"},
            json={"resumeContent": SAMPLE_RESUME_CONTENT},
        ).status_code
        == 403
    )

    # Non-student role rejected
    assert (
        client.post(
            "/api/resume/assist-summary",
            headers={"Authorization": "Bearer advisor-token"},
            json={"resumeContent": SAMPLE_RESUME_CONTENT},
        ).status_code
        == 403
    )

    # Cross-student resume access rejected
    assert (
        client.post(
            "/api/resume/assist-summary",
            headers={"Authorization": "Bearer student-1-token"},
            json={
                "resumeUserId": "student-2",
                "resumeContent": SAMPLE_RESUME_CONTENT,
            },
        ).status_code
        == 403
    )

    # Missing GEMINI_API_KEY returns safe 503 (no key leakage)
    resp = client.post(
        "/api/resume/assist-summary",
        headers={"Authorization": "Bearer student-1-token"},
        json={
            "resumeUserId": "student-1",
            "resumeContent": SAMPLE_RESUME_CONTENT,
        },
    )
    assert resp.status_code == 503
    assert "rule-based" in resp.json()["detail"].lower()


@pytest.mark.asyncio
async def test_gemini_service_uses_header_key_and_never_leaks_secret(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    captured_headers: dict[str, str] = {}
    captured_url = ""

    class FakeResponse:
        status_code = 200

        def json(self) -> dict[str, Any]:
            return {
                "candidates": [
                    {
                        "content": {
                            "parts": [
                                {
                                    "text": json.dumps(
                                        {
                                            "suggested_summary": "B.Tech Computer Science student skilled in Python and Flutter.",
                                            "notes": "Based strictly on supplied profile.",
                                        }
                                    )
                                }
                            ]
                        }
                    }
                ]
            }

    class FakeAsyncClient:
        def __init__(self, *args: Any, **kwargs: Any) -> None:
            pass

        async def __aenter__(self) -> "FakeAsyncClient":
            return self

        async def __aexit__(self, *args: Any) -> None:
            return None

        async def post(self, url: str, headers: dict[str, str], json: dict[str, Any]) -> FakeResponse:
            nonlocal captured_url, captured_headers
            captured_url = url
            captured_headers = dict(headers)
            return FakeResponse()

    monkeypatch.setattr(httpx, "AsyncClient", FakeAsyncClient)

    service = GeminiResumeService(_make_settings(api_key="super-secret-do-not-leak"))
    result = await service.assist_summary(resume_content=SAMPLE_RESUME_CONTENT)

    assert "super-secret-do-not-leak" not in captured_url
    assert captured_headers.get("x-goog-api-key") == "super-secret-do-not-leak"
    assert "Python and Flutter" in result.suggestedSummary


@pytest.mark.asyncio
async def test_gemini_service_handles_auth_and_rate_limit_without_key_leak(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    for status_code, expected_http in [(401, 502), (429, 429)]:
        class FakeResponse:
            def __init__(self, code: int) -> None:
                self.status_code = code

        class FakeAsyncClient:
            def __init__(self, *args: Any, **kwargs: Any) -> None:
                pass

            async def __aenter__(self) -> "FakeAsyncClient":
                return self

            async def __aexit__(self, *args: Any) -> None:
                return None

            async def post(self, *args: Any, **kwargs: Any) -> FakeResponse:
                return FakeResponse(status_code)

        monkeypatch.setattr(httpx, "AsyncClient", FakeAsyncClient)
        service = GeminiResumeService(_make_settings(api_key="super-secret-key"))
        with pytest.raises(GeminiServiceError) as exc_info:
            await service.generate_suggestions(resume_content=SAMPLE_RESUME_CONTENT)
        assert exc_info.value.status_code == expected_http
        assert "super-secret-key" not in exc_info.value.message


def test_unified_build_and_improve_enforces_auth_and_returns_503_when_unconfigured() -> None:
    app = create_app(
        service=FakeAuthFirebaseService(),  # type: ignore[arg-type]
        resume_ai_service=GeminiResumeService(_make_settings(api_key="")),
    )
    client = TestClient(app)

    assert (
        client.post(
            "/api/resume/build-and-improve",
            json={"resumeContent": SAMPLE_RESUME_CONTENT},
        ).status_code
        == 401
    )
    assert (
        client.post(
            "/api/resume/build-and-improve",
            headers={"Authorization": "Bearer student-1-token"},
            json={
                "resumeUserId": "student-2",
                "resumeContent": SAMPLE_RESUME_CONTENT,
            },
        ).status_code
        == 403
    )
    resp = client.post(
        "/api/resume/build-and-improve",
        headers={"Authorization": "Bearer student-1-token"},
        json={
            "resumeUserId": "student-1",
            "resumeContent": SAMPLE_RESUME_CONTENT,
        },
    )
    assert resp.status_code == 503
