"""Pydantic schemas for IntelliCareer AI Resume Builder Gemini assistance."""

from __future__ import annotations

from typing import Any, Optional

from pydantic import BaseModel, Field


class ResumeSummaryAssistRequest(BaseModel):
    """Request to generate or improve a professional summary strictly from resume data."""

    resumeUserId: Optional[str] = None
    resumeContent: dict[str, Any] = Field(..., description="Structured rule-based ResumeContent JSON")
    currentSummary: Optional[str] = Field(default=None, max_length=2000)
    targetRole: Optional[str] = Field(default=None, max_length=150)


class ResumeImproveContentRequest(BaseModel):
    """Request to improve wording of one specific resume field without inventing facts."""

    resumeUserId: Optional[str] = None
    section: str = Field(..., min_length=1, max_length=60)
    targetId: Optional[str] = Field(default=None, max_length=120)
    fieldLabel: str = Field(default="Description", max_length=80)
    originalText: str = Field(..., min_length=3, max_length=4000)
    context: Optional[dict[str, Any]] = None


class ResumeSuggestionsRequest(BaseModel):
    """Request for structured AI improvement suggestions across the resume."""

    resumeUserId: Optional[str] = None
    resumeContent: dict[str, Any] = Field(..., description="Structured rule-based ResumeContent JSON")


class ResumeSuggestionItem(BaseModel):
    id: str
    section: str
    target_id: Optional[str] = None
    category: str
    title: str
    description: str
    original_text: str = ""
    suggested_text: str = ""
    status: str = "pending"
    source: str = "gemini"
    created_at: str = ""


class ResumeSummaryAssistResponse(BaseModel):
    model: str
    source: str = "gemini"
    suggestedSummary: str
    notes: str = ""


class ResumeImproveContentResponse(BaseModel):
    model: str
    source: str = "gemini"
    section: str
    targetId: Optional[str] = None
    originalText: str
    improvedText: str
    rationale: str = ""


class ResumeSuggestionsResponse(BaseModel):
    model: str
    source: str = "gemini"
    suggestions: list[ResumeSuggestionItem]


class ResumeBuildAndImproveRequest(BaseModel):
    """Unified request combining summary polish, description improvements, and suggestions."""

    resumeUserId: Optional[str] = None
    resumeContent: dict[str, Any] = Field(
        ..., description="Structured rule-based ResumeContent JSON"
    )
    targetRole: Optional[str] = Field(default=None, max_length=150)


class ResumeBuildAndImproveResponse(BaseModel):
    model: str
    source: str = "gemini"
    notes: str = ""
    suggestions: list[ResumeSuggestionItem]
