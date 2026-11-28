# ENABLEWORK+ PHASE 1 — ARCHITECTURE & SECURITY RECONCILIATION PLAN

**Status:** Planning and source-review only — implementation is not authorised by this document.  
**Prepared:** 28 November 2026 (Asia/Taipei)  
**Baseline:** `docs/ENABLEWORK_PLUS_FULL_AUDIT_2026-11-28.md`  
**Approved architecture:** exactly two runtime roles: `job_seeker` and `system_administrator`.

## 1. Purpose and scope

This plan reconciles the current EnableWork+ working tree with the approved two-role architecture without deleting company or job data, weakening RLS, or reverting unrelated mobile, AI, notification, accessibility, resume, and administrator work.

It covers only the unauthorised employer role, employer account/provisioning flow, employer-specific authorization, and related documentation/tests. It does **not** approve implementation, database access, migration execution, deployment, data mutation, Git operations, or unrelated refactoring.

## 2. Source-review boundary and current repository state

### Confirmed current state

* Current branch is `main`.
* The working tree is already dirty, with both tracked modifications and untracked files. Relevant untracked items include `admin/lib/screens/recruitment_workspace.dart`, `supabase/functions/provision-account/`, `supabase/migrations/20261127000100_employer_role.sql`, `supabase/migrations/20261127000200_employer_workspace.sql`, and `supabase/tests/provision-account.test.mjs`.
* No local or hosted Supabase connection, SQL query, migration, reset, push, deployment, environment/secret modification, package installation, Git mutation, source modification, or deletion was performed during this Phase 1 planning review. This plan file is the sole requested output.
* The prior audit is a useful baseline, but the findings below were rechecked against the current source rather than assumed from that report.

### Assumptions that require later confirmation

* It is unknown whether the two employer migrations or `provision-account` function have been deployed to every target environment. The implementation must therefore support the case where they have already been applied.
* It is unknown whether legacy employer-auth users, `employer_members` rows, or employer-sent invitations exist in a hosted database. The plan preserves data rather than assuming it is empty.
* The approved scope permits administrator management of company records and job postings. It does not explicitly require administrator-created PWD accounts. The recommended design therefore removes the service-role provisioning function unless there is a separate written approval for that narrower admin-only workflow.

## 3. Confirmed architecture findings

### 3.1 Approved functionality that already exists and must remain

| Capability | Confirmed source evidence | Preserve? |
|---|---|---|
| PWD mobile authentication and role validation | `mobile/lib/services/auth_service.dart` only accepts `AppRole.jobSeeker` | Yes |
| System Administrator web authentication | `admin/lib/services/auth_service.dart`, `admin/lib/screens/auth_screen.dart` | Yes, restrict to administrator only |
| Admin-owned companies | `supabase/migrations/20261108000200_employment.sql`; `admin/lib/services/admin_repository.dart` | Yes |
| Admin-created/edited job postings | Base jobs policies plus admin UI/repository | Yes |
| Controlled publish/close operation | `public.set_job_status` in `20261108000400_controlled_operations.sql` | Yes, restore administrator-only authorization |
| PWD job discovery and application workflow | `mobile/lib/services/seeker_repository.dart`, submission RPC | Yes |
| Resume/privacy controls | migrations `003`–`006`, related mobile repositories | Yes |
| Administrator application monitoring/status update | `admin/lib/services/admin_repository.dart`, `set_application_status` | Yes |
| PWD invitation inbox and notification | `mobile/lib/screens/job_invitations.dart`, `seeker_notifications` migration | Yes, convert sender authority to admin-only |

### 3.2 Employer-specific implementation that violates the approved architecture

| Area | Confirmed finding | Consequence |
|---|---|---|
| Role enum | `20261127000100_employer_role.sql` adds `employer` to `public.app_role` | Third role exists in the database type |
| Auth profile trigger | `20261127000200_employer_workspace.sql` replaces `private.handle_new_user()` and creates employer profile/membership rows from app metadata | Allows an employer-account path |
| Membership table/helper | `public.employer_members` and `private.manages_company(uuid)` | New authorization model outside approved scope |
| RLS policies | `employer_company`, `employer_jobs`, `employer_create`, `employer_edit` | Employer can read/manage assigned companies/jobs |
| Publish RPC | Employer migration replaces `public.set_job_status` to accept administrator **or** company manager | Employer can publish/close postings |
| Invitation RLS/RPCs | `read_invitations`, `invitation_candidates`, `invite_to_job`, `close_job_invitation` include `private.manages_company` | Employer can search PWD names and invite/withdraw |
| Web auth model | `admin/lib/models/account_profile.dart` includes `AppRole.employer` | Frontend accepts third role |
| Web authorization | `admin/lib/services/auth_service.dart` accepts administrator or employer | Employer login succeeds in web app |
| Web routing | `admin/lib/screens/auth_screen.dart` detects employer and opens a recruitment workspace | Employer dashboard/workspace exists |
| Recruitment UI | `admin/lib/screens/recruitment_workspace.dart` supports employer job editing/publishing/inviting and account creation | Unapproved employer self-service and provisioning workflow |
| Function/service role | `supabase/functions/provision-account/index.ts` creates employer or seeker Auth accounts through `auth/v1/admin/users` | Service-role access expands the attack surface |
| Function config | `supabase/config.toml` enables `provision-account` | Endpoint is configured as an active function |
| Tests | `supabase/tests/database.test.mjs`, `supabase/tests/provision-account.test.mjs`, admin auth/config tests assert employer behaviour | Current tests normalize the wrong architecture |

### 3.3 Employer is still a valid business-domain term

The existing `public.employers` table represents **company records**, and `jobs.employer_id` is the correct company relationship. These must not be removed. In this plan, “remove employer” means remove the employer **authentication role and self-service access surface**, not company data, company CRUD, or job-company relations.

## 4. Reconciliation decision

### Recommended decision

Adopt a **forward-only two-role corrective migration** and remove the employer-facing web/function source. Do not edit, delete, reorder, or rewrite historical migrations `20261127000100_employer_role.sql` and `20261127000200_employer_workspace.sql`.

### Why a forward migration is necessary

Editing historical migration files would only change a fresh database replay; it would not remove an enum value, policy, function, table, trigger behavior, or deployed Edge Function from any database that may already have received them. It would also make migration history diverge across environments.

A forward migration can safely:

1. remove employer permissions and routes,
2. restore administrator-only publication/invitation authority,
3. neutralize future employer profile creation,
4. retain existing company, job, invitation, and notification records, and
5. leave the irreversible Postgres enum value as an inert legacy value instead of attempting an unsafe enum/type rewrite.

## 5. Proposed database migration strategy

### Proposed new migration

Create one new, timestamped migration during the authorised implementation phase, for example:

`supabase/migrations/<timestamp>_two_role_architecture_reconciliation.sql`

The exact timestamp must be generated at implementation time after confirming the latest migration filename. Do not use a backdated timestamp.

### 5.1 Preserve domain data and legacy records

The migration must **not** drop or truncate:

* `public.employers`
* `public.jobs`
* `public.job_invitations`
* `public.seeker_notifications`
* any application, resume, profile, company, or job relationship
* `public.employer_members` in the first corrective migration

`public.employer_members` should be retained as a locked legacy table rather than dropped, because a drop would destroy membership evidence/data. It must have no policies, grants, function paths, UI, or runtime role that can make it actionable.

### 5.2 Neutralize legacy employer profiles without deleting them

`public.app_role` cannot safely have an enum value removed in place. The migration must not attempt to rewrite the enum or recreate `profiles`.

Instead:

1. update existing `profiles` rows with `role = 'employer'` to `account_status = 'suspended'`; and
2. add a narrowly scoped trigger/function or equivalent constraint that prevents creating or reactivating an employer profile. The rule must permit only legacy **suspended** employer rows until a separately approved archival/deletion policy exists.

This is reversible at the data level, preserves audit evidence, and ensures that existing employer sessions lose profile/RLS access after the migration. The implementation should explicitly test existing employer rows before and after suspension.

Do **not** automatically delete from `auth.users`. If the final product requirement is “authentication itself must be blocked,” schedule a separate, approved, reversible Auth-administration operation to ban the identified legacy accounts after a backup/record review. Suspending the profile and removing all applicable RLS paths is the database-side prerequisite and does not destroy identity records.

### 5.3 Restore new-user behavior

Replace the employer-aware `private.handle_new_user()` with the original approved behavior: every ordinary Auth sign-up creates a `job_seeker` profile, `job_seeker_profiles` row, and `accessibility_preferences` row; user/app metadata must not create administrator or employer roles.

The trusted administrator bootstrap route remains separate and must not be exposed to client roles. New administrator creation remains an operational/bootstrap responsibility, not public sign-up.

### 5.4 Reconcile RLS, grants, helpers and controlled RPCs

The corrective migration should execute in a transaction and in this dependency order:

1. Lock/suspend legacy employer profiles.
2. Drop employer-dependent policies:
   * `employer_company` on `public.employers`
   * `employer_jobs`, `employer_create`, `employer_edit` on `public.jobs`
   * the employer-inclusive `read_invitations` policy on `public.job_invitations`
3. Replace `public.set_job_status(uuid, public.job_status)` with the original administrator-only authorization check from `20261108000400_controlled_operations.sql`.
4. Replace invitation access with two-role rules:
   * administrators can read invitations, find active PWD candidates, create invitations, and withdraw pending invitations;
   * an active PWD job seeker can read only their own invitations and decline only their own pending invitation;
   * no employer/company-manager predicate remains.
5. Revoke execute from public/anon/authenticated and re-grant only the intended authenticated execution for the revised public invitation RPCs, matching the repository’s existing privileged-RPC pattern.
6. Drop `private.manages_company(uuid)` only after all policies/functions that depend on it have been replaced. Revoke its execute grant before drop as defence in depth.
7. Keep `public.employer_members` RLS enabled and grants absent. Do not use it from any remaining policy/function/UI.
8. Leave the original administrator company/job create/update policies and grants in place. They are required for approved admin company/job management.
9. Leave `public.job_invitations` and its notification trigger intact; they remain valid when the administrator is the sender. Ensure invitation `sent_by` continues to record the signed-in administrator.

### 5.5 Realtime/notification compatibility

`20261128000300_seeker_notifications.sql` has a foreign key to `job_invitations` and an invitation-insert trigger. The corrective migration must not drop or recreate `job_invitations`, because that would break existing invitation notifications and delete notification linkage. Only sender authority and RLS/RPC authorization change.

### 5.6 Migration preflight and rollback approach

Before executing in any environment, the implementation phase must:

* back up/schema-dump according to the project’s approved process;
* inspect migration status and detect whether employer migrations are already applied;
* count legacy employer profile/member/invitation rows without exposing PWD data in logs;
* apply to a disposable local/staging environment first;
* run RLS negative tests and approved end-to-end tests;
* execute production only with owner approval.

The migration must be idempotent where practical (`drop policy if exists`, guarded function replacement) but must not hide unexpected schema mismatch. A rollback is principally a controlled forward migration restoring the previous policies, not a destructive migration rollback. Do not resume employer access as an operational “rollback” without a new architecture decision.

## 6. Edge Function reconciliation strategy

### `provision-account`

Confirmed source evidence shows this function is called only from `RecruitmentWorkspace` and supports both `job_seeker` and `employer`; its test file also only covers that endpoint. It calls Supabase Auth Admin API using `SUPABASE_SERVICE_ROLE_KEY`.

**Recommended action: remove the function completely.** The approved scope already has PWD self-registration and does not require a service-role browser-triggered account-creation flow. Removing it eliminates the only confirmed application-level service-role account provisioning capability and its employer path.

During the authorised implementation phase:

1. remove `supabase/functions/provision-account/index.ts`;
2. remove its `supabase/config.toml` function stanza;
3. remove `supabase/tests/provision-account.test.mjs` and any test command/reference that invokes it;
4. remove the deployed function through the approved Supabase deployment process; and
5. verify an existing administrator cannot invoke it and that no production client references it.

If a future written requirement explicitly authorizes **administrator-created PWD accounts**, create a separate, narrower design review. It must accept only `job_seeker`, forbid role metadata override, include rate/audit controls and account ownership/confirmation policy. Do not retain the current general provisioner merely for that hypothetical requirement.

### Other functions

`resume-finalize`, `resume-scan`, and `job-match` are not employer provisioning functions and should not be removed in this Phase 1 reconciliation. Their own privacy/cost/security audit findings remain separate work.

## 7. Admin web reconciliation strategy

### Required source changes

1. **`admin/lib/models/account_profile.dart`** — remove `AppRole.employer` and the `'employer'` JSON mapping. Unknown roles, including legacy employer, must fail closed as “Account unavailable.”
2. **`admin/lib/services/auth_service.dart`** — `requireAccess()` must accept only `AppRole.systemAdministrator`.
3. **`admin/lib/screens/auth_screen.dart`** — remove `_employer`, employer conditional routing, employer-specific sign-in copy, and direct `RecruitmentWorkspace` opening. The page must say “System Administrator”/“Administrator” only.
4. **`admin/lib/screens/admin_shell.dart`** — preserve company/job management. Change “Recruitment and accounts” to an administrator-only recruitment/job-postings view; remove any account-creation implication and do not pass an `administrator` bypass flag.
5. **`admin/lib/screens/recruitment_workspace.dart`** — retain and refactor this file in place rather than deleting it, because it contains useful administrator job posting, publish/close, and invitation UI. Make it administrator-only and remove:
   * `administrator` constructor switch;
   * `provision()`;
   * account type selector;
   * employer/company selector for account creation;
   * `client.functions.invoke('provision-account', ...)`;
   * “Create account” UI.

The resulting screen should be renamed in copy to something accurate such as “Recruitment” or “Job postings and invitations”; only an already authorized administrator can reach it through `AdminShell`.

### Preserve approved administrator functions

The refactored recruitment screen must keep the following administrator actions: load active company records, create/edit jobs attached to an admin-selected company, publish/close through `set_job_status`, search active PWD candidates, send an invitation, and withdraw a pending invitation. The server-side RLS/RPC layer remains authoritative; hiding controls is not treated as authorization.

## 8. Mobile reconciliation strategy

### No role expansion on mobile

`mobile/lib/services/auth_service.dart` already accepts only `job_seeker`; no employer login behavior was found in the mobile sign-in route. Keep that fail-closed behavior.

### Preserve invitations

`mobile/lib/screens/job_invitations.dart` and `mobile/lib/services/notification_repository.dart` are PWD-only consumers. They should remain unchanged except for any test/wording adjustment needed to reflect that the sender is an administrator acting for a company, not a self-service employer user. Their backend contract (`job_invitations`, `close_job_invitation`, `seeker_notifications`) remains valid after the admin-only RLS rewrite.

## 9. Exact file plan

### Files to modify in the authorised implementation phase

| File | Planned change |
|---|---|
| `admin/lib/models/account_profile.dart` | Remove employer enum/mapping; fail closed for it. |
| `admin/lib/services/auth_service.dart` | Restrict access to system administrator only. |
| `admin/lib/screens/auth_screen.dart` | Remove employer state, copy, routing and workspace path. |
| `admin/lib/screens/admin_shell.dart` | Retain admin recruitment access but remove account-provisioning wording/flag. |
| `admin/lib/screens/recruitment_workspace.dart` | Refactor as an administrator-only job posting/invitation workspace; remove provisioning UI/action. |
| `admin/test/auth_screen_test.dart` | Assert administrator-only text/flow. |
| `admin/test/config_security_test.dart` | Assert legacy employer/unknown role fails closed. |
| `supabase/config.toml` | Remove `functions.provision-account` configuration. |
| `supabase/tests/database.test.mjs` | Replace employer membership lifecycle test with two-role/RLS/invitation regression tests; update any expected table/policy counts only after carefully reviewing all migrations. |
| `README.md` | Keep and correct two-role architecture, current project phase and implemented AI/admin facts. |
| `admin/README.md` | Align with actual administrator-only implementation and removed provisioner. |
| `mobile/README.md` | Correct stale claims where they contradict currently retained functionality, while preserving the two-role statement. |
| `docs/database/security-matrix.md` and any other documentation that describes roles/functions | Update only after the new architecture is implemented and tested. |

### Files to add in the authorised implementation phase

| File | Planned purpose |
|---|---|
| `supabase/migrations/<timestamp>_two_role_architecture_reconciliation.sql` | Forward corrective migration described in Section 5. |
| Focused admin/widget tests if the existing test files cannot clearly express routing and employer-rejection regression coverage | Verify no third-role route is reachable. |

### Files to remove in the authorised implementation phase

| File | Rationale |
|---|---|
| `supabase/functions/provision-account/index.ts` | Unapproved employer/account provisioning service-role endpoint. |
| `supabase/tests/provision-account.test.mjs` | Tests a removed unapproved endpoint and employer account flow. |

### Files explicitly not to remove

* `supabase/migrations/20261127000100_employer_role.sql`
* `supabase/migrations/20261127000200_employer_workspace.sql`
* `public.employers` records or the company CRUD source
* job/company relationships, applications, resumes, job invitations, seeker notifications, or unrelated mobile accessibility/AI code

Historical migrations remain part of migration history; the corrective migration supersedes their runtime effects.

## 10. Test plan

### Database/RLS tests to add or replace

Run only after the local Supabase/PGlite security gate is explicitly approved.

1. Fresh ordinary Auth user with forged `enablework_role=employer` metadata receives a job-seeker profile, not an employer role.
2. A legacy `profiles.role='employer'` record is suspended by the corrective migration and cannot select/update protected application data.
3. No active employer profile can be inserted/re-activated through the supported profile/auth paths.
4. An active administrator can create/update company records, create/edit a job, publish it, and close it.
5. A PWD job seeker cannot create/update a company/job, publish/close a job, search candidates, invite a PWD, or withdraw an invitation.
6. A legacy employer cannot read assigned company/job management records through former policies, create/edit/publish jobs, search candidates, invite, or withdraw.
7. An administrator can create/withdraw an invitation for a published job belonging to an active company.
8. The invited active PWD can read only their invitation, decline it, and receive exactly one private invitation notification.
9. Another PWD cannot read/mark/decline that invitation or notification.
10. Existing application, resume, published job, company and notification protections continue to pass.
11. Migration preserves row counts/foreign-key integrity for `employers`, `jobs`, `job_invitations` and `seeker_notifications` in a fixture containing legacy employer data.

### Admin tests to update/add

1. `AccountProfile.fromJson` rejects employer and unknown roles.
2. `AuthService.requireAccess` rejects a legacy employer session and signs it out in sign-in flow.
3. Authentication copy says administrator only.
4. No “Create account”, “Employer”, or employer routing control is rendered.
5. Administrator recruitment screen still renders job create/edit/publish/close/invite controls.
6. Administrator navigation remains responsive and company/job/application views remain reachable.

### Mobile regression tests

1. Existing job-invitation screen can load/review/decline an invitation using the unchanged PWD contract.
2. Notification inbox renders invitation notifications and does not depend on employer login.
3. Mobile auth still rejects administrator and legacy employer roles.
4. Existing job discovery/application/resume tests continue to pass.

### Deployment verification after test approval

1. Run static analysis and relevant Flutter/admin tests.
2. Run the approved local database security suite.
3. Deploy the corrective migration to a staging environment; inspect policy/function existence and legacy-account access denial.
4. Deploy source/function removal and explicitly remove the hosted `provision-account` function.
5. Run an admin-to-PWD invitation and notification walkthrough using approved test accounts.
6. Only then consider production migration/deployment, with backup and owner approval.

## 11. Risks and mitigations

| Risk | Severity | Mitigation |
|---|---|---|
| Editing old migrations creates divergent databases | Critical | Add a forward corrective migration only. |
| Dropping `employer_members` destroys evidence/data | High | Preserve the table as locked legacy data; remove access paths first. |
| Removing `job_invitations` breaks notifications/mobile UI | High | Preserve table/triggers; rewrite sender authorization to admin-only. |
| Legacy employer sessions remain authenticated at Supabase Auth layer | High | Suspend profiles, remove all RLS/app access, and optionally conduct a separately approved reversible Auth-ban operation. |
| Removing the provisioner unexpectedly breaks a required PWD onboarding process | Medium | Confirm written requirements; PWD self-registration already exists. Retain no service-role endpoint by default. |
| Refactoring RecruitmentWorkspace accidentally removes admin job features | High | Refactor in place, test admin create/edit/publish/close/invite flows before deleting any UI. |
| Notification migration assumes invitation table exists | High | Do not drop/recreate invitations; test notification foreign keys/triggers. |
| Dirty working tree causes accidental inclusion of unrelated work | High | Use file-by-file review, narrow staging and review diffs. Do not reset/clean/revert unrelated files. |
| Enum value cannot be physically removed safely | Medium | Treat `employer` as suspended legacy-only; prevent active use through trigger/RLS/UI. |

## 12. Proposed execution order

1. Obtain approval for this plan and separately confirm that administrator-created PWD accounts are not required; otherwise scope a replacement first.
2. Capture a safe backup/migration-state snapshot and inventory legacy employer data in each target environment.
3. Implement admin model/auth/routing and recruitment-workspace changes in a focused branch without touching unrelated dirty files.
4. Remove the provisioning function source/config/test, subject to the PWD provisioning decision.
5. Add the forward corrective migration and update database security tests in the same reviewed change.
6. Update documentation only after the implementation accurately reflects the two-role architecture.
7. Run static analysis, admin/mobile tests, and approved local database tests.
8. Test in staging, including legacy employer denial, administrator job/company workflows, PWD invitation/notification, and no regression to applications/resumes.
9. Review the exact diff, obtain owner approval, then deploy in the approved environment order.
10. Verify removal of the hosted `provision-account` function and monitor for failed legacy sessions after deployment.

## 13. Acceptance criteria

Phase 1 is accepted only when all of the following are true:

1. The app and database authorization model has only active `job_seeker` and `system_administrator` roles.
2. Employer/company records exist solely as administrator-managed business data; no employer can log in, register, receive a web workspace, create/edit/publish a job, search PWD users, send invitations, or access a company-management path.
3. Existing companies, jobs, resumes, applications, invitations, and notifications are retained and their foreign-key relationships are intact.
4. The administrator can still create/update companies and jobs and publish/close postings under RLS/RPC enforcement.
5. The administrator can still invite a PWD to an eligible published job; the PWD can review/decline their own invitation and receive only their own notification.
6. PWD mobile authentication remains limited to active job seekers; mobile does not gain an employer route.
7. The `provision-account` function is absent from source/config/deployment unless a separate, approved, job-seeker-only design replaces it.
8. Employer RLS policies, `private.manages_company`, employer grants and employer-specific RPC paths are absent or unreachable after the corrective migration.
9. Tests assert the two-role model and pass, including new negative authorization cases.
10. Root/admin/mobile documentation consistently describes the current two-role architecture and no longer contains contradictory implementation claims.
11. No unrelated dirty working-tree changes are modified, discarded, staged, committed, or deployed as part of the reconciliation.

## 14. Approval gate

This is a plan only. Do not implement, create the corrective migration, remove the Edge Function, access Supabase, run database tests, or make Git changes until the owner explicitly approves a separate implementation request.
