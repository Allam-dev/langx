# Software Requirements Specification

Language Exchange Platform · Version 1.0 · December 3, 2026

## 1. Introduction

### 1.1 Purpose

This document defines what the Language Exchange Platform must do. It turns the discovery and requirements work into numbered, testable requirements. It deliberately says nothing about technology choices. Those belong to the technical design stage.

### 1.2 Project context

This is a practice and portfolio project built by one developer. Its goals are to practice the full software lifecycle (idea, requirements, design, implementation, testing, deployment), to practice backend engineering (authentication, real-time communication, concurrency, webhooks, security), and to produce a deployed system with a mobile app, a web app, and one shared API.

### 1.3 Problem statement

Language learners lack a safe and easy way to practice speaking with other people who are learning the same languages. The platform lets verified users create and join live sessions (from 1-to-1 calls up to 10 people) built around a chosen language pair.

### 1.4 Scope

**In scope:** accounts, email verification, identity verification through a replaceable provider module (a mock service is built for this project), session creation, search and joining, text, voice and video communication inside sessions, plans (Free, Premium, Platinum), blocking, reporting and automatic suspension, basic analytics, and admin tools.

**Out of scope for this version:** real ID verification, real payments, stored chat history, contacts or friends lists, automated content moderation, and any recording of sessions. See section 9.

### 1.5 Definitions

| Term | Meaning |
| --- | --- |
| Session | A live meeting with a number of seats. 2 seats means a 1-to-1 call. |
| Creator | The user who creates a session. Plan limits, age tier and gender mode come from the creator. |
| Member | A user who joined a session created by someone else. |
| Seat | One place in a session. The creator also holds a seat. |
| Age tier | Teen (13 to 17) or Adult (18+), computed from the verified date of birth. |
| Gender mode | A session setting: Mixed, or Same as creator. |
| Plan | Free, Premium or Platinum. Defines maximum seats and maximum duration. |
| Verification Service | The external provider (mocked in this project) that checks identity and returns verified data. |
| Identity hash | A keyed hash of the person’s identity, computed by the Verification Service. It is unique per person. |
| Deadline | The moment a session or a member’s stay ends. |

### 1.6 Conventions

Requirement IDs look like FR-SES-05 (functional), BR-05 (business rule), NFR-PERF-01 (non-functional) and SEC-03 (security test). Priority is **Must** (needed for the MVP) or **Should** (after the MVP works). Every Must requirement has acceptance criteria written as Given, When, Then, or an equivalent testable statement.

## 2. Overall description

### 2.1 Actors

- **Guest:** not logged in. Can register and log in.
- **User:** a registered person. What a user can do depends on their verification status, age and plan.
- **Admin:** reviews reports and suspensions, and assigns plans.
- **Verification Service (external):** checks identity and sends results to the platform by signed webhook.
- **Email service (external):** sends verification and notification emails.

### 2.2 System context

A mobile app and a web app both talk to one backend API. The backend owns all rules and all data. The Verification Service is a separate system that calls the backend through webhooks. Technology choices are made later.

### 2.3 Assumptions and constraints

- Solo developer, limited time, free or cheap hosting.
- The platform is for users aged 13 and over.
- One API serves mobile and web.
- Users have a stable internet connection for voice and video.
- Payments are not built now, but the design must allow adding them later (see FR-PLN-04).

## 3. Business rules

- **BR-01 Minimum age.** Users must be at least 13. Eligibility is computed from the verified date of birth at every request.
- **BR-02 Age tiers.** Teen is 13 to 17 and Adult is 18 and over. Users of different tiers can never see, find, join or reach each other in any way. This is a hard wall.
- **BR-03 Verified before use.** A user must have both a verified email and a verified identity before using any feature other than login and verification.
- **BR-04 One person, one account.** The identity hash is unique across all accounts.
- **BR-05 One session at a time.** A user can be in at most one session at a time, as creator or as member, across all devices. While in a session, the user cannot create or join another.
- **BR-06 Plans.** Limits per plan are in the table below and are stored as data, not in code.
- **BR-07 Hard seat cap.** No session can have more than 10 seats, whatever the plan.
- **BR-08 Creator decides the session.** The session’s plan limits, age tier and gender mode come from its creator.
- **BR-09 Gender mode.** A session is Mixed (men and women may join) or Same as creator (only users of the creator’s gender may join). The creator’s gender comes from verified data.
- **BR-10 Deadlines.** The session clock starts when the first member (anyone other than the creator) joins, and it pauses whenever no member is present. The session ends when that clock reaches the creator’s plan duration. Each member is removed at their join time plus their own plan duration. Whichever deadline comes first applies.
- **BR-11 No content storage.** Text, voice and video of a session are never stored. When a session ends, its content is gone.
- **BR-12 Server authority.** Every rule is enforced by the server. The apps only mirror the rules for display.

| Plan | Max seats | Max duration |
| --- | --- | --- |
| Free | 2 | 10 minutes |
| Premium | 4 | 20 minutes |
| Platinum | 10 | 45 minutes |

## 4. Functional requirements

### 4.1 Accounts and access (AUTH)

- **FR-AUTH-01 (Must)** A guest can register with an email and a password. *Acceptance:* a valid new email creates an account in the “unverified” state. A duplicate email is rejected.
- **FR-AUTH-02 (Must)** The platform sends a 6-digit single-use verification OTP to the user’s email. The OTP expires after 10 minutes, allows at most 5 failed verification attempts, and enforces a 60-second resend cooldown. *Acceptance:* a valid OTP marks the email verified and is invalidated immediately. An expired, reused, or rate-limited OTP is rejected.
- **FR-AUTH-03 (Must)** A user can log in and log out, on several devices. Access is by short-lived tokens that can be refreshed.
- **FR-AUTH-04 (Must)** Until both email and identity are verified, and while the user is under 13, every endpoint except login, logout, verification and “my status” is rejected. *Acceptance:* a user with only a verified email who calls the search endpoint directly gets a rejection.

### 4.2 Identity verification (VER)

- **FR-VER-01 (Must)** A user with a verified email can start identity verification with the Verification Service.
- **FR-VER-02 (Must)** The Verification Service reports the result to the platform by webhook: status, date of birth, gender, country and identity hash. The platform stores date of birth, gender, country and the hash.
- **FR-VER-03 (Must)** Every webhook must carry a valid signature and a timestamp no older than 5 minutes. A repeated delivery of the same result is ignored without side effects. *Acceptance:* a forged, expired or replayed webhook changes nothing.
- **FR-VER-04 (Must)** If the identity hash already belongs to another account, the verification is rejected with a clear message. *Acceptance:* the same person cannot hold two accounts, even with different emails.
- **FR-VER-05 (Must)** If the verified age is under 13, the account is kept and marked “not eligible”. The user sees a message that they cannot use the app yet and can do nothing else. When they reach 13, the same account becomes usable with no extra step.
- **FR-VER-06 (Must)** A rejected verification can be retried, with a configurable limit on attempts per 24 hours (default: 1 attempt every 24 hours, changeable without a code change).
- **FR-VER-07 (Must)** The platform never stores ID document images.
- **FR-VER-08 (Must)** If the platform is down when the Verification Service sends a result, the service retries with increasing delays for up to 72 hours. Each attempt is signed again with a fresh timestamp, so FR-VER-03 still applies. The platform also asks the Verification Service for the status of any verification that stays pending, so a result is never lost. *Acceptance:* a webhook sent while the platform is down is applied exactly once after it returns, and no verification stays pending forever.

### 4.3 Profile (PRO)

- **FR-PRO-01 (Must)** A user chooses a display name and a photo, and can change them later. The photo must be JPG or PNG and at most 5 MB.
- **FR-PRO-02 (Must)** Age (computed), gender and country come only from verification, cannot be edited, and are shown to other users.
- **FR-PRO-03 (Must)** Users store no language information on their profile. Languages belong to sessions.
- **FR-PRO-04 (Should)** A user can delete their account. The identity hash remains to prevent duplicate accounts, and all other personal data is removed.

### 4.4 Sessions (SES)

- **FR-SES-01 (Must)** A user can create a session by choosing the number of seats, the language pair (two languages), the channel (text, voice or video) and the gender mode. The creator enters the session immediately, and sessions are never scheduled. *Acceptance:* seats above the creator’s plan maximum are rejected.
- **FR-SES-02 (Must)** The session takes its duration limit, age tier and gender rule from the creator.
- **FR-SES-03 (Must)** A user can search sessions by choosing two languages and optionally a channel (text, voice or video) and a gender filter (Mixed only or Same gender only). The age tier, blocks and eligibility are applied automatically. Sessions the user cannot join do not appear. Any language can be chosen when creating a session, and the languages offered in search are those that have active sessions at that moment.
- **FR-SES-04 (Must)** A user can join a matching session with a free seat, with no approval. A join is rejected if any of these is true: the user is not verified or not eligible, the tier differs from the creator’s, the gender mode excludes the user, a block exists with the creator, the user was kicked from that session, no seat is free, the session has ended, or the user is already in a session.
- **FR-SES-05 (Must) Last seat.** When several users try to take the last free seat at the same moment, exactly one succeeds and the others get a clear “session full” response. The number of members can never exceed the number of seats. A repeated join request from the same user must not take a second seat. *Acceptance:* with one free seat and 20 simultaneous join requests from 20 users, exactly one succeeds and the session never shows more members than seats.
- **FR-SES-06 (Must) One session at a time.** Creating or joining a session while already in one is rejected, on any device. The check and the recording of the new participation must be one atomic step. *Acceptance:* the same user sending a create and a join at the same instant from two devices ends in exactly one active session.
- **FR-SES-07 (Must) Device takeover.** If a user who is in a session connects from another device, the new device takes over the session and the old device is disconnected.
- **FR-SES-08 (Must) Crash recovery & ghost joins.** If a user’s connection is lost, they are released from the session automatically via disconnect detection (and if a user reserves a seat on join without actually connecting to the live room within 40 seconds, configurable, the seat is released) so they are not locked out. If the creator is released, the session ends.
- **FR-SES-09 (Must)** Inside a session, members can communicate by text, voice and video. Content is relayed in real time and never stored (BR-11).
- **FR-SES-10 (Must)** Deadlines follow BR-10 and are enforced by the server clock within 2 seconds. A member who reaches their own deadline is removed while the session continues for others. *Acceptance:* a Free member who joins a Platinum session with 2 minutes left is removed after 2 minutes. With 20 minutes left, they are removed after 10.
- **FR-SES-11 (Must)** A member can leave at any time. When the creator leaves, the session ends for everyone.
- **FR-SES-12 (Must)** When a session ends, the session and its participant records (`sessions`, `session_participants`) are marked ended immediately (freeing seats and recording each participant’s `user_practice_log` entry) and are purged automatically by a scheduled cleanup cron job. Session content is never stored (see section 8).
- **FR-SES-13 (Must) Idle sessions.** The session clock starts when the first member joins and pauses whenever no member is present. If a session has no member (only the creator, or nobody) for 5 minutes, it is closed. The 5 minutes start again each time the session becomes empty, and the countdown is cancelled when a member joins. If the creator leaves, the session ends for everyone. *Acceptance:* a session with no member for 5 minutes closes. A session whose last member leaves keeps its remaining time and resumes when someone joins.
- **FR-SES-14 (Must) Kick member.** The session creator can kick any active member from the session. The kicked member is disconnected immediately, their seat is freed, and they cannot rejoin that active session (not a global block). If no other member remains, the session clock pauses and the 5-minute idle timer starts (BR-10, FR-SES-13). *Acceptance:* a kicked user who calls the join endpoint for the same active session is rejected.
- **FR-SES-15 (Must) Mute member.** In voice and video sessions, the session creator can server-mute and unmute any active member’s audio. While server-muted, the member cannot unmute themselves until the creator unmutes them (BR-12). *Acceptance:* a server-muted member’s unmute attempt is rejected by the server and their audio remains muted to other participants.

### 4.5 Blocking (BLK)

- **FR-BLK-01 (Must)** A user can block another user of the same age tier. A block is a two-way wall: neither user can find, see, join a session of, or reach the other, anywhere in the system.
- **FR-BLK-02 (Must)** The blocked user is never told they are blocked. To them, the blocker simply does not exist.
- **FR-BLK-03 (Must)** If one of the two is the creator of a session, that session is not visible to the other.
- **FR-BLK-04 (Must)** If both are only members, the blocker receives a warning before joining a session that contains the blocked user, and decides whether to enter.
- **FR-BLK-05 (Must)** A blocked user may join a session the blocker is already in. The blocker then receives an in-session alert with the option to leave, and the blocked user’s text is hidden from the blocker’s view.
- **FR-BLK-06 (Must)** A user can unblock.

### 4.6 Reports and suspension (REP)

- **FR-REP-01 (Must)** A user can report another user only during an active session, when both of them are in that session at that moment, and repeated reports from the same reporter count once. A report stores the reporter ID, the reported user ID, the report text and the date it was created. It does not store the session. Once a session ends, no report about it can be filed.
- **FR-REP-02 (Must)** Each valid report sends the reported user a warning notification. The notification never reveals who reported.
- **FR-REP-03 (Must)** When a user has valid reports from 5 different users, the account is suspended automatically and an admin is notified. A report counts for 6 months from its creation and then expires. The count is not reset when the threshold is reached or when an admin reverses a suspension. The threshold (5) and the expiry period (6 months) are settings that can be changed without a code change.
- **FR-REP-04 (Must)** An admin can confirm or reverse an automatic suspension. A suspended user is told why and can appeal.

### 4.7 Plans (PLN)

- **FR-PLN-01 (Must)** Every user has a plan (default Free). Limits come from a plans table.
- **FR-PLN-02 (Must)** An admin can assign a plan to a user, and the change is recorded in an audit log.
- **FR-PLN-03 (Must)** Changing a plan limit needs no code change, and adding a new plan needs no redesign.
- **FR-PLN-04 (Should)** Plan assignment can later be driven by a payment provider through webhooks. No payment data, such as card numbers, is ever stored by the platform.

### 4.8 Notifications (NOT)

- **FR-NOT-01 (Must)** The platform notifies users of report warnings, suspension, appeal results and verification results. Notifications are delivered in the app and by email (no push notifications).

### 4.9 Analytics (ANA)

- **FR-ANA-01 (Should)** A user can see their practice analytics derived from `user_practice_logs`, which stores each practice stay’s `start_at` and `end_at` timestamps for the user (with no `session_id`, partner IDs, language pair, or session content stored).

### 4.10 Admin (ADM)

- **FR-ADM-01 (Must)** An admin can list reports and suspensions, confirm or reverse suspensions, and assign plans.
- **FR-ADM-02 (Must)** Every admin action is written to an audit log.
- **FR-ADM-03 (Must)** Approving or rejecting identity verification happens in the mock Verification Service’s own admin screen and reaches the platform only through the webhook.

## 5. Non-functional requirements

### 5.1 Performance and capacity

- **NFR-PERF-01** Baseline target: 1,000 concurrent users (open connections), with about a third inside active sessions. This must be proven by a load test.
- **NFR-PERF-02** Stretch target: 10,000 concurrent users. The design must allow it without a rewrite. It is not tested in this version.
- **NFR-PERF-03** At baseline load, 95% of API calls respond in under 300 ms and session search in under 500 ms.
- **NFR-PERF-04** Text messages reach other members in under 500 ms.
- **NFR-PERF-05** Session and member deadlines are enforced within 2 seconds, using the server clock only.

### 5.2 Reliability

- **NFR-REL-01** 99% uptime target.
- **NFR-REL-02** A server restart must not leave users stuck in sessions that no longer exist.
- **NFR-REL-03** Daily database backups, with a tested restore.
- **NFR-REL-04** Live state (who is in which session, timers) must survive running more than one server instance.

### 5.3 Security

- **NFR-SEC-01** Passwords stored with a slow, salted hash. Access tokens expire in 15 minutes.
- **NFR-SEC-02** Authorization is checked on every request, for every resource.
- **NFR-SEC-03** Rate limits on login, registration, verification attempts, joining and reporting (for example 5 failed logins per minute per account and per IP).
- **NFR-SEC-04** All traffic over HTTPS. Secrets never appear in code or in the database.
- **NFR-SEC-05** Webhook requirements follow FR-VER-03.
- **NFR-SEC-06** Input is validated on the server. Uploaded photos are limited by type and size.

### 5.4 Privacy and data

- **NFR-PRIV-01** No session content is stored (BR-11).
- **NFR-PRIV-02** Session data (`sessions` and `session_participants`: ID, creator, creation/join times, participants, timers) exists only for active sessions; ended rows are marked ended immediately and purged automatically by a scheduled cleanup cron job. Session content is never stored. Reports keep their own metadata (FR-REP-01) and `user_practice_logs` retains only `start_at` and `end_at` per user.
- **NFR-PRIV-03** Reporters are never revealed to the reported user.
- **NFR-PRIV-04** ID documents never enter the platform’s database.

### 5.5 Compatibility and maintainability

- **NFR-MNT-01** One API serves the mobile apps (iOS and Android) and the web app.
- **NFR-MNT-02** The verification provider and the payment provider are replaceable modules behind a clear contract.
- **NFR-MNT-03** Every security requirement in section 6 has an automated test.
- **NFR-MNT-04** Structured logs and error tracking are in place, and admin actions are audited.

## 6. Security test checklist

Each item is a requirement and an automated test. The tests call the API directly, without the apps.

| ID | The system must guarantee that |
| --- | --- |
| SEC-01 | A teen can never see or reach an adult, and the reverse, by search, by direct ID, or by joining. |
| SEC-02 | A user without both verifications can reach no feature. |
| SEC-03 | Plan limits (seats, duration) cannot be bypassed by calling the API directly. |
| SEC-04 | A blocked user cannot find or reach the blocker, and the block is not revealed. |
| SEC-05 | A user cannot join a session whose gender mode, tier or seat count excludes them. |
| SEC-06 | Webhooks cannot be forged or replayed, and a webhook missed while the platform was down is recovered. |
| SEC-07 | One person cannot hold two accounts. |
| SEC-08 | A user cannot be in two sessions at once, including under simultaneous requests from two devices. |
| SEC-09 | The last seat goes to exactly one user under simultaneous requests. |
| SEC-10 | A user cannot read or send into a session they are not a member of. |
| SEC-11 | Reports can only be filed during an active session, and only between two users who are both in it at that moment. |
| SEC-12 | Unverified photos and names cannot be used to bypass reporting. Reports remain the main defense, and this is a known gap. |
| SEC-13 | Only the creator of an active session can mute, unmute or kick a member in that session. |

## 7. External interfaces

- **Verification Service (mock):** a separate small service with its own admin screen. It issues a verification request, and when an admin approves or rejects it, it sends a signed webhook with status, date of birth, gender, country and identity hash. If the platform does not answer, it retries with increasing delays, and it offers a status endpoint the platform can query. The platform talks to it through an adapter, so a real provider can replace it.
- **Email service:** sends verification OTPs and notification emails.
- **Payment provider (future):** a replaceable module with webhooks, designed for but not built.

## 8. Data stored and not stored

| Stored | Kept |
| --- | --- |
| Email, password hash, display name, photo | While the account exists |
| Date of birth, gender, country, identity hash | While the account exists (hash remains after deletion) |
| Plan, report records, block records, audit log | While needed |
| Active session data (`sessions`, `session_participants`) | While active; marked ended immediately and purged automatically by cron job |
| User practice log (`user_practice_logs`: `start_at`, `end_at`; no session/partner details) | While the account exists |

**Never stored:** text, voice or video of any session, and ID document images. Reports expire after 6 months.

## 9. Out of scope and future

Real ID verification, real payments, stored chat history, contacts for paid users, automated moderation, and session recording. Contacts, if added later, must obey the same tier and block rules.

## 10. Decisions and open items

1. Are sessions only started immediately, or can they be scheduled for later? Resolved: sessions are never scheduled (FR-SES-01, FR-SES-13).
2. Can the creator choose the channel (text only, voice, video), or do all sessions offer all three? Resolved: the creator picks one channel, voice and video include text, and the channel is also a search filter (FR-SES-01, FR-SES-03).
3. How are notifications delivered (in-app, push, email)? Resolved: in-app and email only; push notifications are excluded (FR-NOT-01).
4. Photo rules: allowed formats, size and moderation. Resolved: JPG and PNG, 5 MB at most (FR-PRO-01). No automated photo moderation in v1; user reports and admin review remain the defense (SEC-12).
5. The list of supported languages and who maintains it. Resolved: all languages are supported, and search offers the languages that have active sessions (FR-SES-03).
6. Admin roles: one type or several. Resolved: one admin role.
7. Report validity: do reports expire, and does the count of 5 reset after a reversed suspension? Resolved: reports expire after 6 months, the count is not reset, and both settings are configurable (FR-REP-03).
8. Media architecture for sessions above 4 people (decided in the technical stage). Resolved: all streaming decisions belong to the technical stage.
9. The exact join-confirmation timeout and the verification retry limit. Resolved: join-confirmation / disconnect recovery timeout is 40 seconds (FR-SES-08); verification retry limit is configurable without a code change, defaulting to 1 attempt per 24 hours (FR-VER-06).
10. What a user sees about a session before joining (creator’s age, gender, country, seats left). Resolved: confirmed, and the language pair and channel are shown too.
11. How long session records are kept (they are no longer needed to validate reports, which are filed during the session). Resolved: `sessions` and `session_participants` are marked ended when the session ends and purged automatically by a cleanup cron job, while `user_practice_logs` keeps only each stay’s `start_at` and `end_at` (FR-SES-12, FR-ANA-01, NFR-PRIV-02).
