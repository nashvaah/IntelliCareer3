"""Secure Google Gemini API integration for IntelliCareer AI Resume Builder.

Responsibilities:
- Provide professional summary suggestions based strictly on real student data.
- Rewrite student-provided descriptions for clarity, grammar, and professionalism.
- Produce structured, reviewable improvement suggestions.

Does NOT replace the Rule-Based Resume Generation Algorithm.
Never exposes GEMINI_API_KEY in logs, URLs, responses, or error messages.
"""

from __future__ import annotations

from datetime import datetime, timezone
import json
import uuid
from typing import Any

import httpx

from .config import Settings
from .resume_models import (
    ResumeBuildAndImproveResponse,
    ResumeImproveContentResponse,
    ResumeSuggestionItem,
    ResumeSuggestionsResponse,
    ResumeSummaryAssistResponse,
)

SYSTEM_GROUNDING_INSTRUCTION = (
    "You are a factual academic resume writing assistant for IntelliCareer. "
    "You MUST follow these strict rules:\n"
    "1. NEVER invent, fabricate, or assume any qualification, degree, college, CGPA, "
    "grade, technical skill, programming language, project, certification, workshop, "
    "company, internship, job title, achievement, metric, or percentage.\n"
    "2. Use ONLY facts explicitly present in the provided JSON/text.\n"
    "3. If information is missing, leave it out or explicitly advise the student to "
    "add it themselves — never fill gaps with placeholders or made-up examples claiming "
    "they apply to the student.\n"
    "4. Keep language clear, concise, professional, and suitable for campus placement resumes.\n"
    "5. Always return valid JSON matching the exact requested schema."
)

ALLOWED_SUGGESTION_SECTIONS = {
    "personal_info",
    "professional_summary",
    "education",
    "technical_skills",
    "projects",
    "experience",
    "certifications",
    "training",
    "general",
}


class GeminiServiceError(Exception):
    """Sanitized error safe to return in HTTP responses."""

    def __init__(self, message: str, status_code: int = 502) -> None:
        super().__init__(message)
        self.message = message
        self.status_code = status_code


def _extract_factual_snapshot(resume_content: dict[str, Any]) -> dict[str, Any]:
    """Strip internal metadata so Gemini receives only clean verified resume facts."""
    return {
        "personal_info": resume_content.get("personal_info", {}),
        "professional_summary": resume_content.get("professional_summary", ""),
        "education": resume_content.get("education", []),
        "technical_skills": resume_content.get("technical_skills", {}),
        "projects": resume_content.get("projects", []),
        "experience": resume_content.get("experience", []),
        "certifications": resume_content.get("certifications", []),
        "training": resume_content.get("training", []),
        "active_sections": resume_content.get("active_sections", []),
    }


def _clean_json_text(raw: str) -> str:
    text = raw.strip()
    if text.startswith("```"):
        lines = text.splitlines()
        if lines and lines[0].startswith("```"):
            lines = lines[1:]
        if lines and lines[-1].strip() == "```":
            lines = lines[:-1]
        text = "\n".join(lines).strip()
    return text


class GeminiResumeService:
    """Async client wrapper for Google AI Studio Gemini REST API."""

    def __init__(self, settings: Settings) -> None:
        self._api_key = settings.gemini_api_key.strip()
        self._model = settings.gemini_model.strip() or "gemini-2.5-flash"
        self._timeout = settings.gemini_timeout_seconds

    @property
    def model(self) -> str:
        return self._model

    def _require_key(self) -> str:
        if not self._api_key:
            raise GeminiServiceError(
                "Gemini AI assistance is not configured on the backend yet. "
                "Your rule-based resume builder remains fully functional.",
                status_code=503,
            )
        return self._api_key

    async def _generate_json(self, prompt: str) -> dict[str, Any]:
        api_key = self._require_key()
        url = (
            "https://generativelanguage.googleapis.com/v1beta/models/"
            f"{self._model}:generateContent"
        )
        payload = {
            "system_instruction": {
                "parts": [{"text": SYSTEM_GROUNDING_INSTRUCTION}],
            },
            "contents": [
                {
                    "role": "user",
                    "parts": [{"text": prompt}],
                }
            ],
            "generationConfig": {
                "temperature": 0.2,
                "responseMimeType": "application/json",
            },
        }
        headers = {
            "Content-Type": "application/json",
            # Send API key in header instead of query string to avoid leaking in URL logs.
            "x-goog-api-key": api_key,
        }

        try:
            async with httpx.AsyncClient(timeout=self._timeout) as client:
                response = await client.post(url, headers=headers, json=payload)
        except httpx.TimeoutException as exc:
            raise GeminiServiceError(
                "The AI service timed out. Your edits are preserved—please retry shortly.",
                status_code=504,
            ) from exc
        except httpx.RequestError as exc:
            raise GeminiServiceError(
                "Could not reach the Gemini AI service right now. "
                "Please check backend connectivity and try again.",
                status_code=502,
            ) from exc

        if response.status_code in (401, 403):
            raise GeminiServiceError(
                "Gemini API authentication failed on the backend. "
                "Please contact an administrator to verify the backend API configuration.",
                status_code=502,
            )
        if response.status_code == 429:
            raise GeminiServiceError(
                "Gemini API quota or rate limit reached. Please wait a moment and try again.",
                status_code=429,
            )
        if response.status_code >= 400:
            raise GeminiServiceError(
                f"Gemini AI service returned an error (HTTP {response.status_code}). "
                "Your rule-based resume remains unaffected.",
                status_code=502,
            )

        try:
            body = response.json()
            candidates = body.get("candidates") or []
            if not candidates:
                raise ValueError("No candidate response returned.")
            parts = candidates[0].get("content", {}).get("parts") or []
            if not parts or "text" not in parts[0]:
                raise ValueError("Missing text content in Gemini response.")
            parsed = json.loads(_clean_json_text(parts[0]["text"]))
            if not isinstance(parsed, dict):
                raise ValueError("Expected JSON object.")
            return parsed
        except (ValueError, KeyError, IndexError, TypeError) as exc:
            raise GeminiServiceError(
                "Received an unexpected response format from the AI service. Please try again.",
                status_code=502,
            ) from exc

    async def assist_summary(
        self,
        *,
        resume_content: dict[str, Any],
        current_summary: str | None = None,
        target_role: str | None = None,
    ) -> ResumeSummaryAssistResponse:
        snapshot = _extract_factual_snapshot(resume_content)
        prompt = (
            "Write a concise, professional 2-3 sentence resume summary or career objective "
            "using ONLY the verified student facts below. Do NOT invent any skill, CGPA, "
            "college, project, certification, or experience not listed.\n"
            f"Target role (optional): {target_role or 'Not specified'}\n"
            f"Current draft summary (optional): {current_summary or 'None'}\n"
            f"Verified Resume Data JSON:\n{json.dumps(snapshot, ensure_ascii=False)}\n\n"
            'Return JSON with keys: "suggested_summary" (string), "notes" (string explaining '
            "what verified details were emphasized or what factual info the student could add)."
        )
        data = await self._generate_json(prompt)
        summary = str(data.get("suggested_summary") or "").strip()
        if not summary:
            raise GeminiServiceError(
                "The AI service did not return a usable summary. Please try again.",
                status_code=502,
            )
        notes = str(data.get("notes") or "").strip()
        return ResumeSummaryAssistResponse(
            model=self._model,
            suggestedSummary=summary,
            notes=notes,
        )

    async def improve_content(
        self,
        *,
        section: str,
        field_label: str,
        original_text: str,
        target_id: str | None = None,
        context: dict[str, Any] | None = None,
    ) -> ResumeImproveContentResponse:
        safe_section = section if section in ALLOWED_SUGGESTION_SECTIONS else "general"
        context_block = (
            json.dumps(context, ensure_ascii=False)[:2000] if context else "{}"
        )
        prompt = (
            f"Rewrite the student's existing {field_label} for the '{safe_section}' resume section "
            "to improve grammar, clarity, readability, and professional tone.\n"
            "STRICT RULE: Preserve all factual meaning. Do NOT invent numbers, metrics, "
            "technologies, responsibilities, awards, or outcomes that are not in the original text "
            "or context.\n\n"
            f"Context JSON: {context_block}\n"
            f"Original Text:\n{original_text.strip()}\n\n"
            'Return JSON with keys: "improved_text" (string), "rationale" (short string).'
        )
        data = await self._generate_json(prompt)
        improved = str(data.get("improved_text") or "").strip()
        if not improved:
            raise GeminiServiceError(
                "The AI service did not return improved text. Your original text is unchanged.",
                status_code=502,
            )
        rationale = str(data.get("rationale") or "").strip()
        return ResumeImproveContentResponse(
            model=self._model,
            section=safe_section,
            targetId=target_id,
            originalText=original_text.strip(),
            improvedText=improved,
            rationale=rationale,
        )

    async def generate_suggestions(
        self,
        *,
        resume_content: dict[str, Any],
    ) -> ResumeSuggestionsResponse:
        snapshot = _extract_factual_snapshot(resume_content)
        prompt = (
            "Analyze the structured student resume JSON below and provide 3 to 6 actionable, "
            "honest improvement suggestions covering: missing or incomplete sections, unclear "
            "project or experience descriptions, skills presentation, grammar/wording, and "
            "professional summary polish.\n"
            "STRICT RULES:\n"
            "- NEVER invent facts, metrics, certifications, degrees, or experience.\n"
            "- Only populate 'suggested_text' when rewriting text that ALREADY exists in the JSON "
            "(for example, improving the existing professional_summary or an existing project/experience description). "
            "For missing sections, keep 'suggested_text' as an empty string '' and explain what the student should provide.\n"
            "- When targeting a specific project or experience entry, set 'target_id' to its exact 'id' from the JSON.\n"
            "- Allowed 'section' values: personal_info, professional_summary, education, technical_skills, projects, experience, certifications, training, general.\n\n"
            f"Verified Resume Data JSON:\n{json.dumps(snapshot, ensure_ascii=False)}\n\n"
            'Return JSON with key "suggestions" containing a list of objects with keys: '
            '"section", "target_id" (string or null), "category", "title", "description", '
            '"original_text", "suggested_text".'
        )
        data = await self._generate_json(prompt)
        raw_items = data.get("suggestions")
        if not isinstance(raw_items, list):
            raise GeminiServiceError(
                "The AI service returned suggestions in an unexpected format.",
                status_code=502,
            )

        now_iso = datetime.now(timezone.utc).isoformat()
        suggestions: list[ResumeSuggestionItem] = []
        for idx, item in enumerate(raw_items[:8]):
            if not isinstance(item, dict):
                continue
            title = str(item.get("title") or "").strip()
            description = str(item.get("description") or "").strip()
            if not title or not description:
                continue
            section = str(item.get("section") or "general").strip()
            if section not in ALLOWED_SUGGESTION_SECTIONS:
                section = "general"
            target_id_raw = item.get("target_id")
            target_id = str(target_id_raw).strip() if target_id_raw else None
            suggestions.append(
                ResumeSuggestionItem(
                    id=f"gem_{uuid.uuid4().hex[:10]}_{idx}",
                    section=section,
                    target_id=target_id,
                    category=str(item.get("category") or "Improvement").strip()[:40],
                    title=title[:120],
                    description=description[:600],
                    original_text=str(item.get("original_text") or "").strip()[:2000],
                    suggested_text=str(item.get("suggested_text") or "").strip()[:2000],
                    status="pending",
                    source="gemini",
                    created_at=now_iso,
                )
            )

        return ResumeSuggestionsResponse(
            model=self._model,
            suggestions=suggestions,
        )

    async def build_and_improve_resume(
        self,
        *,
        resume_content: dict[str, Any],
        target_role: str | None = None,
    ) -> ResumeBuildAndImproveResponse:
        """Unified single-call Gemini assistance: summary, descriptions, wording & suggestions."""
        snapshot = _extract_factual_snapshot(resume_content)
        prompt = (
            "You are assisting the IntelliCareer Rule-Based Resume Generator in ONE unified pass.\n"
            "Analyze the verified student resume JSON below and return:\n"
            "1. An improved professional summary suggestion (targeting section 'professional_summary', "
            "with 'original_text' set to the current professional_summary and 'suggested_text' set to a "
            "concise 2-3 sentence summary grounded ONLY in verified facts).\n"
            "2. Improved wording suggestions for existing project descriptions (section 'projects', "
            "exact 'target_id' from the JSON) and existing experience descriptions (section 'experience', "
            "exact 'target_id' from the JSON) where wording, clarity, or grammar can be improved.\n"
            "3. Actionable suggestions covering missing or incomplete resume sections, skills presentation, "
            "or clarity (keep 'suggested_text' empty '' when the student must supply new facts).\n\n"
            "STRICT ACCURACY RULES:\n"
            "- NEVER invent degrees, colleges, CGPA, skills, programming languages, projects, "
            "certifications, internships, job titles, companies, metrics, or achievements.\n"
            "- Use ONLY facts explicitly present in the JSON.\n"
            "- Allowed 'section' values: personal_info, professional_summary, education, "
            "technical_skills, projects, experience, certifications, training, general.\n"
            f"Target role (optional): {target_role or 'Not specified'}\n\n"
            f"Verified Resume Data JSON:\n{json.dumps(snapshot, ensure_ascii=False)}\n\n"
            'Return JSON with keys:\n'
            '- "notes" (short summary string describing what was reviewed)\n'
            '- "suggestions" (list of objects with keys: "section", "target_id" (string or null), '
            '"category", "title", "description", "original_text", "suggested_text")'
        )
        data = await self._generate_json(prompt)
        raw_items = data.get("suggestions")
        if not isinstance(raw_items, list):
            raise GeminiServiceError(
                "The AI service returned suggestions in an unexpected format.",
                status_code=502,
            )

        now_iso = datetime.now(timezone.utc).isoformat()
        suggestions: list[ResumeSuggestionItem] = []
        for idx, item in enumerate(raw_items[:12]):
            if not isinstance(item, dict):
                continue
            title = str(item.get("title") or "").strip()
            description = str(item.get("description") or "").strip()
            if not title or not description:
                continue
            section = str(item.get("section") or "general").strip()
            if section not in ALLOWED_SUGGESTION_SECTIONS:
                section = "general"
            target_id_raw = item.get("target_id")
            target_id = str(target_id_raw).strip() if target_id_raw else None
            suggestions.append(
                ResumeSuggestionItem(
                    id=f"gem_uni_{uuid.uuid4().hex[:10]}_{idx}",
                    section=section,
                    target_id=target_id,
                    category=str(item.get("category") or "Improvement").strip()[:40],
                    title=title[:120],
                    description=description[:600],
                    original_text=str(item.get("original_text") or "").strip()[:2000],
                    suggested_text=str(item.get("suggested_text") or "").strip()[:2000],
                    status="pending",
                    source="gemini",
                    created_at=now_iso,
                )
            )

        return ResumeBuildAndImproveResponse(
            model=self._model,
            notes=str(data.get("notes") or "").strip()[:400],
            suggestions=suggestions,
        )
