"""Firebase Admin SDK integration for IntelliCareer authentication & role-based approvals."""

from __future__ import annotations

from datetime import datetime, timezone
import os
from pathlib import Path
from typing import Any

import firebase_admin
from firebase_admin import auth, credentials, exceptions as firebase_exceptions, firestore

from .config import BACKEND_DIR, Settings
from .models import AccountStatus, ProvisionUserRequest, StaffAdvisorSummary, UserRole


class FirebaseServiceError(Exception):
    """Domain error raised for Firebase service failures."""

    def __init__(self, message: str, status_code: int = 400) -> None:
        super().__init__(message)
        self.message = message
        self.status_code = status_code


class FirebaseService:
    """Trusted server-side Firebase Authentication & Firestore service."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._initialized = False

    def ensure_initialized(self) -> None:
        if self._initialized:
            return
        if not firebase_admin._apps:
            options: dict[str, Any] = {}
            if self._settings.firebase_project_id:
                options["projectId"] = self._settings.firebase_project_id
            if self._settings.firebase_storage_bucket:
                options["storageBucket"] = self._settings.firebase_storage_bucket

            raw_cred_path = (
                self._settings.firebase_credentials_path
                or os.getenv("GOOGLE_APPLICATION_CREDENTIALS", "").strip()
            )
            if self._settings.firebase_credentials_path:
                cred_path = self._resolve_credentials_path(
                    self._settings.firebase_credentials_path
                )
                if not cred_path.is_file():
                    raise FirebaseServiceError(
                        f"Configured FIREBASE_CREDENTIALS_PATH file does not exist: {cred_path}",
                        500,
                    )
                cred = self._load_certificate(cred_path)
                if (
                    cred.project_id
                    and self._settings.firebase_project_id
                    and cred.project_id != self._settings.firebase_project_id
                ):
                    raise FirebaseServiceError(
                        f"Service account project_id ({cred.project_id}) does not match "
                        f"configured FIREBASE_PROJECT_ID ({self._settings.firebase_project_id}).",
                        500,
                    )
                firebase_admin.initialize_app(cred, options=options or None)
            elif raw_cred_path:
                cred_path = self._resolve_credentials_path(raw_cred_path)
                if not cred_path.is_file():
                    raise FirebaseServiceError(
                        f"Configured GOOGLE_APPLICATION_CREDENTIALS file does not exist: {cred_path}",
                        500,
                    )
                cred = self._load_certificate(cred_path)
                if (
                    cred.project_id
                    and self._settings.firebase_project_id
                    and cred.project_id != self._settings.firebase_project_id
                ):
                    raise FirebaseServiceError(
                        f"Service account project_id ({cred.project_id}) does not match "
                        f"configured FIREBASE_PROJECT_ID ({self._settings.firebase_project_id}).",
                        500,
                    )
                firebase_admin.initialize_app(cred, options=options or None)
            elif options:
                firebase_admin.initialize_app(options=options)
            else:
                firebase_admin.initialize_app()
        self._initialized = True

    @staticmethod
    def _resolve_credentials_path(raw_path: str) -> Path:
        path = Path(raw_path).expanduser()
        if path.is_absolute():
            return path
        backend_relative = BACKEND_DIR / path
        if backend_relative.is_file():
            return backend_relative
        if path.is_file():
            return path
        return backend_relative

    @staticmethod
    def _load_certificate(cred_path: Path) -> credentials.Certificate:
        try:
            return credentials.Certificate(str(cred_path))
        except (ValueError, OSError) as exc:
            raise FirebaseServiceError(
                f"Invalid Firebase service account JSON file at {cred_path}: {exc}",
                500,
            ) from exc

    def _db(self) -> firestore.Client:
        self.ensure_initialized()
        return firestore.client()

    def verify_token(self, id_token: str) -> dict[str, Any]:
        self.ensure_initialized()
        try:
            return auth.verify_id_token(id_token)
        except Exception as exc:  # pragma: no cover - delegated to Firebase SDK
            raise FirebaseServiceError("Invalid or expired authentication token.", 401) from exc

    def get_user_profile(self, uid: str) -> dict[str, Any]:
        doc = self._db().collection("users").document(uid).get()
        if not doc.exists:
            raise FirebaseServiceError("User profile not found.", 404)
        return doc.to_dict() or {}

    def require_approved_user(self, id_token: str) -> dict[str, Any]:
        decoded = self.verify_token(id_token)
        uid = decoded.get("uid")
        if not uid:
            raise FirebaseServiceError("Missing UID in authentication token.", 401)
        profile = self.get_user_profile(uid)
        if profile.get("accountStatus") != AccountStatus.APPROVED.value:
            raise FirebaseServiceError("Approved account status is required.", 403)
        return profile

    def require_approved_admin(self, id_token: str) -> dict[str, Any]:
        profile = self.require_approved_user(id_token)
        if profile.get("role") != UserRole.ADMINISTRATOR.value:
            raise FirebaseServiceError(
                "Administrator privileges and approved status are required.", 403
            )
        return profile

    def list_approved_staff_advisors(self) -> list[StaffAdvisorSummary]:
        directory_query = (
            self._db()
            .collection("staff_advisor_directory")
            .where("role", "==", UserRole.STAFF_ADVISOR.value)
            .where("accountStatus", "==", AccountStatus.APPROVED.value)
        )
        advisors: list[StaffAdvisorSummary] = []
        for snap in directory_query.stream():
            data = snap.to_dict() or {}
            advisors.append(
                StaffAdvisorSummary(
                    uid=data.get("uid", snap.id),
                    name=data.get("name", ""),
                    email=data.get("email"),
                    department=data.get("department", ""),
                    assignedClass=data.get("assignedClass"),
                )
            )
        if not advisors:
            query = (
                self._db()
                .collection("users")
                .where("role", "==", UserRole.STAFF_ADVISOR.value)
                .where("accountStatus", "==", AccountStatus.APPROVED.value)
            )
            for snap in query.stream():
                data = snap.to_dict() or {}
                advisors.append(
                    StaffAdvisorSummary(
                        uid=data.get("uid", snap.id),
                        name=data.get("name", ""),
                        email=data.get("email"),
                        department=data.get("department", ""),
                        assignedClass=data.get("assignedClass"),
                    )
                )
        advisors.sort(key=lambda item: item.name.lower())
        return advisors

    def verify_approved_staff_advisor(self, staff_advisor_uid: str) -> dict[str, Any]:
        doc = self._db().collection("users").document(staff_advisor_uid).get()
        if not doc.exists:
            raise FirebaseServiceError("Selected Staff Advisor does not exist.", 400)
        data = doc.to_dict() or {}
        if (
            data.get("role") != UserRole.STAFF_ADVISOR.value
            or data.get("accountStatus") != AccountStatus.APPROVED.value
        ):
            raise FirebaseServiceError(
                "Selected Staff Advisor must be an approved Staff Advisor account.", 400
            )
        return data

    def provision_user(
        self,
        payload: ProvisionUserRequest,
        account_status: AccountStatus = AccountStatus.APPROVED,
        approved_by_uid: str | None = None,
    ) -> dict[str, Any]:
        self.ensure_initialized()

        if payload.role in (UserRole.STUDENT, UserRole.STUDENT_COORDINATOR):
            assert payload.assignedStaffAdvisorUid is not None
            self.verify_approved_staff_advisor(payload.assignedStaffAdvisorUid)

        normalized_email = str(payload.email).strip().lower()
        try:
            user_record = auth.create_user(
                email=normalized_email,
                password=payload.password,
                display_name=payload.name.strip(),
            )
        except auth.EmailAlreadyExistsError as exc:
            raise FirebaseServiceError(
                "An account with this email address already exists.", 409
            ) from exc
        except firebase_exceptions.FirebaseError as exc:
            raise FirebaseServiceError(
                f"Firebase Authentication failed to create user: {exc}", 500
            ) from exc
        except Exception as exc:
            if exc.__class__.__name__ == "DefaultCredentialsError":
                raise FirebaseServiceError(
                    "Firebase Admin credentials are not configured. Set "
                    "FIREBASE_CREDENTIALS_PATH to your service account JSON file.",
                    500,
                ) from exc
            raise

        uid = user_record.uid
        try:
            auth.set_custom_user_claims(
                uid,
                {
                    "role": payload.role.value,
                    "accountStatus": account_status.value,
                },
            )
            profile = build_firestore_user_document(
                uid=uid,
                payload=payload,
                account_status=account_status,
                approved_by_uid=approved_by_uid,
            )
            self._db().collection("users").document(uid).set(profile)
        except Exception as exc:
            try:
                auth.delete_user(uid)
            except Exception:
                pass
            if isinstance(exc, FirebaseServiceError):
                raise
            raise FirebaseServiceError(
                f"Failed to save user claims or Firestore profile; rolled back Auth user: {exc}",
                500,
            ) from exc
        return profile

    def bootstrap_initial_admin(
        self,
        payload: ProvisionUserRequest,
    ) -> tuple[dict[str, Any], bool]:
        """Safely provision the initial approved Administrator without duplicates.

        Returns ``(profile, created)``. When the exact email is already an
        approved Administrator, ensures its custom claims are synced and returns
        ``(existing_profile, False)`` without modifying its password or creating
        a duplicate account.
        """
        if payload.role != UserRole.ADMINISTRATOR:
            raise FirebaseServiceError(
                "Bootstrap script may only provision an Administrator account.", 400
            )

        self.ensure_initialized()
        normalized_email = str(payload.email).strip().lower()
        users_ref = self._db().collection("users")

        # Check if an Auth user already exists for this email.
        existing_auth_user = None
        try:
            existing_auth_user = auth.get_user_by_email(normalized_email)
        except auth.UserNotFoundError:
            existing_auth_user = None
        except firebase_exceptions.FirebaseError as exc:
            raise FirebaseServiceError(
                f"Firebase Authentication lookup failed: {exc}", 500
            ) from exc
        except Exception as exc:
            if exc.__class__.__name__ == "DefaultCredentialsError":
                raise FirebaseServiceError(
                    "Firebase Admin credentials are not configured. Set "
                    "FIREBASE_CREDENTIALS_PATH to your service account JSON file.",
                    500,
                ) from exc
            raise

        if existing_auth_user is not None:
            existing_doc = users_ref.document(existing_auth_user.uid).get()
            if not existing_doc.exists:
                raise FirebaseServiceError(
                    f"Firebase Auth account already exists for {normalized_email} "
                    f"(UID={existing_auth_user.uid}), but no Firestore profile was found. "
                    "Refusing to overwrite automatically; delete the orphaned Auth user in "
                    "Firebase Console or use a different email address.",
                    409,
                )
            existing_profile = existing_doc.to_dict() or {}
            existing_role = existing_profile.get("role")
            existing_status = existing_profile.get("accountStatus")
            if existing_role != UserRole.ADMINISTRATOR.value:
                raise FirebaseServiceError(
                    f"An account with email {normalized_email} already exists with role "
                    f"'{existing_role}'. Refusing to elevate an existing non-Administrator account.",
                    409,
                )
            if existing_status != AccountStatus.APPROVED.value:
                raise FirebaseServiceError(
                    f"An Administrator record already exists for {normalized_email} "
                    f"(UID={existing_auth_user.uid}) with status '{existing_status}'. "
                    "Resolve it explicitly before retrying bootstrap.",
                    409,
                )
            expected_claims = {
                "role": UserRole.ADMINISTRATOR.value,
                "accountStatus": AccountStatus.APPROVED.value,
            }
            current_claims = existing_auth_user.custom_claims or {}
            if (
                current_claims.get("role") != expected_claims["role"]
                or current_claims.get("accountStatus")
                != expected_claims["accountStatus"]
            ):
                merged_claims = dict(current_claims)
                merged_claims.update(expected_claims)
                auth.set_custom_user_claims(existing_auth_user.uid, merged_claims)
            return existing_profile, False

        # Prevent creating duplicate Administrator accounts when one already exists.
        existing_admins = list(
            users_ref.where("role", "==", UserRole.ADMINISTRATOR.value)
            .where("accountStatus", "==", AccountStatus.APPROVED.value)
            .stream()
        )
        if existing_admins:
            admin_data = existing_admins[0].to_dict() or {}
            existing_uid = admin_data.get("uid", existing_admins[0].id)
            existing_email = admin_data.get("email", "unknown")
            raise FirebaseServiceError(
                f"An approved Administrator account already exists "
                f"(UID={existing_uid}, email={existing_email}). "
                "Duplicate initial bootstrap is blocked. Sign in as that Administrator "
                "to provision additional Administrator accounts.",
                409,
            )

        profile = self.provision_user(
            payload,
            account_status=AccountStatus.APPROVED,
            approved_by_uid=None,
        )
        return profile, True

    def list_pending_users_for_approver(self, approver: dict[str, Any]) -> list[dict[str, Any]]:
        if approver.get("accountStatus") != AccountStatus.APPROVED.value:
            return []

        approver_role = approver.get("role")
        approver_uid = approver.get("uid")

        if approver_role == UserRole.STAFF_ADVISOR.value:
            query = (
                self._db()
                .collection("users")
                .where("assignedStaffAdvisorUid", "==", approver_uid)
                .where("accountStatus", "==", AccountStatus.PENDING.value)
            )
            return [
                snap.to_dict() or {}
                for snap in query.stream()
                if (snap.to_dict() or {}).get("role")
                in (UserRole.STUDENT.value, UserRole.STUDENT_COORDINATOR.value)
            ]

        if approver_role == UserRole.PLACEMENT_COORDINATOR.value:
            query = (
                self._db()
                .collection("users")
                .where("role", "==", UserRole.STAFF_ADVISOR.value)
                .where("accountStatus", "==", AccountStatus.PENDING.value)
            )
            return [snap.to_dict() or {} for snap in query.stream()]

        if approver_role == UserRole.ADMINISTRATOR.value:
            pending_users: list[dict[str, Any]] = []
            for target_role in (
                UserRole.PLACEMENT_COORDINATOR.value,
                UserRole.ADMINISTRATOR.value,
            ):
                query = (
                    self._db()
                    .collection("users")
                    .where("role", "==", target_role)
                    .where("accountStatus", "==", AccountStatus.PENDING.value)
                )
                pending_users.extend(snap.to_dict() or {} for snap in query.stream())
            return pending_users

        return []

    def review_registration(
        self,
        approver: dict[str, Any],
        target_uid: str,
        approve: bool,
        rejection_reason: str | None = None,
    ) -> dict[str, Any]:
        self.ensure_initialized()
        doc_ref = self._db().collection("users").document(target_uid)
        snap = doc_ref.get()
        if not snap.exists:
            raise FirebaseServiceError("User profile not found.", 404)

        data = snap.to_dict() or {}
        approver_uid = approver.get("uid")
        approver_role = approver.get("role")

        if approver.get("accountStatus") != AccountStatus.APPROVED.value:
            raise FirebaseServiceError("Approver account is not approved.", 403)
        if approver_uid == target_uid:
            raise FirebaseServiceError(
                "A user cannot approve or reject their own registration.", 403
            )
        if data.get("accountStatus") != AccountStatus.PENDING.value:
            raise FirebaseServiceError(
                "Only pending registrations can be approved or rejected.", 400
            )

        target_role = data.get("role")
        if target_role in (UserRole.STUDENT.value, UserRole.STUDENT_COORDINATOR.value):
            if (
                approver_role != UserRole.STAFF_ADVISOR.value
                or data.get("assignedStaffAdvisorUid") != approver_uid
            ):
                raise FirebaseServiceError(
                    "Only the assigned approved Staff Advisor can approve or reject this registration.",
                    403,
                )
        elif target_role == UserRole.STAFF_ADVISOR.value:
            if approver_role != UserRole.PLACEMENT_COORDINATOR.value:
                raise FirebaseServiceError(
                    "Only an approved Placement Coordinator can approve or reject Staff Advisor registrations.",
                    403,
                )
        elif target_role == UserRole.PLACEMENT_COORDINATOR.value:
            if approver_role != UserRole.ADMINISTRATOR.value:
                raise FirebaseServiceError(
                    "Only an approved Administrator can approve or reject Placement Coordinator registrations.",
                    403,
                )
        elif target_role == UserRole.ADMINISTRATOR.value:
            if approver_role != UserRole.ADMINISTRATOR.value:
                raise FirebaseServiceError(
                    "Only an approved Administrator can approve or reject Administrator registrations.",
                    403,
                )
        else:
            raise FirebaseServiceError(
                "Unsupported role for approval workflow.",
                403,
            )

        new_status = (
            AccountStatus.APPROVED.value if approve else AccountStatus.REJECTED.value
        )
        now_iso = datetime.now(timezone.utc).isoformat()
        clean_reason = (
            None
            if approve
            else (rejection_reason.strip() if rejection_reason and rejection_reason.strip() else None)
        )

        updates = {
            "accountStatus": new_status,
            "approvalStatus": new_status,
            "approvedByUid": approver_uid,
            "approvedAt": now_iso,
            "updatedAt": now_iso,
            "rejectionReason": clean_reason,
        }
        doc_ref.update(updates)
        if target_role == UserRole.STAFF_ADVISOR.value:
            directory_ref = (
                self._db().collection("staff_advisor_directory").document(target_uid)
            )
            if approve:
                directory_ref.set(
                    {
                        "uid": target_uid,
                        "name": data.get("name", ""),
                        "department": data.get("department", ""),
                        "assignedClass": data.get("assignedClass", ""),
                        "role": UserRole.STAFF_ADVISOR.value,
                        "accountStatus": AccountStatus.APPROVED.value,
                        "updatedAt": now_iso,
                    }
                )
            else:
                directory_ref.delete()
        auth.set_custom_user_claims(
            target_uid,
            {
                "role": target_role,
                "accountStatus": new_status,
            },
        )
        data.update(updates)
        return data


    def appoint_student_coordinators(
        self,
        advisor: dict[str, Any],
        student_uids: list[str],
    ) -> list[dict[str, Any]]:
        """Atomically appoint up to 2 approved students supervised by this Staff Advisor."""
        if advisor.get("accountStatus") != AccountStatus.APPROVED.value:
            raise FirebaseServiceError("Approved account status is required.", 403)
        if advisor.get("role") != UserRole.STAFF_ADVISOR.value:
            raise FirebaseServiceError(
                "Only approved Staff Advisors can appoint Student Coordinators.", 403
            )
        unique_uids = list(dict.fromkeys(uid.strip() for uid in student_uids if uid.strip()))
        if not unique_uids:
            raise FirebaseServiceError("Select at least one approved student.", 400)
        if len(unique_uids) > 2:
            raise FirebaseServiceError(
                "A maximum of 2 active Student Coordinator appointments is allowed per class.",
                400,
            )

        self.ensure_initialized()
        db = self._db()
        advisor_uid = advisor["uid"]
        assigned_class = (advisor.get("assignedClass") or "").strip()
        department = (advisor.get("department") or "").strip()
        if not assigned_class:
            raise FirebaseServiceError("Staff Advisor has no assigned class.", 400)

        class_key = _build_class_key(advisor_uid, assigned_class)
        limit_ref = db.collection("coordinator_class_limits").document(class_key)
        now_iso = datetime.now(timezone.utc).isoformat()

        @firestore.transactional
        def _run_appointment(transaction: Any) -> list[dict[str, Any]]:
            limit_snap = limit_ref.get(transaction=transaction)
            existing_active = list(
                (limit_snap.to_dict() or {}).get("activeStudentUids", [])
            ) if limit_snap.exists else []

            students_data: list[tuple[str, dict[str, Any]]] = []
            for s_uid in unique_uids:
                if s_uid == advisor_uid:
                    raise FirebaseServiceError(
                        "A Staff Advisor cannot appoint themselves.", 403
                    )
                u_snap = db.collection("users").document(s_uid).get(transaction=transaction)
                if not u_snap.exists:
                    raise FirebaseServiceError(f"Student {s_uid} was not found.", 404)
                u_data = u_snap.to_dict() or {}
                if u_data.get("accountStatus") != AccountStatus.APPROVED.value:
                    raise FirebaseServiceError(
                        f"{u_data.get('name', s_uid)} is not an approved student.", 400
                    )
                if u_data.get("role") != UserRole.STUDENT.value:
                    raise FirebaseServiceError(
                        "Only approved Student accounts can be appointed as Student Coordinators.",
                        400,
                    )
                if u_data.get("assignedStaffAdvisorUid") != advisor_uid:
                    raise FirebaseServiceError(
                        "You can only appoint approved students assigned to you.", 403
                    )
                appt_snap = (
                    db.collection("student_coordinator_appointments")
                    .document(s_uid)
                    .get(transaction=transaction)
                )
                if appt_snap.exists and (appt_snap.to_dict() or {}).get("status") in (
                    "appointed",
                    "activated",
                ):
                    raise FirebaseServiceError(
                        f"{u_data.get('name', s_uid)} already has an active Student Coordinator appointment.",
                        409,
                    )
                students_data.append((s_uid, u_data))

            merged_active = list(dict.fromkeys([*existing_active, *unique_uids]))
            if len(merged_active) > 2:
                raise FirebaseServiceError(
                    "Maximum of 2 active Student Coordinator appointments reached for this class.",
                    409,
                )

            created: list[dict[str, Any]] = []
            for s_uid, u_data in students_data:
                appt_payload = {
                    "studentUid": s_uid,
                    "studentName": u_data.get("name", ""),
                    "studentEmail": u_data.get("email", ""),
                    "assignedStaffAdvisorUid": advisor_uid,
                    "department": u_data.get("department") or department,
                    "assignedClass": assigned_class,
                    "batch": u_data.get("batch"),
                    "currentSemester": u_data.get("currentSemester"),
                    "status": "appointed",
                    "appointedByUid": advisor_uid,
                    "appointedAt": now_iso,
                    "activatedAt": None,
                    "revokedAt": None,
                    "revokedByUid": None,
                    "revocationReason": None,
                    "updatedAt": now_iso,
                }
                transaction.set(
                    db.collection("student_coordinator_appointments").document(s_uid),
                    appt_payload,
                )
                transaction.update(
                    db.collection("users").document(s_uid),
                    {
                        "coordinatorAppointmentStatus": "appointed",
                        "coordinatorAppointedByUid": advisor_uid,
                        "coordinatorAppointedAt": now_iso,
                        "coordinatorAssignedClass": assigned_class,
                        "coordinatorRevokedAt": None,
                        "roles": [UserRole.STUDENT.value],
                        "additionalRoles": [],
                        "updatedAt": now_iso,
                    },
                )
                created.append(appt_payload)

            transaction.set(
                limit_ref,
                {
                    "assignedStaffAdvisorUid": advisor_uid,
                    "assignedClass": assigned_class,
                    "department": department,
                    "activeStudentUids": merged_active,
                    "updatedAt": now_iso,
                },
            )
            return created

        return _run_appointment(db.transaction())

    def activate_student_coordinator_role(self, student_uid: str) -> dict[str, Any]:
        """Activate Student Coordinator role on an existing approved, appointed student."""
        self.ensure_initialized()
        db = self._db()
        user_ref = db.collection("users").document(student_uid)
        appt_ref = db.collection("student_coordinator_appointments").document(student_uid)
        now_iso = datetime.now(timezone.utc).isoformat()

        @firestore.transactional
        def _run_activation(transaction: Any) -> dict[str, Any]:
            user_snap = user_ref.get(transaction=transaction)
            if not user_snap.exists:
                raise FirebaseServiceError("Student profile not found.", 404)
            user_data = user_snap.to_dict() or {}
            if user_data.get("accountStatus") != AccountStatus.APPROVED.value:
                raise FirebaseServiceError(
                    "Your student account must be approved before activating Student Coordinator role.",
                    403,
                )
            appt_snap = appt_ref.get(transaction=transaction)
            if not appt_snap.exists:
                raise FirebaseServiceError(
                    "Staff Advisor appointment is required before activating the Student Coordinator role.",
                    403,
                )
            appt_data = appt_snap.to_dict() or {}
            if appt_data.get("status") == "revoked":
                raise FirebaseServiceError(
                    "Your Student Coordinator appointment has been revoked.", 403
                )
            if appt_data.get("assignedStaffAdvisorUid") != user_data.get("assignedStaffAdvisorUid"):
                raise FirebaseServiceError(
                    "Appointment does not match your assigned Staff Advisor.", 403
                )
            if appt_data.get("status") == "activated":
                return user_data

            transaction.update(
                appt_ref,
                {"status": "activated", "activatedAt": now_iso, "updatedAt": now_iso},
            )
            updates = {
                "roles": [UserRole.STUDENT.value, UserRole.STUDENT_COORDINATOR.value],
                "additionalRoles": [UserRole.STUDENT_COORDINATOR.value],
                "coordinatorAppointmentStatus": "activated",
                "coordinatorActivatedAt": now_iso,
                "updatedAt": now_iso,
            }
            transaction.update(user_ref, updates)
            user_data.update(updates)
            return user_data

        result = _run_activation(db.transaction())
        auth.set_custom_user_claims(
            student_uid,
            {
                "role": UserRole.STUDENT.value,
                "roles": [UserRole.STUDENT.value, UserRole.STUDENT_COORDINATOR.value],
                "accountStatus": AccountStatus.APPROVED.value,
            },
        )
        return result

    def revoke_student_coordinator(
        self,
        advisor: dict[str, Any],
        student_uid: str,
        reason: str | None = None,
    ) -> dict[str, Any]:
        """Revoke an active Student Coordinator appointment and immediately remove the role."""
        if advisor.get("accountStatus") != AccountStatus.APPROVED.value:
            raise FirebaseServiceError("Approved account status is required.", 403)
        if advisor.get("role") != UserRole.STAFF_ADVISOR.value:
            raise FirebaseServiceError(
                "Only approved Staff Advisors can revoke Student Coordinator appointments.",
                403,
            )

        self.ensure_initialized()
        db = self._db()
        advisor_uid = advisor["uid"]
        appt_ref = db.collection("student_coordinator_appointments").document(student_uid)
        user_ref = db.collection("users").document(student_uid)
        now_iso = datetime.now(timezone.utc).isoformat()
        clean_reason = reason.strip() if reason and reason.strip() else None

        @firestore.transactional
        def _run_revoke(transaction: Any) -> dict[str, Any]:
            appt_snap = appt_ref.get(transaction=transaction)
            if not appt_snap.exists:
                raise FirebaseServiceError("Appointment record not found.", 404)
            appt_data = appt_snap.to_dict() or {}
            if appt_data.get("assignedStaffAdvisorUid") != advisor_uid:
                raise FirebaseServiceError(
                    "Only the assigned Staff Advisor can revoke this appointment.", 403
                )
            assigned_class = appt_data.get("assignedClass", "")
            class_key = _build_class_key(advisor_uid, assigned_class)
            limit_ref = db.collection("coordinator_class_limits").document(class_key)
            limit_snap = limit_ref.get(transaction=transaction)

            updates = {
                "status": "revoked",
                "revokedAt": now_iso,
                "revokedByUid": advisor_uid,
                "revocationReason": clean_reason,
                "updatedAt": now_iso,
            }
            transaction.update(appt_ref, updates)
            transaction.update(
                user_ref,
                {
                    "coordinatorAppointmentStatus": "revoked",
                    "coordinatorRevokedAt": now_iso,
                    "roles": [UserRole.STUDENT.value],
                    "additionalRoles": [],
                    "updatedAt": now_iso,
                },
            )
            if limit_snap.exists:
                existing_active = list(
                    (limit_snap.to_dict() or {}).get("activeStudentUids", [])
                )
                remaining = [u for u in existing_active if u != student_uid]
                transaction.update(
                    limit_ref, {"activeStudentUids": remaining, "updatedAt": now_iso}
                )
            appt_data.update(updates)
            return appt_data

        revoked = _run_revoke(db.transaction())
        auth.set_custom_user_claims(
            student_uid,
            {
                "role": UserRole.STUDENT.value,
                "roles": [UserRole.STUDENT.value],
                "accountStatus": AccountStatus.APPROVED.value,
            },
        )
        return revoked


def _build_class_key(advisor_uid: str, assigned_class: str) -> str:
    safe_class = "".join(ch if ch.isalnum() else "_" for ch in assigned_class.strip())
    while "__" in safe_class:
        safe_class = safe_class.replace("__", "_")
    return f"{advisor_uid}__{safe_class.strip('_')}"


def build_firestore_user_document(
    uid: str,
    payload: ProvisionUserRequest,
    account_status: AccountStatus,
    approved_by_uid: str | None = None,
) -> dict[str, Any]:
    """Construct Firestore `users/{uid}` payload without storing passwords."""

    now_iso = datetime.now(timezone.utc).isoformat()
    is_approved = account_status == AccountStatus.APPROVED
    doc: dict[str, Any] = {
        "uid": uid,
        "name": payload.name.strip(),
        "email": str(payload.email).strip().lower(),
        "role": payload.role.value,
        "roles": (
            [UserRole.STUDENT.value, UserRole.STUDENT_COORDINATOR.value]
            if payload.role == UserRole.STUDENT_COORDINATOR
            else [payload.role.value]
        ),
        "accountStatus": account_status.value,
        "approvalStatus": account_status.value,
        "approvedByUid": approved_by_uid if is_approved else None,
        "approvedAt": now_iso if (is_approved and approved_by_uid) else None,
        "rejectionReason": None,
        "emailVerified": False,
        "createdAt": now_iso,
        "updatedAt": now_iso,
    }

    if payload.role == UserRole.ADMINISTRATOR:
        return doc

    doc["phoneNumber"] = payload.phoneNumber
    doc["dateOfBirth"] = payload.dateOfBirth
    doc["department"] = payload.department

    if payload.role == UserRole.STUDENT:
        doc["batch"] = payload.batch
        doc["currentSemester"] = payload.currentSemester
        doc["cgpa"] = payload.cgpa
        doc["assignedStaffAdvisorUid"] = payload.assignedStaffAdvisorUid
        doc["skills"] = payload.skills or []
        doc["interests"] = payload.interests or []
    elif payload.role == UserRole.STUDENT_COORDINATOR:
        doc["currentSemester"] = payload.currentSemester
        doc["assignedStaffAdvisorUid"] = payload.assignedStaffAdvisorUid
        doc["additionalRoles"] = [UserRole.STUDENT.value]
    elif payload.role == UserRole.STAFF_ADVISOR:
        doc["assignedClass"] = payload.assignedClass

    return doc
