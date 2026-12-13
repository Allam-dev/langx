# Entity Relationship Diagram & Data Architecture

> Derived from [SRS Language Exchange Platform.md](file:///home/allam/Projects/langx/SRS%20Language%20Exchange%20Platform.md), [workspace.dsl](file:///home/allam/Projects/langx/architecture/workspace.dsl), and [db.txt](file:///home/allam/Projects/langx/db.txt).
> Interactive DBML version: [schema.dbml](file:///home/allam/Projects/langx/architecture/schema.dbml) (paste into [dbdiagram.io](https://dbdiagram.io)).

---

## 1. PostgreSQL Entity Relationship Diagram

```mermaid
erDiagram
    users ||--o{ user_devices : "owns"
    users ||--o{ refresh_tokens : "has"
    user_devices ||--o{ refresh_tokens : "bound to"
    users ||--o{ identity_verifications : "submits"
    users ||--o{ subscriptions : "subscribes"
    plans ||--o{ plan_prices : "priced by"
    plan_prices ||--o{ subscriptions : "selected in"
    users ||--o{ sessions : "creates"
    sessions ||--o{ session_participants : "contains"
    users ||--o{ session_participants : "joins"
    users ||--o{ user_practice_logs : "records"
    users ||--o{ blocks : "blocker"
    users ||--o{ blocks : "blocked"
    users ||--o{ reports : "reporter"
    users ||--o{ reports : "reported"
    users ||--o{ suspensions : "suspended"
    users ||--o{ suspensions : "reviewed_by_admin"
    suspensions ||--o{ suspension_appeals : "appealed via"
    users ||--o{ suspension_appeals : "submits"
    users ||--o{ suspension_appeals : "reviewed_by_admin"
    users ||--o{ notifications : "receives"
    users ||--o{ audit_logs : "admin_actor"
    users ||--o{ system_settings : "updated_by_admin"

    users {
        bigint id PK
        varchar email UK "nullable after soft-delete"
        varchar password_hash "nullable after soft-delete"
        varchar name "set to 'Deleted Account' on deletion (FR-PRO-04)"
        date birthdate "verified DOB, immutable"
        enum gender "MALE | FEMALE"
        char_2 country "ISO-3166-1 alpha-2, verified"
        varchar photo_url "R2 UUIDv4 key/CDN path, EXIF-stripped"
        varchar identity_hash UK "preserved on account deletion (BR-04)"
        enum role "USER | ADMIN"
        boolean is_email_verified "default false"
        boolean is_id_verified "default false"
        boolean is_suspended "default false"
        boolean is_banned "default false"
        timestamptz deleted_at "nullable (FR-PRO-04)"
        timestamptz created_at
        timestamptz updated_at
    }

    user_devices {
        bigint id PK
        bigint user_id FK
        varchar device_identifier "client-generated UUID"
        enum platform "IOS | ANDROID | WEB"
        varchar device_name "user-editable label, non-null"
        timestamptz last_active_at
        timestamptz revoked_at "nullable"
        timestamptz created_at
        timestamptz updated_at
    }

    refresh_tokens {
        bigint id PK
        bigint user_id FK
        bigint device_id FK
        varchar hashed_token UK
        timestamptz expires_at
        boolean is_used "default false (rotation)"
        timestamptz revoked_at "nullable"
        timestamptz created_at
        timestamptz updated_at
    }

    identity_verifications {
        bigint id PK
        bigint user_id FK
        varchar provider "e.g. persona | mock"
        varchar external_inquiry_id UK
        enum status "PENDING | APPROVED | REJECTED | DUPLICATE_HASH | UNDERAGE"
        varchar webhook_idempotency_key UK "nullable"
        int attempt_number
        timestamptz submitted_at
        timestamptz resolved_at "nullable"
        timestamptz created_at
        timestamptz updated_at
    }

    plans {
        bigint id PK
        varchar code UK "FREE | PREMIUM | PLATINUM"
        varchar name
        int max_seats "capped at 10 (BR-07)"
        int timeout_minutes "10 | 20 | 45"
        boolean is_active "default true"
        timestamptz created_at
        timestamptz updated_at
    }

    plan_prices {
        bigint id PK
        bigint plan_id FK
        enum interval "MONTHLY | ANNUAL"
        int amount_cents "0 for Free"
        char_3 currency "USD"
        boolean is_active "default true"
        timestamptz created_at
        timestamptz updated_at
    }

    subscriptions {
        bigint id PK
        bigint user_id FK
        bigint plan_price_id FK
        enum status "ACTIVE | EXPIRED | CANCELED"
        timestamptz start_at
        timestamptz end_at "required; Free plan has no subscription row"
        timestamptz created_at
        timestamptz updated_at
    }

    sessions {
        bigint id PK
        bigint creator_id FK "creator stays separate from participants"
        varchar livekit_room_name UK
        enum channel "TEXT | VOICE | VIDEO"
        varchar provide_language_code "BCP-47 / ISO-639"
        varchar seeking_language_code "BCP-47 / ISO-639"
        enum gender_prefer "ALL | SAME"
        enum age_tier "TEEN | ADULT (snapshot)"
        enum creator_gender "MALE | FEMALE (snapshot)"
        char_2 creator_country "snapshot for card display"
        smallint creator_age "snapshot for card display"
        smallint max_seats "snapshot from creator plan <= 10"
        smallint available_seats "decremented/incremented atomically"
        int remaining_ms "FSM remaining active duration"
        timestamptz resumed_at "nullable; set when IDLE -> ACTIVE"
        timestamptz next_deadline_at "FSM idle or active deadline"
        enum state "IDLE | ACTIVE | ENDED"
        timestamptz ended_at "nullable; purged by cron"
        timestamptz created_at
        timestamptz updated_at
    }

    session_participants {
        bigint id PK
        bigint session_id FK
        bigint user_id FK "non-creator member"
        enum status "ACTIVE | LEFT | KICKED | TIMED_OUT"
        boolean is_muted "default false (FR-SES-15)"
        boolean is_kicked "default false (FR-SES-14)"
        timestamptz joined_at "seat reserved in DB"
        timestamptz joined_livekit_at "nullable; set by LiveKit webhook"
        timestamptz left_at "nullable"
        timestamptz deadline_at "snapshot: joined_at + member plan duration"
        timestamptz created_at
        timestamptz updated_at
    }

    user_practice_logs {
        bigint id PK
        bigint user_id FK
        timestamptz start_at "no session/partner/language stored"
        timestamptz end_at
        timestamptz created_at
        timestamptz updated_at
    }

    blocks {
        bigint id PK
        bigint blocker_id FK
        bigint blocked_id FK
        timestamptz created_at
        timestamptz updated_at
    }

    reports {
        bigint id PK
        bigint reporter_id FK
        bigint reported_id FK
        text description "no session_id stored (FR-REP-01)"
        timestamptz expires_at "created_at + configurable 6m"
        timestamptz created_at
        timestamptz updated_at
    }

    suspensions {
        bigint id PK
        bigint user_id FK
        enum trigger_type "AUTO_REPORTS | MANUAL_ADMIN"
        text reason
        enum status "PENDING_REVIEW | CONFIRMED | REVERSED"
        bigint reviewed_by_admin_id FK "nullable"
        timestamptz resolved_at "nullable"
        timestamptz created_at
        timestamptz updated_at
    }

    suspension_appeals {
        bigint id PK
        bigint suspension_id FK
        bigint user_id FK
        text message
        enum status "PENDING | APPROVED | REJECTED"
        bigint reviewed_by_admin_id FK "nullable"
        text admin_note "nullable"
        timestamptz resolved_at "nullable"
        timestamptz created_at
        timestamptz updated_at
    }

    notifications {
        bigint id PK
        bigint target_user_id FK
        enum type "REPORT_WARNING | SUSPENSION | APPEAL_RESULT | VERIFICATION_RESULT"
        varchar title
        text body
        boolean is_read "default false"
        timestamptz created_at
        timestamptz updated_at
    }

    audit_logs {
        bigint id PK
        bigint admin_id FK
        varchar action "e.g. CONFIRM_SUSPENSION | ASSIGN_PLAN | UPDATE_SETTING"
        varchar target_type "e.g. USER | SUSPENSION | SYSTEM_SETTING"
        bigint target_id "nullable"
        jsonb metadata_json
        timestamptz created_at
        timestamptz updated_at
    }

    system_settings {
        varchar key PK "e.g. report_threshold, report_expiry_months"
        varchar value
        text description
        bigint updated_by_admin_id FK "nullable"
        timestamptz created_at
        timestamptz updated_at
    }
```

---

## 2. Session Snapshotting & Avoiding Heavy Joins

To keep session search under **500 ms** at 1,000–10,000 concurrent users (NFR-PERF-01..03) and prevent mid-session rule drift if a creator's plan expires or changes mid-call:

1. **Write-Time Snapshotting on `sessions`:**
   - When `POST /sessions` runs, the API reads the creator's verified `users` row and active `subscriptions -> plan_prices -> plans` **once** and snapshots `age_tier`, `creator_gender`, `creator_country`, `creator_age`, `max_seats` (capped at `MIN(plan.max_seats, 10)`), and `remaining_ms` (`plan.timeout_minutes * 60000`) directly onto `sessions`.
   - `GET /sessions` filters strictly on `sessions` (no joins to `users`, `subscriptions`, `plan_prices`, or `plans`) plus a `NOT EXISTS` anti-join against `blocks`.
2. **Deadline-Driven Session FSM (`IDLE`, `ACTIVE`, `ENDED`):**
   - `IDLE` (creator only): `resumed_at = NULL`, `next_deadline_at = NOW() + 5 minutes`.
   - `IDLE → ACTIVE` (first member joins): `resumed_at = NOW()`, `next_deadline_at = NOW() + remaining_ms`.
   - `ACTIVE → IDLE` (last member leaves/kicked/timed out): `remaining_ms -= (NOW() - resumed_at)`, `resumed_at = NULL`, `next_deadline_at = NOW() + 5 minutes`.
   - `ENDED`: marked immediately when creator leaves, `remaining_ms <= 0`, or 5m idle timer fires; purged by scheduled BullMQ cron job (FR-SES-12).
3. **Ghost-Participant Protection (FR-SES-08):**
   - `POST /sessions/{id}/join` reserves the seat (`joined_at = NOW()`, `joined_livekit_at = NULL`), decrements `available_seats`, issues a LiveKit token, and schedules a **40-second BullMQ delayed job**.
   - When LiveKit sends the `participant_joined` webhook, `joined_livekit_at` is set to `NOW()` and the ghost-join job is cancelled.
   - If the user never connects to LiveKit, the BullMQ job releases the seat automatically.

---

## 3. Critical PostgreSQL Indexes & Concurrency Constraints

| Table | Index / Constraint | Purpose & SRS Mapping |
| --- | --- | --- |
| `sessions` | `CREATE UNIQUE INDEX uq_sessions_active_creator ON sessions (creator_id) WHERE state != 'ENDED';` | Prevents a user from creating two active sessions simultaneously (BR-05, SEC-08). |
| `session_participants` | `CREATE UNIQUE INDEX uq_participants_active_user ON session_participants (user_id) WHERE status = 'ACTIVE';` | Prevents a user from joining two active sessions simultaneously (BR-05, SEC-08). |
| `session_participants` | `CREATE UNIQUE INDEX uq_participants_session_user ON session_participants (session_id, user_id);` | Prevents duplicate joins and retains `is_kicked = true` to block rejoins for the same active session (FR-SES-05, FR-SES-14). |
| `sessions` | `CREATE INDEX idx_sessions_search ON sessions (age_tier, provide_language_code, seeking_language_code, channel, gender_prefer, creator_gender) WHERE state != 'ENDED' AND available_seats > 0;` | Single-table partial index covering all hot session search filters (FR-SES-03, NFR-PERF-03). |
| `sessions` | `CREATE INDEX idx_sessions_ended_cleanup ON sessions (ended_at) WHERE state = 'ENDED';` | Fast batch purge of ended sessions by BullMQ cron (FR-SES-12). |
| `blocks` | `UNIQUE (blocker_id, blocked_id)` + `INDEX (blocked_id, blocker_id)` + `CHECK (blocker_id != blocked_id)` | Fast bidirectional `NOT EXISTS` checks during search & join (FR-BLK-01..03, SEC-04). |
| `reports` | `INDEX (reported_id, expires_at)` + `UNIQUE (reporter_id, reported_id)` (for active non-expired window or deduplicated per pair) | Deduplicates reports per reporter and counts unique reporters within the 6-month window (FR-REP-01, FR-REP-03). |
| `users` | `UNIQUE (identity_hash)` (partial `WHERE identity_hash IS NOT NULL`) | Enforces one person, one account even after account deletion (BR-04, FR-PRO-04, SEC-07). |
| `subscriptions` | `CREATE UNIQUE INDEX uq_subscriptions_active_user ON subscriptions (user_id) WHERE status = 'ACTIVE';` | Guarantees each user has at most one active subscription at a time (FR-PLN-01). |

> **Atomic Cross-Table Concurrency Rule (SEC-08 & SEC-09):**
> Because `creator_id` is stored on `sessions` separately from `session_participants`, both `POST /sessions` and `POST /sessions/{id}/join` **must** execute inside a single PostgreSQL transaction that:
> 1. Locks the caller's user row first: `SELECT id FROM users WHERE id = $1 FOR UPDATE;` (serializes simultaneous create/join requests from two devices for the same user).
> 2. Checks that the user has no active row in `sessions` (`state != 'ENDED'`) AND no active row in `session_participants` (`status = 'ACTIVE'`).
> 3. For `join`, locks the target session row (`SELECT * FROM sessions WHERE id = $1 FOR UPDATE`), verifies `available_seats > 0`, eligibility, blocks, and `is_kicked = false`, decrements `available_seats`, and inserts into `session_participants`.

---

## 4. Redis & BullMQ Ephemeral Data Model

### Redis Keys (Non-Queue State)

| Key Pattern | Value / Structure | TTL | Purpose |
| --- | --- | --- | --- |
| `otp:email:{userId}` | Hash: `{ hash, attempts }` (SHA-256/HMAC of 6-digit OTP; max 5 attempts) | `600s` (10 min) | Email verification OTP; deleted immediately on success or on 5th failed attempt (FR-AUTH-02). |
| `otp:email:cooldown:{userId}` | `"1"` | `60s` | Prevents OTP resend spam (FR-AUTH-02). |
| `ratelimit:{scope}:{key}` | Integer counter (sliding/fixed window) | Per-policy (e.g., `60s`) | Rate limits on login (5/min/IP+account), register, verification, join, report (NFR-SEC-03). |

### BullMQ Queues & Jobs

| Queue | Job Name | Trigger / Delay | Action |
| --- | --- | --- | --- |
| `session-deadlines` | `session-deadline` | Delayed to `sessions.next_deadline_at` (jobId: `sess-dl:{sessionId}`, replaced on every FSM transition) | Closes `IDLE` room after 5m or `ACTIVE` room when `remaining_ms` hits 0; calls LiveKit `deleteRoom`, marks `ENDED`, writes `user_practice_logs`. |
| `session-deadlines` | `participant-deadline` | Delayed to `session_participants.deadline_at` (jobId: `part-dl:{sessionId}:{userId}`) | Evicts member via LiveKit `removeParticipant`, frees seat, writes `user_practice_logs`, transitions session to `IDLE` if last member. |
| `session-deadlines` | `ghost-join-timeout` | Delayed `40s` (configurable) on `POST /sessions/{id}/join` (cancelled on LiveKit `participant_joined` webhook) | If `joined_livekit_at IS NULL`, marks participant `TIMED_OUT` and restores `available_seats`. |
| `emails` | `send-email` | Immediate with exponential backoff retry | Dispatches OTPs, report warnings, suspension notices, appeal outcomes, and verification results via **Brevo**. |
| `maintenance` | `purge-ended-sessions` | Repeatable cron (e.g., every 15m) | Hard-deletes `sessions` & `session_participants` where `state = 'ENDED'`. |
| `maintenance` | `poll-pending-verifications` | Repeatable cron (e.g., every 5m) | Polls Persona API for `identity_verifications` stuck in `PENDING` (FR-VER-08). |
| `maintenance` | `expire-reports` | Repeatable cron (daily) | Cleans up or archives expired reports past `expires_at` (FR-REP-03). |
