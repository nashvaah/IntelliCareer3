# IntelliCareer Authentication Module Documentation

## 1. Architecture & Branding

- **Brand Name:** IntelliCareer
- **Official Project Title:** An AI-Driven Placement and Career Guidance System
- **Logo Asset:** `assets/branding/intellicareer_logo.jpg` rendered centrally via `IntelliCareerLogo` (`flutter_app/lib/widgets/intellicareer_logo.dart`).
- **Technology Stack:** Flutter & Dart (single shared codebase for Android & Web), Python (FastAPI + Firebase Admin SDK), Firebase Authentication, Cloud Firestore, and Firebase Storage.

## 2. Departments

1. `Information Technology`
2. `Computer Science`
3. `Electrical and Electronics`
4. `Electrical and Communication`
5. `Mechanical`
6. `Robotics & Artificial Intelligence`

## 3. Firestore `users/{uid}` Schema

Common fields:
- `uid`
- `name`
- `email`
- `role` (`student` | `student_coordinator` | `staff_advisor` | `placement_coordinator` | `administrator`)
- `department` (where applicable)
- `accountStatus` (`pending` | `approved` | `rejected` | `suspended`)
- `approvalStatus` (`pending` | `approved` | `rejected`)
- `approvedByUid` (Firebase UID of approving authority, or `null`)
- `approvedAt` (Timestamp / ISO-8601, or `null`)
- `rejectionReason` (optional string when rejected)
- `createdAt`

Role-specific fields:
- **Student:** `dateOfBirth`, `phoneNumber`, `department`, `batch`, `currentSemester`, `cgpa`, `assignedStaffAdvisorUid`, `skills`, `interests`
- **Student Coordinator:** `dateOfBirth`, `phoneNumber`, `department`, `currentSemester`, `assignedStaffAdvisorUid`
- **Staff Advisor:** `dateOfBirth`, `phoneNumber`, `department`, `assignedClass`
- **Placement Coordinator:** `dateOfBirth`, `phoneNumber`, `department`
- **Administrator:** `uid`, `name`, `email`, `role`, `accountStatus`, `approvalStatus`, `createdAt`

## 4. Role-Based Approval Matrix

| Registration Role | Approved By |
| --- | --- |
| Student | Assigned Staff Advisor (`assignedStaffAdvisorUid`) |
| Student Coordinator | Assigned Staff Advisor (`assignedStaffAdvisorUid`) |
| Staff Advisor | Placement Coordinator |
| Placement Coordinator | Existing authorized Administrator workflow |
| Administrator | Existing secure Administrator provisioning workflow |

## 5. Staff Advisor Messaging

- Messages are stored at `advisor_conversations/{advisorUid}/students/{studentUid}/messages/{messageId}`.
- Access is limited to the approved Staff Advisor and the currently approved Student whose `assignedStaffAdvisorUid` matches that advisor.
- A Student Coordinator participates through the same approved Student account and conversation; no separate coordinator account or conversation is created.
- Messages are immutable after creation and contain `senderUid`, `body` (1–4000 characters), and a server-generated `createdAt` timestamp.
- The Staff Advisor Communication page provides the current compose and conversation view. Student-side messaging UI is not included in this change.
