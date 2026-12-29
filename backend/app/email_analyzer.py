"""Recruitment email analysis service (LLM-backed when configured, deterministic fallback)."""

from __future__ import annotations

import json
import os
import re
from typing import Any

import httpx

ALLOWED_DEPARTMENTS: tuple[str, ...] = (
    "Information Technology",
    "Computer Science",
    "Electrical and Electronics",
    "Electrical and Communication",
    "Mechanical",
    "Robotics & Artificial Intelligence",
)

KNOWN_SKILLS: tuple[str, ...] = (
    "Python",
    "Java",
    "Dart",
    "Flutter",
    "JavaScript",
    "TypeScript",
    "React",
    "Node.js",
    "SQL",
    "MySQL",
    "PostgreSQL",
    "MongoDB",
    "HTML",
    "CSS",
    "C++",
    "C#",
    "Machine Learning",
    "Artificial Intelligence",
    "Data Structures",
    "DSA",
    "Algorithms",
    "AWS",
    "Azure",
    "Docker",
    "Git",
    "REST API",
    "Spring Boot",
    "Django",
    "FastAPI",
)


def _find_match(pattern: str, text: str) -> str:
    match = re.search(pattern, text, re.IGNORECASE | re.MULTILINE)
    if match:
        val = match.group(1).strip(" \t\r\n:;-–|")
        return val if val else "Not specified"
    return "Not specified"


def deterministic_parse_recruitment_email(email_text: str) -> dict[str, Any]:
    """Extract only explicitly present information without inventing missing values."""
    text = email_text.strip()
    lower = text.lower()

    company_name = _find_match(
        r"(?:company(?:\s+name)?|organization|employer)\s*[:\-]\s*([^\n\r]+)",
        text,
    )
    if company_name == "Not specified":
        m = re.search(
            r"from\s+([A-Z][A-Za-z0-9&.\- ]{2,40})(?:\s+for|\s+is\s+hiring|,|\n)",
            text,
        )
        if m:
            company_name = m.group(1).strip()

    website = _find_match(r"(https?://[^\s,;)\]>]+)", text)
    contact_email = _find_match(r"([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})", text)
    contact_phone = _find_match(r"((?:\+91[\s\-]?)?[6-9][0-9]{9})", text)

    job_title = _find_match(
        r"(?:job\s*title|role|position|designation)\s*[:\-]\s*([^\n\r]+)",
        text,
    )
    location = _find_match(r"(?:location|work\s*location|place)\s*[:\-]\s*([^\n\r]+)", text)
    employment_type = _find_match(
        r"(?:employment\s*type|job\s*type|type)\s*[:\-]\s*([^\n\r]+)",
        text,
    )
    if employment_type == "Not specified":
        for label in ("Full-Time", "Internship", "Contract", "Part-Time"):
            if label.lower() in lower:
                employment_type = label
                break

    vacancies = _find_match(
        r"(?:vacancies|openings|positions|no\.?\s*of\s*positions)\s*[:\-]\s*([0-9]+)",
        text,
    )
    salary = _find_match(
        r"(?:ctc|package|salary|stipend|compensation)\s*[:\-]\s*([^\n\r]+)",
        text,
    )
    min_cgpa = _find_match(
        r"(?:min(?:imum)?\s*cgpa|cgpa(?:\s*cutoff)?)\s*[:\-]?\s*([0-9]+(?:\.[0-9]+)?)",
        text,
    )
    backlogs = _find_match(
        r"(?:backlog(?:s)?(?:\s+restrictions?)?|active\s+backlogs?)\s*[:\-]\s*([^\n\r]+)",
        text,
    )
    if backlogs == "Not specified" and "no active backlog" in lower:
        backlogs = "No active backlogs"
    elif backlogs == "Not specified" and "no backlog" in lower:
        backlogs = "No backlogs allowed"

    degree = _find_match(r"(?:degree|qualification(?:s)?)\s*[:\-]\s*([^\n\r]+)", text)
    experience = _find_match(r"(?:experience)\s*[:\-]\s*([^\n\r]+)", text)
    deadline = _find_match(
        r"(?:application\s*deadline|last\s*date(?:\s*to\s*apply)?|apply\s*by|deadline)\s*[:\-]\s*([^\n\r]+)",
        text,
    )
    recruitment_date = _find_match(
        r"(?:recruitment\s*date|drive\s*date|interview\s*date|event\s*date)\s*[:\-]\s*([^\n\r]+)",
        text,
    )
    selection_process = _find_match(
        r"(?:selection\s*process|rounds|stages)\s*[:\-]\s*([^\n\r]+)",
        text,
    )

    skills = [
        skill
        for skill in KNOWN_SKILLS
        if re.search(rf"\b{re.escape(skill)}\b", text, re.IGNORECASE)
    ]

    departments: list[str] = []
    dept_aliases = {
        "Information Technology": ["information technology", r"\bit\b"],
        "Computer Science": ["computer science", r"\bcse\b", r"\bcs\b"],
        "Electrical and Electronics": ["electrical and electronics", r"\beee\b"],
        "Electrical and Communication": ["electrical and communication", "electronics and communication", r"\bece\b"],
        "Mechanical": ["mechanical", r"\bme\b"],
        "Robotics & Artificial Intelligence": ["robotics", "artificial intelligence", r"\brai\b"],
    }
    for dept, aliases in dept_aliases.items():
        if any(re.search(a, lower) for a in aliases):
            departments.append(dept)

    batches = sorted(set(re.findall(r"\b(20[2-3][0-9](?:\s*[\-–]\s*20[2-3][0-9])?)\b", text)))

    summary_parts = []
    if company_name != "Not specified":
        summary_parts.append(f"Company: {company_name}")
    if job_title != "Not specified":
        summary_parts.append(f"Role: {job_title}")
    if salary != "Not specified":
        summary_parts.append(f"CTC/Salary: {salary}")
    if deadline != "Not specified":
        summary_parts.append(f"Deadline: {deadline}")
    summary = (
        " | ".join(summary_parts)
        if summary_parts
        else "Parsed available fields from the recruitment email. Please review and complete missing details."
    )

    return {
        "analysisMode": "deterministic_parser",
        "analysisNotice": (
            "LLM API key is not configured on the backend; extracted fields were parsed "
            "deterministically from explicit text only. Review and verify all fields before saving."
        ),
        "companyName": company_name,
        "companyWebsite": website,
        "contactDetails": (
            " | ".join(v for v in (contact_email, contact_phone) if v != "Not specified")
            or "Not specified"
        ),
        "contactEmail": contact_email,
        "contactPhone": contact_phone,
        "jobTitle": job_title,
        "jobDescription": text[:1500] if text else "Not specified",
        "jobLocation": location,
        "employmentType": employment_type,
        "vacancies": vacancies,
        "salary": salary,
        "requiredQualifications": degree,
        "requiredSkills": skills,
        "requiredExperience": experience,
        "eligibleDepartments": departments,
        "requiredDegree": degree,
        "minCgpa": min_cgpa,
        "eligibleGraduationYears": batches,
        "backlogRestrictions": backlogs,
        "otherEligibility": "Not specified",
        "applicationDeadline": deadline,
        "recruitmentDate": recruitment_date,
        "selectionProcess": selection_process,
        "onlineAssessmentDetails": _find_match(r"(?:online\s*(?:assessment|test)|aptitude\s*test)\s*[:\-]\s*([^\n\r]+)", text),
        "technicalInterviewDetails": _find_match(r"(?:technical\s*interview)\s*[:\-]\s*([^\n\r]+)", text),
        "hrInterviewDetails": _find_match(r"(?:hr\s*interview)\s*[:\-]\s*([^\n\r]+)", text),
        "otherImportantDates": "Not specified",
        "recruitmentSummary": summary,
    }


async def analyze_recruitment_email(email_text: str) -> dict[str, Any]:
    """Analyze email using backend-configured Gemini/OpenAI key when present."""
    gemini_key = os.getenv("GEMINI_API_KEY", "").strip()
    if gemini_key:
        prompt = (
            "Extract recruitment details strictly from this email as JSON. "
            "Never invent values; use 'Not specified' for missing strings, [] for missing arrays. "
            "Keys: companyName, companyWebsite, contactEmail, contactPhone, contactDetails, "
            "jobTitle, jobDescription, jobLocation, employmentType, vacancies, salary, "
            "requiredQualifications, requiredSkills, requiredExperience, eligibleDepartments, "
            "requiredDegree, minCgpa, eligibleGraduationYears, backlogRestrictions, "
            "otherEligibility, applicationDeadline, recruitmentDate, selectionProcess, "
            "onlineAssessmentDetails, technicalInterviewDetails, hrInterviewDetails, "
            "otherImportantDates, recruitmentSummary.\n\nEmail:\n" + email_text
        )
        url = (
            "https://generativelanguage.googleapis.com/v1beta/models/"
            f"gemini-1.5-flash:generateContent?key={gemini_key}"
        )
        try:
            async with httpx.AsyncClient(timeout=20.0) as client:
                resp = await client.post(
                    url,
                    json={
                        "contents": [{"parts": [{"text": prompt}]}],
                        "generationConfig": {"responseMimeType": "application/json"},
                    },
                )
            if resp.status_code == 200:
                body = resp.json()
                raw_json = body["candidates"][0]["content"]["parts"][0]["text"]
                parsed = json.loads(raw_json)
                if isinstance(parsed, dict):
                    parsed["analysisMode"] = "llm_gemini"
                    parsed["analysisNotice"] = (
                        "Analyzed via configured Gemini LLM. Review all extracted fields before saving."
                    )
                    return parsed
        except Exception:
            pass

    return deterministic_parse_recruitment_email(email_text)
