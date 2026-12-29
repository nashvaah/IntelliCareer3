"""FastAPI application for IntelliCareer trusted authentication & role-based approvals."""

from __future__ import annotations

from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware

from .config import get_settings
from .email_analyzer import analyze_recruitment_email
from .firebase_service import FirebaseService, FirebaseServiceError
from .gemini_resume_service import GeminiResumeService, GeminiServiceError
from .models import (
    AccountStatus,
    AnalyzeRecruitmentEmailRequest,
    AppointStudentCoordinatorsRequest,
    PrivilegedApprovalRequest,
    ProvisionUserRequest,
    RevokeStudentCoordinatorRequest,
    StaffAdvisorSummary,
    UserRole,
)
from .resume_models import (
    ResumeBuildAndImproveRequest,
    ResumeBuildAndImproveResponse,
    ResumeImproveContentRequest,
    ResumeImproveContentResponse,
    ResumeSuggestionsRequest,
    ResumeSuggestionsResponse,
    ResumeSummaryAssistRequest,
    ResumeSummaryAssistResponse,
)


def create_app(
    service: FirebaseService | None = None,
    resume_ai_service: GeminiResumeService | None = None,
) -> FastAPI:
    settings = get_settings()
    firebase_service = service or FirebaseService(settings)
    gemini_resume_service = resume_ai_service or GeminiResumeService(settings)

    app = FastAPI(
        title="IntelliCareer Authentication & Approval API",
        version="0.2.0",
        description=(
            "Trusted backend for IntelliCareer role-based approvals, "
            "privileged user provisioning, and Staff Advisor directory lookup."
        ),
    )

    cors_kwargs: dict = {
        "allow_origins": settings.allowed_origins,
        "allow_credentials": True,
        "allow_methods": ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
        "allow_headers": ["Authorization", "Content-Type", "Accept"],
    }
    if settings.environment == "development":
        cors_kwargs["allow_origin_regex"] = (
            r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"
        )

    app.add_middleware(CORSMiddleware, **cors_kwargs)

    def extract_bearer_token(authorization: str | None = Header(default=None)) -> str:
        if not authorization or not authorization.startswith("Bearer "):
            raise HTTPException(
                status_code=401,
                detail="Missing or invalid Bearer authorization header.",
            )
        token = authorization.removeprefix("Bearer ").strip()
        if not token:
            raise HTTPException(status_code=401, detail="Empty Bearer token.")
        return token

    def get_current_approved_user(
        token: str = Depends(extract_bearer_token),
    ) -> dict:
        try:
            return firebase_service.require_approved_user(token)
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    def get_current_admin(token: str = Depends(extract_bearer_token)) -> dict:
        try:
            return firebase_service.require_approved_admin(token)
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.get("/health")
    def health() -> dict[str, str]:
        return {"status": "ok", "service": "intellicareer-auth-backend"}

    @app.get("/api/staff-advisors", response_model=list[StaffAdvisorSummary])
    def list_approved_staff_advisors() -> list[StaffAdvisorSummary]:
        try:
            return firebase_service.list_approved_staff_advisors()
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.get("/api/auth/me")
    def get_me(token: str = Depends(extract_bearer_token)) -> dict:
        try:
            decoded = firebase_service.verify_token(token)
            return firebase_service.get_user_profile(decoded["uid"])
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/api/auth/register-privileged-request", status_code=201)
    def submit_pending_registration_request(payload: ProvisionUserRequest) -> dict:
        """Accept public registration requests strictly as pending.

        Student Coordinators cannot self-register; they must be approved Students
        appointed by their assigned Staff Advisor.
        """
        if payload.role == UserRole.STUDENT_COORDINATOR:
            raise HTTPException(
                status_code=403,
                detail=(
                    "Student Coordinators cannot self-register. "
                    "An approved Staff Advisor must appoint an approved Student first."
                ),
            )
        try:
            return firebase_service.provision_user(
                payload,
                account_status=AccountStatus.PENDING,
                approved_by_uid=None,
            )
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/api/staff-advisor/appoint-coordinators", status_code=201)
    def appoint_student_coordinators(
        payload: AppointStudentCoordinatorsRequest,
        current_user: dict = Depends(get_current_approved_user),
    ) -> list[dict]:
        try:
            return firebase_service.appoint_student_coordinators(
                advisor=current_user,
                student_uids=payload.studentUids,
            )
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/api/staff-advisor/revoke-coordinator")
    def revoke_student_coordinator(
        payload: RevokeStudentCoordinatorRequest,
        current_user: dict = Depends(get_current_approved_user),
    ) -> dict:
        try:
            return firebase_service.revoke_student_coordinator(
                advisor=current_user,
                student_uid=payload.studentUid,
                reason=payload.reason,
            )
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/api/student-coordinator/activate")
    def activate_student_coordinator(
        current_user: dict = Depends(get_current_approved_user),
    ) -> dict:
        try:
            return firebase_service.activate_student_coordinator_role(
                student_uid=current_user["uid"]
            )
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/api/placement/analyze-email")
    async def analyze_email_endpoint(
        payload: AnalyzeRecruitmentEmailRequest,
        current_user: dict = Depends(get_current_approved_user),
    ) -> dict:
        if current_user.get("role") not in (
            UserRole.PLACEMENT_COORDINATOR.value,
            UserRole.ADMINISTRATOR.value,
        ):
            raise HTTPException(
                status_code=403,
                detail="Only approved Placement Coordinators or Administrators can analyze recruitment emails.",
            )
        return await analyze_recruitment_email(payload.emailText)

    def _require_student_resume_access(
        current_user: dict,
        resume_user_id: str | None,
    ) -> dict:
        role = current_user.get("role")
        roles = current_user.get("roles") or []
        is_student = role in (
            UserRole.STUDENT.value,
            UserRole.STUDENT_COORDINATOR.value,
        ) or UserRole.STUDENT.value in roles
        if not is_student:
            raise HTTPException(
                status_code=403,
                detail="Only approved Student accounts can use AI Resume Builder assistance.",
            )
        if resume_user_id and resume_user_id != current_user.get("uid"):
            raise HTTPException(
                status_code=403,
                detail="You are not authorized to access another student's resume.",
            )
        return current_user

    @app.post(
        "/api/resume/assist-summary",
        response_model=ResumeSummaryAssistResponse,
    )
    async def resume_assist_summary(
        payload: ResumeSummaryAssistRequest,
        current_user: dict = Depends(get_current_approved_user),
    ) -> ResumeSummaryAssistResponse:
        _require_student_resume_access(current_user, payload.resumeUserId)
        try:
            return await gemini_resume_service.assist_summary(
                resume_content=payload.resumeContent,
                current_summary=payload.currentSummary,
                target_role=payload.targetRole,
            )
        except GeminiServiceError as exc:
            raise HTTPException(
                status_code=exc.status_code, detail=exc.message
            ) from exc

    @app.post(
        "/api/resume/improve-content",
        response_model=ResumeImproveContentResponse,
    )
    async def resume_improve_content(
        payload: ResumeImproveContentRequest,
        current_user: dict = Depends(get_current_approved_user),
    ) -> ResumeImproveContentResponse:
        _require_student_resume_access(current_user, payload.resumeUserId)
        try:
            return await gemini_resume_service.improve_content(
                section=payload.section,
                field_label=payload.fieldLabel,
                original_text=payload.originalText,
                target_id=payload.targetId,
                context=payload.context,
            )
        except GeminiServiceError as exc:
            raise HTTPException(
                status_code=exc.status_code, detail=exc.message
            ) from exc

    @app.post(
        "/api/resume/suggestions",
        response_model=ResumeSuggestionsResponse,
    )
    async def resume_suggestions(
        payload: ResumeSuggestionsRequest,
        current_user: dict = Depends(get_current_approved_user),
    ) -> ResumeSuggestionsResponse:
        _require_student_resume_access(current_user, payload.resumeUserId)
        try:
            return await gemini_resume_service.generate_suggestions(
                resume_content=payload.resumeContent,
            )
        except GeminiServiceError as exc:
            raise HTTPException(
                status_code=exc.status_code, detail=exc.message
            ) from exc

    @app.post(
        "/api/resume/build-and-improve",
        response_model=ResumeBuildAndImproveResponse,
    )
    async def resume_build_and_improve(
        payload: ResumeBuildAndImproveRequest,
        current_user: dict = Depends(get_current_approved_user),
    ) -> ResumeBuildAndImproveResponse:
        _require_student_resume_access(current_user, payload.resumeUserId)
        try:
            return await gemini_resume_service.build_and_improve_resume(
                resume_content=payload.resumeContent,
                target_role=payload.targetRole,
            )
        except GeminiServiceError as exc:
            raise HTTPException(
                status_code=exc.status_code, detail=exc.message
            ) from exc

    @app.get("/api/approvals/pending")
    def list_pending_approvals(
        current_user: dict = Depends(get_current_approved_user),
    ) -> list[dict]:
        try:
            return firebase_service.list_pending_users_for_approver(current_user)
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/api/approvals/review")
    def review_pending_registration(
        payload: PrivilegedApprovalRequest,
        current_user: dict = Depends(get_current_approved_user),
    ) -> dict:
        try:
            return firebase_service.review_registration(
                approver=current_user,
                target_uid=payload.uid,
                approve=payload.approve,
                rejection_reason=payload.reason,
            )
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/api/admin/provision-user", status_code=201)
    def admin_provision_user(
        payload: ProvisionUserRequest,
        admin: dict = Depends(get_current_admin),
    ) -> dict:
        """Admin provisioning endpoint restricted to Placement Coordinator & Administrator roles."""
        if payload.role not in (
            UserRole.ADMINISTRATOR,
            UserRole.PLACEMENT_COORDINATOR,
        ):
            raise HTTPException(
                status_code=403,
                detail=(
                    "Administrators cannot bypass Staff Advisor or Placement Coordinator approval "
                    f"for {payload.role.value} accounts."
                ),
            )
        try:
            return firebase_service.provision_user(
                payload,
                account_status=AccountStatus.APPROVED,
                approved_by_uid=admin.get("uid"),
            )
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.get("/api/admin/pending-users")
    def admin_list_pending_users(admin: dict = Depends(get_current_admin)) -> list[dict]:
        try:
            return firebase_service.list_pending_users_for_approver(admin)
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    @app.post("/api/admin/approve-user")
    def admin_approve_user(
        payload: PrivilegedApprovalRequest,
        admin: dict = Depends(get_current_admin),
    ) -> dict:
        try:
            return firebase_service.review_registration(
                approver=admin,
                target_uid=payload.uid,
                approve=payload.approve,
                rejection_reason=payload.reason,
            )
        except FirebaseServiceError as exc:
            raise HTTPException(status_code=exc.status_code, detail=exc.message) from exc

    return app


app = create_app()
