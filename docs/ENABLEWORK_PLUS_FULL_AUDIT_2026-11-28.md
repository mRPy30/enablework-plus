# ENABLEWORK+ FULL PROJECT AUDIT

**Audit date:** 28 November 2026 (Asia/Taipei)  
**Audit type:** source-level, read-only architecture, QA, accessibility, privacy, and security review  
**Repository examined:** `C:\Users\Janvier\enablework-plus` on branch `main`  
**Scope boundary:** This report distinguishes source inspection and automated checks from runtime verification. No hosted Supabase connection, local Supabase connection, migration, database mutation, deployment, or device walkthrough was performed as part of this audit.

## 1. Executive Summary

EnableWork+ is a substantial Flutter/Supabase project with a separate Android job-seeker application and Flutter Web administrator application. The current working tree contains real implementations for authentication, job discovery, profile and resume workflows, applications, accessibility preferences, voice input/output, an offline-labelled demo, AI review functions, private storage, and administrative management screens. It is beyond a wireframe or a purely demo project.

However, it is **not ready to be treated as a verified production system or as conforming to the approved two-role architecture**. The largest finding is that the current working tree introduces an **employer role, employer sign-in, employer workspace, and account-provisioning endpoint**, whereas the approved scope expressly permits only PWD Job Seeker and System Administrator roles. Documentation still says there are exactly two roles and that AI/employer capabilities are deferred, so it materially disagrees with the implementation.

The best immediate phase is not more feature development. It is a **scope/security reconciliation and core-flow verification phase**: decide whether the employer role is authorised; remove it if not; then verify the authorised end-to-end PWD workflow against the hosted backend, device accessibility, and privacy rules under a separate approved test plan.

The working tree was already dirty when the audit began. No source, database, configuration, or Git changes were made during this audit; this report is the only requested documentation artifact added.

## 2. Architecture

### Current architecture

| Layer | Observed implementation | Audit assessment |
|---|---|---|
| PWD client | Flutter/Dart Android app under `mobile/`; `lib/main.dart` is authenticated entry point | Implemented, source-reviewed |
| Offline demo | Separate Flutter entry point `mobile/lib/main_demo.dart` with in-memory/demo workspace | Source separation present |
| Administrator client | Separate Flutter Web app under `admin/` | Implemented, source-reviewed and automated checks run |
| Backend | Supabase PostgreSQL migrations, Auth, Storage policies, RPCs and Edge Functions | Source-reviewed only; hosted state not audited |
| AI | `resume-scan` and `job-match` Edge Functions, OpenAI-backed runtime configuration implied | Source-reviewed only; not live-verified |

### Approved-scope deviation — Critical

The approved architecture has exactly two roles: `job_seeker` and `system_administrator`. The current working tree adds `employer` in `supabase/migrations/20261127000100_employer_role.sql`, employer membership/workspace policies in `20261127000200_employer_workspace.sql`, an employer-capable web sign-in in `admin/lib/services/auth_service.dart`, an employer recruitment UI in `admin/lib/screens/recruitment_workspace.dart`, and a service-role account provisioning function in `supabase/functions/provision-account/index.ts`.

This is an unapproved third role plus employer login/dashboard. It increases authorization, privacy, and support scope. It must be either formally approved and documented as a scope change, or removed before release. The system does not appear to duplicate its backend; the issue is role/scope expansion rather than duplicate infrastructure.

### Documentation inconsistency

`README.md` and `admin/README.md` still describe employers as administrator-managed company records with no employer accounts/dashboard and describe AI as deferred. Those statements conflict with the current source and migrations. Documentation therefore cannot presently be relied on as an architectural source of truth.

## 3. Project Status

| Module | Status | Verification level | Remaining work |
|---|---|---|---|
| PWD authentication/session/role gate | IMPLEMENTED, NOT FULLY VERIFIED | Source + existing tests reviewed | Hosted Auth/error/reset/manual verification |
| Accessibility assessment/preferences | IMPLEMENTED, NOT FULLY VERIFIED | Source + tests reviewed | Hosted persistence and restart/device verification |
| Voice-first guidance/search/dictation | PARTIALLY IMPLEMENTED | Source; limited prior development-device evidence is not counted as this audit | Real-device mic/TTS/TalkBack walkthrough and gesture robustness |
| Home/dashboard/navigation | IMPLEMENTED, NOT FULLY VERIFIED | Source + widget tests | Responsive/device walkthrough |
| Job discovery/details/filtering | IMPLEMENTED, NOT FULLY VERIFIED | Source + tests | Hosted data/error/deadline verification |
| Resume management/private upload | IMPLEMENTED, NOT FULLY VERIFIED | Source + migration review | Storage/RLS/live upload/delete tests |
| Application submission/status | IMPLEMENTED, NOT FULLY VERIFIED | Source + RPC review | Live duplicate, deadline, failure-recovery tests |
| AI resume scan/job fit | PARTIALLY IMPLEMENTED | Source and Edge mock tests | Consent, quotas, live provider and result-quality verification |
| FSL guide/library | IMPLEMENTED AS REFERENCE GUIDE | Source reviewed | It is not recognition/training; content review and UX testing needed |
| In-app notifications | PARTIALLY IMPLEMENTED | Source/migration reviewed | Hosted Realtime verification; no native push notifications |
| Administrator web app | IMPLEMENTED, NOT FULLY VERIFIED | `flutter analyze`/tests passed; artifact observed | Hosted admin journey, role decision, responsive/manual tests |
| Employer workspace/provisioning | UNAPPROVED ARCHITECTURE DEVIATION | Source reviewed only | Formal scope decision before any release |

## 4. Mobile Application Audit

### Authentication

`mobile/lib/main.dart` bootstraps app configuration, Supabase and secure-storage-backed state. `mobile/lib/services/auth_service.dart` signs in/up, performs password reset/update, restores session, and checks the `profiles` role/status before allowing a PWD session. A wrong role causes sign-out rather than access to job-seeker UI. This is a positive source-level protection.

Registration and reset UX are present in `mobile/lib/screens/auth_screen.dart`. Authentication remains **not fully verified**: no hosted Auth settings, confirmation-email delivery, redirect behavior, or actual suspended-account behavior were checked during this audit.

### Home dashboard and navigation

The authenticated home/dashboard contains profile completeness, resume/application summaries, quick actions, search entry points, refresh, empty/loading/error states, FSL section guide content, and an in-app notification entry point. Bottom navigation supports Home, Jobs, Applications, Profile and Settings. It is implemented in source, but visual responsiveness and live repository error behavior were not manually audited.

### Jobs and details

`mobile/lib/screens/jobs_screen.dart` provides search by title/company/city/skill, work-arrangement filtering, refresh, loading/error/empty states and an accessible view-job control. `JobDetails` displays company, city, arrangement, employment type, description, qualifications, required skills, accessibility details, application deadline and disabled state for closed/applied jobs. Its read-aloud action builds narration from those same fields.

The fields are genuinely wired in source, but no live job query, administrator publication state, active employer rule, expiry behavior, or manual speech playback was verified in this audit.

### Applications

`AuthenticatedJobFlow` loads job/application state, routes to a review screen, selects a usable resume and calls repository submission. It distinguishes uncertain network outcomes and offers “Check application status”, reducing the chance of falsely claiming submission. The review page says “Nothing has been submitted” before submit and only calls the `onSubmitted` callback if an application object is returned. Database migration constraints/RPCs also intend to prevent duplicate submissions.

This is a sound source-level design, not proof of a live transaction. Live tests are still needed for duplicate attempts, deadline closure, bad resume state, and connection loss during submission.

### Profile and resume management

Profile edit fields validate, preserve draft state and call `SeekerController.saveProfile`. Resume selection/management and private profile photo upload are present. The photo picker limits formats to JPEG/PNG/WebP in the client and tells users the 20 MB limit; server-side enforcement must be verified separately.

The camera/profile image flow, private signed URL access, upload/delete and profile preference persistence were not exercised against a backend during this audit.

### Settings and accessibility preferences

Accessibility assessment/settings include accessibility needs, voice guidance, text scale, high contrast and reduced motion, with review/save states. Source indicates persistence through the seeker repository. This is **implemented but not fully verified**, because this audit did not execute an authenticated save/relaunch test.

### Offline state

The Android activity exposes connectivity state and `main.dart` presents a dedicated offline screen. This is clearer than an unexplained failed request, but it currently blocks online job/AI functions wholesale. It also means offline FSL/help content is not available through that full-screen state, which conflicts with the expectation of offline accessibility guidance.

## 5. Voice-First Accessibility Audit

### Implemented source behavior

* `MainActivity.kt` supplies Android speech recognition through `enablework_plus/voice_search`, requests microphone permission at runtime, provides ready/start/retry/no-match/error states, and exposes Android TTS through `enablework_plus/tts`.
* `mobile/lib/widgets/voice_guidance.dart` supplies spoken page/navigation guidance, “Hear navigation help” and stop-speech actions. Automatic speech is suppressed when Android TalkBack touch exploration is active, reducing collision with the system screen reader.
* Job search copies recognized text into the editable search field, then announces matching opening count. It has fallback messages for unavailable plugin/permission/recognition results.
* Job-detail narration includes title, employer, city, arrangement, employment type, description, qualifications, skills, workplace accessibility and deadline.
* Profile dictation is exposed for headline, summary and skills; transcribed text is editable before the ordinary profile save operation.
* Application review announces that nothing has been submitted before confirmation and the post-submit path is tied to a returned application object.
* `mobile/lib/widgets/app_touch_guide.dart` attempts an app-level custom explore-by-touch layer: swipe left/right focus traversal, announced labels, double-tap activation and two-finger scrolling. It is opt-in/controllable via voice guidance rather than a replacement for Android TalkBack.

### Important limits and risks

No fresh real-device microphone, TTS playback, native TalkBack, keyboard-navigation, focus-order or gesture walkthrough was performed during this audit. Therefore none of the preceding source features is marked device-verified.

The custom gesture layer is inherently higher risk than native accessibility services: it can conflict with Flutter scrollables, semantic focus, TalkBack and ordinary taps. The audit also found an unused `_hit` field and an associated failing gesture test. The correct strategy is to make native Android accessibility semantics the primary path, keep the custom guide explicitly optional, and run usability tests with blind users/assistive-technology users.

Touch targets, scalable typography, high contrast and reduced-motion controls exist in design/source patterns, but there is no independent WCAG/TalkBack validation or formal accessibility certification.

### FSL status

`mobile/lib/screens/sign_library.dart` loads an asset catalogue and plays licensed FSL reference MP4s. In practice mode it opens a front-camera preview and explicitly says the preview is **not recorded or scored**. There is no ML model, landmark extraction, sign classification, correctness score, live translation, or validated Filipino Sign Language recognition. It must be described as an **FSL reference/video guide**, not as trained or live sign recognition.

## 6. Offline Demo Audit

`mobile/lib/main_demo.dart` uses a separate `ClientDemo`/`DemoWorkspace` path. Source labels the experience as sample/session-only and keeps it distinct from the authenticated repository path. This is a positive separation and should be retained.

The demo is not proof of Supabase integration. Its application, resume and profile changes are session/demo behavior rather than evidence of backend persistence. A regression risk remains if future shared widgets accidentally receive demo repositories in authenticated routes; dedicated separation tests should be preserved and expanded.

## 7. Supabase Backend Audit

### Schema and workflow coverage (source-level)

| Feature | Main schema/RPC/function evidence | Assessment |
|---|---|---|
| Identity/roles | `20261108000100_identity.sql`; later employer migration | Two-role base exists; later third-role deviation |
| Companies/jobs | `20261108000200_employment.sql` | Published/active-employer model and job metadata present |
| Resumes/applications | `20261108000300_resumes_applications.sql` | Ownership, application relation and uniqueness present |
| Controlled submission/status | `20261108000400_controlled_operations.sql` | RPC-based checks and admin status transition model |
| Private resume storage | `20261108000500_private_storage.sql` | UUID ownership/path and restricted storage policy design |
| Profile workspace | `20261108000600_profile_workspace.sql` | Profile/preferences workspace and optimistic update patterns |
| Accessibility preferences | `20261109000700_accessibility_preferences.sql` | Preferences storage/validation integration |
| Candidate support | `20261118000800_candidate_support.sql` | Accommodation/messages/interviews schema exists; admin workflow completeness unverified |
| AI scans/matches | `20261122000900_ai_resume_scans.sql`, `20261122001000_ai_job_matches.sql` | Per-seeker result tables/RLS source present |
| Profile photos | `20261122001100_profile_photos.sql`, grants migration | Private photo design; see authorization concern below |
| Employer workspace | `20261127000100_*`, `20261127000200_*` | Scope violation and added RLS surface |
| Notifications | `20261128000300_seeker_notifications.sql` | In-app notification design; hosted Realtime not verified |

Base migrations use RLS and helper checks based on database profile state rather than trusting frontend role flags. Resume/application ownership, application uniqueness and controlled operations are positive source-level controls. Storage is intended to be private rather than public resume storage.

### Edge Functions

* `resume-finalize` is designed to finalize secured resume workflow.
* `resume-scan` reads a private resume, invokes an AI provider using server-side runtime secrets and stores results.
* `job-match` creates job/profile fit guidance and stores results.
* `provision-account` uses service-role capability to create job-seeker/employer accounts after an administrator check. It is part of the unapproved employer expansion and needs stronger operational controls.

The Edge Functions are source-reviewed only. Their deployed versions, JWT settings, secrets, provider key validity, outbound data handling and error paths against hosted Supabase were not checked.

### Backend concerns

1. Job-match should explicitly account for expired deadlines before creating/retrieving a match; source review did not establish a robust expiry guard.
2. AI functions send resume/profile-derived information to an external AI provider. There is no clearly evidenced user consent, retention disclosure, per-user rate limit, spend control or data processing notice in the reviewed source.
3. The profile-photo security-definer flow appears to check caller/path ownership but not clearly require an active job-seeker account in the same way as other protected writes. This is a source-level authorization consistency concern; it needs a focused RLS/RPC test.
4. `supabase/config.toml` has Realtime disabled for local configuration while the notification migration attempts a realtime publication. Hosted configuration parity is unknown.
5. In-app notification stream is not the same as Android push notification delivery. No Firebase Cloud Messaging/APNs-equivalent native push implementation was evidenced.

## 8. Admin Web Application

The separate admin Flutter Web app exists under `admin/`; it is not a mobile administrator substitute. It has configuration guarding, Supabase authentication, administrator shell/navigation, overview, PWD job-seeker, companies, job postings, applications and system-activity interfaces. Source includes backend repositories and administrator application-status actions.

Automated checks run during the audit found `flutter analyze` clean and the admin test suite completed successfully (14 test completions reported). A current `admin/build/web/index.html` artifact was observed, but the build command's final completion message was not captured in the audit log; treat the artifact as build evidence, not a fully witnessed release build.

The same app now also allows employer sign-in and renders `RecruitmentWorkspace`; that is not compatible with the approved scope. No hosted administrator login, company/job creation, system-activity source, or responsive browser walkthrough was performed in this audit.

## 9. UI/UX Audit

The current mobile UI uses a recognizable EnableWork+ blue/red brand direction, cards, explicit state messages, labels, FSL guides and readable job/application flows. It contains loading, empty and error states rather than relying only on silent failures. The dedicated offline screen is clearer than an inline connectivity exception.

Risks:

* Accessibility cards/guides plus dashboard content can create a dense, long scrolling home screen; assess at large text scale and with a screen reader.
* The custom gesture overlay can obscure ordinary controls or produce focus/activation ambiguity.
* The full offline screen prioritizes a retry message but removes access to potentially useful local/FSL content.
* AI result screens should consistently distinguish guidance from a hiring decision; this is important for fairness and clarity.
* Figma was not accessible for source-frame inspection in this audit, so no pixel-perfect or approved-design conformance claim is made.

## 10. Testing Report

### Executed during this audit

| Command/check | Result | Notes |
|---|---|---|
| `mobile`: `flutter analyze` | NOT CLEAN | 25 diagnostics: 2 warnings and 23 informational lint findings. Warnings include unused `_hit` in `lib/widgets/app_touch_guide.dart` and unused Material import in `test/offline_access_test.dart`. |
| `mobile`: `flutter test` | FAILED | One confirmed failure: `mobile/test/job_match_result_test.dart`, scenario **“swipe to Check job fit, double tap once, then hear review content”**. Reported focus mismatch: expected “Check job fit, button”; heard “Manila · On-site · Full-time”. Runner output was truncated before final summary, so exact total/pass/skip count cannot be honestly reported. At least 67 test completions were reported before the confirmed failure/output truncation. |
| `admin`: `flutter analyze` | PASSED | “No issues found.” |
| `admin`: `flutter test` | PASSED | Test runner reported “All tests passed!” with 14 completions. |
| Edge function mock tests | PASSED | `resume-finalize` edge test set reported 13 passing tests in prior safe audit execution. It does not validate deployed Supabase/OpenAI behavior. |

### Not executed

Database/RLS PGlite tests, service tests, remote/local Supabase tests, migrations, database pushes/resets and hosted Edge-function invocation were intentionally not run because this audit was read-only and prohibited backend connection/mutation. Device microphone/TTS/TalkBack/manual FSL checks were also not repeated as an audit walkthrough.

### Coverage gaps

* No independently captured end-to-end test for register → confirm email → sign-in → settings persist → upload private resume → apply → admin status → PWD notification.
* No hosted RLS negative testing for cross-user resume/photo/accessibility data.
* No native push notification test.
* No real-device screen-reader/keyboard/text-scale usability test.
* No AI provider error/rate/cost/consent/quality test.
* Gesture tests are currently failing around focus order and activation.

## 11. Security and Privacy Findings

This is a source-level review, not a penetration test or security certification.

Positive controls observed include role/status checks after mobile sign-in, RLS-oriented schema design, private resume/photo storage patterns, controlled application RPCs, no committed production secret found in reviewed source, runtime secret references rather than hardcoded OpenAI keys, and strict mobile configuration allow-listing for the known project/local hosts.

Risks and unverified assumptions:

* The employer expansion creates new authorization paths and a service-role provisioning function outside approved scope.
* AI scans transmit highly sensitive employment/resume content to an external provider. Explicit informed consent, retention terms, data minimisation, rate/spend limits, and audit logging were not evidenced.
* Profile photo active-account enforcement requires dedicated test/review.
* Actual hosted RLS, Storage, Auth email configuration, Edge JWT enforcement and secret management were not verified.
* Microphone audio is handled by Android recognition APIs, but the reviewed source does not constitute a complete user-facing audio privacy notice.
* Error messages should remain careful not to expose account-existence or backend internals; live error responses were not checked.

## 12. Development Progress

**Estimated approved-scope development progress: 68%.** This is a scope-weighted engineering estimate, not a product claim.

Method: core PWD mobile workflows (authentication, profile, jobs, resumes, applications) receive most weight and are substantially implemented in source; accessibility/voice and separate admin web exist but are incomplete/unverified; backend schema/RLS is broad but not live-validated; security/privacy/deployment/validation reduce completion; the unapproved employer work is not credited toward approved scope.

Illustrative weighting: PWD core workflow 30/35, accessibility/voice 10/20, admin web 10/15, backend/RLS/storage 13/15, QA/security/deployment 5/15 = **68/100**.

## 13. Verification Progress

**Estimated verification progress: 36%.**

Method: source inspection, mobile widget/unit testing, clean admin analysis/tests, and Edge mock tests provide meaningful evidence. Verification is limited by one known mobile failure, mobile analyzer warnings, absent full mobile test summary, no hosted backend/RLS/Auth/Storage/AI verification during this audit, no formal device/TalkBack/microphone walkthrough, no usability study and no deployment verification. The estimate intentionally does not count source presence as proof that a workflow works in production.

## 14. Issues and Risks

| ID | Severity | Affected area | Evidence | Suggested remediation |
|---|---|---|---|---|
| ARC-01 | **Critical** | Approved architecture | Employer role/login/dashboard/provisioning in `20261127000100_*`, `20261127000200_*`, admin source | Freeze scope; approve formally or remove employer paths/migrations before release. |
| DOC-02 | **High** | Architecture/maintenance | README/admin README contradict current roles and AI implementation | Update architecture decision record and all operational docs after scope decision. |
| AI-03 | **High** | Privacy/cost/fairness | Resume/profile information is sent to AI provider; no clear consent/retention/rate/spend evidence | Add explicit consent, minimisation, retention notice, quotas, budget alerts and failure/abuse tests. |
| QA-04 | **High** | Mobile accessibility | Confirmed failing Check Job Fit custom gesture test; mobile analyze not clean | Fix focus order/semantic target resolution, add regression tests, then test on Android with TalkBack. |
| SEC-05 | **High** | Authorization | Service-role `provision-account` and added employer paths materially widen attack surface | Remove if scope rejects employer role; otherwise add rate limits, auditable authorization, abuse controls and hosted negative tests. |
| ACC-06 | **Medium** | Voice-first interaction | Custom gesture layer may conflict with Flutter/native TalkBack; no user walkthrough | Keep optional, prioritize native semantics, run task tests with blind users. |
| OFF-07 | **Medium** | Offline UX | Full offline screen blocks FSL/local help | Offer safe cached/local FSL guidance and clear feature-specific offline states. |
| NTF-08 | **Medium** | Notifications | Source has in-app stream; no native push implementation; Realtime parity unverified | Define notification product requirement; test hosted Realtime or implement FCM only if needed. |
| SEC-09 | **Medium** | Profile photos | Active-account check appears inconsistent in photo RPC/storage path | Add RLS/RPC regression test for suspended/deactivated users and fix if confirmed. |
| QA-10 | **Medium** | Release confidence | No live end-to-end backend/device verification | Establish repeatable test matrix and release checklist. |
| FSL-11 | **Medium** | Product claims | Video library/camera mirror is not recognition | Remove any “live trained/validated recognition” wording; use qualified FSL content review. |
| UX-12 | **Low** | UI polish | Dense card stacks and FSL/voice components need large-text inspection | Conduct responsive/text-scale walkthrough and simplify hierarchy. |

## 15. Recommended Roadmap

1. **Scope and security reconciliation (first).** Decide whether employers are in the approved capstone scope. If no, remove the unapproved role/workspace/provisioning path in a separately approved change; if yes, amend requirements, threat model, documentation, tests and data model.
2. **Core PWD path verification.** In a separate authorised test plan, run a hosted test account through registration, email confirmation, login, saved accessibility preferences, private resume upload/select, job search/detail, application submit, admin status, and notification receipt. Capture expected/actual results without production data.
3. **Accessibility quality phase.** Fix the failing focus/gesture test, clean analyzer warnings, test native TalkBack, TTS, microphone permission/recognition, large fonts, high contrast, reduced motion, and keyboard path. Include participants who use assistive technology where possible.
4. **AI safety/integration phase.** Add consent and privacy copy, quotas/cost controls, standardized result/error states, audit logs, provider-failure tests and a clear “guidance, not hiring decision” explanation.
5. **Release hardening.** Run database RLS negative tests under a permitted localhost-only security gate, review Storage and Edge Function deployments, test backend configuration parity, update docs and establish CI/release checks.

## 16. Recommended Immediate Next Step

**Make and document the architecture decision on the employer role before any further feature work.**

Justification: it is the only Critical finding, changes who may authenticate and manage job data, expands the service-role attack surface, contradicts the approved requirements and makes every next backend/UX/security test ambiguous. Fixing gestures or adding features first would risk validating the wrong system.

## 17. Evidence and File References

### Main application and accessibility

* `mobile/lib/main.dart`
* `mobile/lib/main_demo.dart`
* `mobile/android/app/src/main/kotlin/com/enableworkplus/enablework_plus/MainActivity.kt`
* `mobile/lib/screens/auth_screen.dart`
* `mobile/lib/screens/dashboard_screen.dart`
* `mobile/lib/screens/jobs_screen.dart`
* `mobile/lib/screens/authenticated_job_flow.dart`
* `mobile/lib/screens/profile_screen.dart`
* `mobile/lib/screens/sign_library.dart`
* `mobile/lib/widgets/voice_guidance.dart`
* `mobile/lib/widgets/app_touch_guide.dart`
* `mobile/lib/widgets/account_gesture_guide.dart`
* `mobile/lib/screens/resume_scan_screen.dart`
* `mobile/lib/screens/job_match_screen.dart`
* `mobile/lib/services/notification_repository.dart`

### Backend and migrations

* `supabase/migrations/20261108000100_identity.sql` through `20261125000100_resume_scan_service_grants.sql`
* `supabase/migrations/20261127000100_employer_role.sql`
* `supabase/migrations/20261127000200_employer_workspace.sql`
* `supabase/migrations/20261128000300_seeker_notifications.sql`
* `supabase/functions/resume-finalize/`
* `supabase/functions/resume-scan/index.ts`
* `supabase/functions/job-match/index.ts`
* `supabase/functions/provision-account/index.ts`
* `supabase/config.toml`

### Administrator app, tests and docs

* `admin/lib/main.dart`
* `admin/lib/services/auth_service.dart`
* `admin/lib/screens/admin_shell.dart`
* `admin/lib/screens/recruitment_workspace.dart`
* `admin/test/`
* `mobile/test/`, especially `mobile/test/job_match_result_test.dart`
* `supabase/tests/`
* `README.md`, `admin/README.md`, `docs/`

### Repository state observed

* Branch: `main`.
* Recent history includes `ddd5013 Add voice-first accessibility, offline FSL guides, and AI review fixes`, `d3862cf feat: add secure AI job matching flow`, and `a79e9ef feat: add mobile AI resume scan flow`.
* The working tree was already dirty before this audit, including tracked changes and untracked employer/notification/accessibility files. This audit did not alter that state.

## 18. Audit Limitations

* This was a source-level review. I did not connect to hosted Supabase, invoke live Edge Functions, inspect hosted secrets, run migrations, push a database, reset a database, or inspect actual production records.
* Local Supabase/PGlite security and service tests were intentionally not run because of the audit's backend safety rules.
* No independent on-device walkthrough was performed during this audit for sign-in, email confirmation, audio, microphone recognition, TTS, TalkBack, native gestures, resume upload, submission, notifications or AI results.
* The Figma reference could not be inspected through the available audit path, so no pixel-perfect/design-approval assertion is made.
* Test output for the full mobile suite was truncated after the confirmed gesture failure; no precise final test total, skipped count or completed pass count can be claimed.
* This report is not legal, privacy, accessibility, or security certification.

---

**Audit preservation statement:** No source code, database records, configuration, migrations, environment values, Git history, branch state, staging area, commit, push, reset, checkout, cleanup, or deployment were changed during this audit. Only this requested report file was added. Stop here pending approval for a separately scoped implementation phase.
