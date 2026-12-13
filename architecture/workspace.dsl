workspace "Language Exchange Platform" "C4 architecture model derived from SRS Language Exchange Platform v1.0" {

    !identifiers hierarchical

    model {
        # ------------------------------------------------------------------
        # People (Actors)
        # ------------------------------------------------------------------
        learner = person "Language Learner" "Guest (register/login) or verified user (13+ Teen/Adult) who creates or joins live sessions, moderates their own sessions, blocks/reports peers, and views practice analytics." "Person"
        admin = person "Admin" "Platform moderator who reviews reports and suspensions, confirms or reverses bans, assigns user plans, and reviews audit logs." "Person,Admin"

        # ------------------------------------------------------------------
        # External Software Systems
        # ------------------------------------------------------------------
        persona = softwareSystem "Persona" "External ID verification provider. Captures ID/selfie directly from learners and delivers verified DOB, gender, country, and unique identity_hash via signed webhooks." "External"
        brevo = softwareSystem "Brevo" "External transactional email provider delivering 10-minute email verification OTPs and notification emails (warnings, suspensions, appeals, verification results)." "External"
        livekit = softwareSystem "LiveKit Cloud" "Managed WebRTC SFU & Data Channel service in production (run via Docker locally for dev/testing). Handles real-time audio, video, text chat, server-enforced mute/kick, in-session block alerts, and room/participant webhooks with zero media storage (BR-11)." "External,Realtime"
        paymentGateway = softwareSystem "Payment Gateway" "Future replaceable external payment provider driving automated plan upgrades via webhooks (out of scope for v1; FR-PLN-04)." "External,Future"

        # ------------------------------------------------------------------
        # Primary Software System
        # ------------------------------------------------------------------
        platform = softwareSystem "Language Exchange Platform" "Live language-exchange platform enforcing Teen/Adult tier isolation, server authority, real-time text/voice/video sessions (up to 10 seats), blocking, reporting, and moderation." {

            mobileApp = container "Mobile App" "Cross-platform learner app for registration, OTP & Persona verification, session search/rooms, LiveKit streaming, blocking/reporting, and practice analytics." "Flutter (iOS & Android)" "Client"
            webApp = container "Web App" "Browser-based learner app for registration, OTP & Persona verification, session search/rooms, LiveKit streaming, blocking/reporting, and practice analytics." "React SPA" "Client"
            adminPortal = container "Admin Web Portal" "Isolated admin web interface for reviewing reports, confirming/reversing suspensions, assigning plans, and inspecting audit logs." "React SPA" "Client,AdminUI"

            backendApi = container "Backend API" "Shared stateless REST API enforcing all business rules, Teen/Adult isolation, transactional session concurrency, creator moderation, blocks, reports, and webhook verification." "Node.js / NestJS" {

                authModule = component "Auth & Access Module" "Handles registration, Redis-backed 6-digit email OTP verification (10m TTL, max 5 attempts, 60s resend cooldown), 15m JWT + rotated refresh tokens, multi-device tracking, age/verification guards, and Redis rate limiting (FR-AUTH-01..04, BR-01..03)." "NestJS Module"
                verificationModule = component "Verification Adapter & Webhook Module" "Replaceable Persona adapter; initiates inquiries, enforces retry limits, validates HMAC webhooks (<=5m timestamp, idempotency), and enforces unique identity_hash (FR-VER-01..08)." "NestJS Module"
                profileModule = component "Profile & Media Module" "Manages display names, validates JPG/PNG photos (<=5 MB), strips EXIF metadata, uploads under unguessable UUID keys to R2 (deleting old objects on change/deletion), and handles account deletion preserving identity_hash (FR-PRO-01..04)." "NestJS Module"
                sessionModule = component "Session & Matchmaking Module" "Creates/searches active sessions using write-time snapshots (age_tier, creator_gender, creator_country, channel, plan limits), executes transactional PostgreSQL locks, issues LiveKit tokens, handles LiveKit webhooks (participant_joined/left, room_finished), schedules BullMQ deadline & ghost-join jobs, writes user_practice_logs, and enforces creator mute/kick (FR-SES-01..15, SEC-13)." "NestJS Module"
                blockingModule = component "Blocking Module" "Enforces two-way block visibility walls, pre-join member warnings, unblocking, and real-time in-session block alerts via LiveKit Data Channels (FR-BLK-01..06)." "NestJS Module"
                reportingModule = component "Reporting & Moderation Module" "Validates active-session co-membership (SEC-11), deduplicates reports per reporter, triggers anonymous warnings, auto-suspends at 5 unique reports (6m expiry), and accepts appeals (FR-REP-01..04)." "NestJS Module"
                plansModule = component "Plans & Billing Adapter Module" "Manages data-driven plans, plan prices, and user subscriptions, and provides a replaceable webhook adapter for future Payment Gateway events (FR-PLN-01..04, NFR-MNT-02)." "NestJS Module"
                adminModule = component "Admin & Audit Module" "Lists reports and suspensions, confirms/reverses automatic suspensions (ban/unban), assigns plans, updates system settings, and writes immutable audit logs (FR-ADM-01..02)." "NestJS Module"
                notificationModule = component "Notification Module" "Persists in-app notifications in PostgreSQL and enqueues email jobs into Redis (BullMQ) for Brevo delivery (FR-NOT-01)." "NestJS Module"
                analyticsModule = component "Analytics Module" "Queries user_practice_logs (start_at, end_at) per user with zero session/partner details stored (FR-ANA-01)." "NestJS Module"
            }

            worker = container "Background Worker" "BullMQ worker & scheduler consuming delayed/repeatable jobs from Redis: 2s session & member deadline enforcement, 5m idle room closure, 40s ghost-join seat release, Brevo email dispatch, ended-session purge cron, pending Persona polling, and 6m report expiry." "Node.js / NestJS (BullMQ Workers & Cron)" "Worker"

            redis = container "Redis" "In-memory data store holding hashed 10m email verification OTPs (with attempt counts & 60s cooldowns), auth rate-limit counters, and BullMQ job queues." "Redis" "Cache"
            database = container "Database" "Stores users, user_devices, refresh_tokens, identity_verifications, plans/prices/subscriptions, active sessions & session_participants (marked ended & cron-purged), user_practice_logs, blocks, reports, suspensions/appeals, in-app notifications, audit_logs, and system_settings." "PostgreSQL" "Database"
            objectStorage = container "Object Storage" "Stores EXIF-stripped JPG/PNG profile photos (<= 5 MB) under unguessable UUIDv4 keys served via public R2 CDN (FR-PRO-01)." "Cloudflare R2" "Storage"
        }

        # ------------------------------------------------------------------
        # Relationships: People <-> Systems & Containers
        # ------------------------------------------------------------------
        learner -> platform.mobileApp "Registers, verifies, searches/joins sessions, streams, moderates own sessions, blocks, and reports peers using" "Flutter UI"
        learner -> platform.webApp "Registers, verifies, searches/joins sessions, streams, moderates own sessions, blocks, and reports peers using" "HTTPS / Browser"
        learner -> persona "Submits government ID and selfie directly (ID images never touch platform; FR-VER-07)" "HTTPS / Persona Flow"
        admin -> platform.adminPortal "Reviews reports, confirms/reverses suspensions, assigns plans, and inspects audit logs using" "HTTPS / Browser"

        brevo -> learner "Delivers 10m email verification OTPs and warning/suspension/appeal/verification emails to" "SMTP / Email"

        # ------------------------------------------------------------------
        # Relationships: Client Apps <-> Backend & LiveKit
        # ------------------------------------------------------------------
        platform.mobileApp -> platform.backendApi "Calls REST API for auth, sessions, creator mute/kick, blocks, reports, profile, notifications, and analytics" "HTTPS / JSON"
        platform.webApp -> platform.backendApi "Calls REST API for auth, sessions, creator mute/kick, blocks, reports, profile, notifications, and analytics" "HTTPS / JSON"
        platform.adminPortal -> platform.backendApi "Calls admin REST API for reports, suspensions, plan assignments, settings, and audit logs" "HTTPS / JSON"

        platform.mobileApp -> livekit "Streams real-time voice, video, and Data Channel text chat using" "WebRTC / WSS"
        platform.webApp -> livekit "Streams real-time voice, video, and Data Channel text chat using" "WebRTC / WSS"

        platform.mobileApp -> platform.objectStorage "Fetches profile photos via unguessable UUID CDN URLs" "HTTPS"
        platform.webApp -> platform.objectStorage "Fetches profile photos via unguessable UUID CDN URLs" "HTTPS"

        livekit -> platform.mobileApp "Delivers real-time media, text chat, block alerts, server-mute state, and kick/deadline disconnects to" "WebRTC / WSS"
        livekit -> platform.webApp "Delivers real-time media, text chat, block alerts, server-mute state, and kick/deadline disconnects to" "WebRTC / WSS"

        # ------------------------------------------------------------------
        # Relationships: External Webhooks -> Backend API Components
        # ------------------------------------------------------------------
        persona -> platform.backendApi.verificationModule "Sends HMAC-signed verification result webhooks (<=5m timestamp, retried up to 72h; FR-VER-02/03/08)" "HTTPS Webhook"
        livekit -> platform.backendApi.sessionModule "Sends signed room/participant webhooks (participant_joined, participant_left, room_finished; FR-SES-08)" "HTTPS Webhook"
        paymentGateway -> platform.backendApi.plansModule "Sends future subscription lifecycle webhooks (FR-PLN-04)" "HTTPS Webhook"

        # ------------------------------------------------------------------
        # Relationships: Backend API Components -> Internal & External Targets
        # ------------------------------------------------------------------
        platform.backendApi.authModule -> platform.database "Reads/writes user accounts, password hashes, user_devices, and rotated refresh_tokens" "SQL"
        platform.backendApi.authModule -> platform.redis "Stores/validates hashed 10m email OTPs, resend cooldowns, and auth rate limits" "Redis Protocol"
        platform.backendApi.authModule -> platform.backendApi.notificationModule "Triggers OTP email dispatch" "In-process"

        platform.backendApi.verificationModule -> persona "Initiates inquiries via replaceable adapter (FR-VER-01..08)" "HTTPS"
        platform.backendApi.verificationModule -> platform.database "Stores verified DOB, gender, country, unique identity_hash (BR-04), retry attempts, and webhook idempotency keys" "SQL"
        platform.backendApi.verificationModule -> platform.backendApi.notificationModule "Dispatches verification outcome notifications" "In-process"

        platform.backendApi.profileModule -> platform.database "Updates display name/photo key and deletes account data keeping identity_hash (FR-PRO-04)" "SQL"
        platform.backendApi.profileModule -> platform.objectStorage "Uploads EXIF-stripped UUIDv4 photos and deletes old/deleted-account photos (<=5 MB)" "S3 API"

        platform.backendApi.sessionModule -> platform.database "Executes transactional locks on users/sessions/session_participants, tracks kicked/mute/joined_livekit_at state, and records user_practice_logs" "SQL"
        platform.backendApi.sessionModule -> platform.redis "Schedules/cancels BullMQ delayed deadline jobs (session FSM, member deadline, ghost-join timeout)" "Redis / BullMQ"
        platform.backendApi.sessionModule -> livekit "Creates/closes rooms, issues participant tokens, server-mutes/unmutes audio, and evicts kicked members" "LiveKit Server API"
        platform.backendApi.sessionModule -> platform.backendApi.blockingModule "Checks creator/member blocks during search and join" "In-process"

        platform.backendApi.blockingModule -> platform.database "Persists and removes two-way block records (FR-BLK-01/06)" "SQL"
        platform.backendApi.blockingModule -> livekit "Sends in-session block alerts & text-hiding updates via Data Channel (FR-BLK-05)" "LiveKit Server API"

        platform.backendApi.reportingModule -> platform.database "Validates co-membership (SEC-11), persists reports (6m expiry), sets auto-suspension at 5 unique reports, and stores appeals" "SQL"
        platform.backendApi.reportingModule -> platform.backendApi.notificationModule "Triggers anonymous report warnings and admin suspension alerts (FR-REP-02/03)" "In-process"

        platform.backendApi.plansModule -> platform.database "Reads/updates plans, plan_prices, and user subscriptions" "SQL"
        platform.backendApi.plansModule -> paymentGateway "Integrates future billing adapter and subscription webhooks (FR-PLN-04, NFR-MNT-02)" "HTTPS & Webhooks"

        platform.backendApi.adminModule -> platform.database "Lists reports/suspensions, confirms/reverses suspensions, assigns plans, updates system_settings, and appends audit_logs (FR-ADM-01/02)" "SQL"
        platform.backendApi.adminModule -> platform.backendApi.notificationModule "Triggers suspension and appeal outcome notifications" "In-process"

        platform.backendApi.notificationModule -> platform.database "Persists in-app notifications for learners and admins (FR-NOT-01)" "SQL"
        platform.backendApi.notificationModule -> platform.redis "Enqueues async email jobs in BullMQ" "Redis / BullMQ"

        platform.backendApi.analyticsModule -> platform.database "Queries user_practice_logs (start_at, end_at) per learner (FR-ANA-01)" "SQL"

        # ------------------------------------------------------------------
        # Relationships: Background Worker
        # ------------------------------------------------------------------
        platform.worker -> platform.redis "Consumes BullMQ delayed deadline jobs, ghost-join timeouts, email jobs, and cron triggers" "Redis / BullMQ"
        platform.worker -> platform.database "Enforces 2s deadlines, 5m idle timers, and 40s ghost-join releases, writes user_practice_logs, purges ended sessions via cron, and expires 6m reports" "SQL"
        platform.worker -> livekit "Evicts expired members and closes ended or idle LiveKit rooms" "LiveKit Server API"
        platform.worker -> persona "Polls pending verification statuses via cron so missed webhooks are recovered (FR-VER-08)" "HTTPS"
        platform.worker -> brevo "Sends verification OTPs and notification emails" "HTTPS API / SMTP"
    }

    views {
        # ------------------------------------------------------------------
        # Level 1: System Context
        # ------------------------------------------------------------------
        systemContext platform "SystemContext" "Level 1: System Context for Language Exchange Platform, actors, and external systems (Persona, Brevo, LiveKit Cloud)." {
            include *
            exclude "persona -> platform"
            exclude "livekit -> platform"
            exclude "paymentGateway -> platform"
            autoLayout tb
        }

        # ------------------------------------------------------------------
        # Level 2: Containers
        # ------------------------------------------------------------------
        container platform "Containers" "Level 2: Containers inside Language Exchange Platform (Flutter, React, NestJS API & BullMQ Worker, Redis, PostgreSQL, Cloudflare R2) + LiveKit Cloud & Brevo." {
            include *
            exclude "livekit -> platform.mobileApp"
            exclude "livekit -> platform.webApp"
            exclude "livekit -> platform.backendApi"
            exclude "persona -> platform.backendApi"
            exclude "paymentGateway -> platform.backendApi"
            autoLayout tb
        }

        # ------------------------------------------------------------------
        # Level 3: Backend API Components
        # ------------------------------------------------------------------
        component platform.backendApi "BackendApiComponents" "Level 3: Modular NestJS components inside Backend API." {
            include *
            exclude "persona -> platform.backendApi.verificationModule"
            exclude "livekit -> platform.backendApi.sessionModule"
            exclude "paymentGateway -> platform.backendApi.plansModule"
            autoLayout lr
        }

        # ------------------------------------------------------------------
        # Dynamic View 1: Peer Blocking Flow (FR-BLK-01..06, SEC-04)
        # ------------------------------------------------------------------
        dynamic platform "BlockLearnerFlow" "How peer blocking is mediated through the platform from Mobile or Web without notifying the blocked learner (FR-BLK-01..06)." {
            learner -> platform.mobileApp "Clicks 'Block user' (Mobile)"
            learner -> platform.webApp "Clicks 'Block user' (Web)"
            platform.mobileApp -> platform.backendApi "POST /blocks/{targetUserId}"
            platform.webApp -> platform.backendApi "POST /blocks/{targetUserId}"
            platform.backendApi -> platform.database "Stores two-way block record (never notifies target; FR-BLK-02)"
            platform.backendApi -> livekit "Sends in-session block alert via LiveKit Data Channel (FR-BLK-05)"
            livekit -> platform.mobileApp "Hides blocked user's text & shows alert/leave prompt (Mobile)"
            livekit -> platform.webApp "Hides blocked user's text & shows alert/leave prompt (Web)"
            autoLayout lr
        }

        # ------------------------------------------------------------------
        # Dynamic View 2: Peer Reporting & Auto-Suspension (FR-REP-01..04)
        # ------------------------------------------------------------------
        dynamic platform "ReportAndSuspensionFlow" "How active-session reporting from Mobile or Web, anonymous in-app + Brevo email warning, 5-report auto-suspension, and admin review work (FR-REP-01..04)." {
            learner -> platform.mobileApp "Submits report during active session (Mobile)"
            learner -> platform.webApp "Submits report during active session (Web)"
            platform.mobileApp -> platform.backendApi "POST /reports (reporter, target, reason)"
            platform.webApp -> platform.backendApi "POST /reports (reporter, target, reason)"
            platform.backendApi -> platform.database "Validates co-membership (SEC-11), saves report, checks 5-report threshold, & writes in-app notification"
            platform.backendApi -> platform.redis "Enqueues anonymous warning / suspension email job in BullMQ"
            platform.worker -> platform.redis "Consumes email job from BullMQ"
            platform.worker -> brevo "Sends anonymous warning / suspension email via Brevo"
            brevo -> learner "Delivers anonymous warning email to reported learner (reporter hidden; NFR-PRIV-03)"
            admin -> platform.adminPortal "Reviews report list & auto-suspension queue"
            platform.adminPortal -> platform.backendApi "Confirms or reverses suspension & writes audit log (FR-ADM-01/02)"
            autoLayout lr
        }

        # ------------------------------------------------------------------
        # Dynamic View 3: Session Join, LiveKit Streaming & BullMQ Deadlines
        # ------------------------------------------------------------------
        dynamic platform "SessionJoinAndDeadlineFlow" "Transactional session join, LiveKit token & webhook confirmation, BullMQ ghost-join & 2s deadline enforcement, and cron cleanup (FR-SES-04..15)." {
            learner -> platform.mobileApp "Selects matching active session (Mobile)"
            learner -> platform.webApp "Selects matching active session (Web)"
            platform.mobileApp -> platform.backendApi "POST /sessions/{id}/join"
            platform.webApp -> platform.backendApi "POST /sessions/{id}/join"
            platform.backendApi -> platform.database "Locks user & session transactionally, checks kicked set, reserves seat (FR-SES-05/06/14)"
            platform.backendApi -> platform.redis "Schedules BullMQ ghost-join timeout (40s) & session/member deadline jobs"
            platform.backendApi -> livekit "Requests LiveKit room & participant token"
            platform.mobileApp -> livekit "Connects WebRTC & Data Channel (Mobile)"
            platform.webApp -> livekit "Connects WebRTC & Data Channel (Web)"
            livekit -> platform.backendApi "Sends participant_joined / participant_left webhook (updates joined_livekit_at or frees seat)"
            platform.worker -> platform.redis "Triggers BullMQ deadline or ghost-join job"
            platform.worker -> platform.database "Updates session FSM, writes user_practice_logs, & purges ended rows via cron"
            platform.worker -> livekit "Evicts expired member or closes ended/idle room (FR-SES-10/13)"
            autoLayout lr
        }

        # ------------------------------------------------------------------
        # Dynamic View 4: ID Verification via Persona (FR-VER-01..08)
        # ------------------------------------------------------------------
        dynamic platform "IdVerificationPersonaFlow" "Direct learner ID submission to Persona from Mobile or Web, HMAC-signed webhook delivery, cron fallback polling, and Brevo email outcome." {
            learner -> platform.mobileApp "Starts identity verification (Mobile)"
            learner -> platform.webApp "Starts identity verification (Web)"
            platform.mobileApp -> platform.backendApi "POST /verification/start"
            platform.webApp -> platform.backendApi "POST /verification/start"
            platform.backendApi -> persona "Creates verification inquiry via replaceable adapter"
            learner -> persona "Submits government ID & selfie directly (never stored by platform; FR-VER-07)"
            persona -> platform.backendApi "Sends HMAC-signed webhook (status, DOB, gender, country, identity_hash)"
            platform.backendApi -> platform.database "Validates <=5m replay/idempotency, enforces unique identity_hash (BR-04), & updates verification"
            platform.worker -> persona "Polls pending inquiries via cron fallback if webhook missed (FR-VER-08)"
            platform.worker -> brevo "Sends verification result email via Brevo"
            brevo -> learner "Notifies learner of verification outcome"
            autoLayout lr
        }

        styles {
            element "Element" {
                color #ffffff
                fontSize 22
            }
            element "Person" {
                shape Person
                background #08427b
            }
            element "Admin" {
                shape Person
                background #4a235a
            }
            element "Software System" {
                background #1168bd
            }
            element "External" {
                background #6b7280
                border dashed
            }
            element "Future" {
                background #9ca3af
                border dotted
            }
            element "Container" {
                background #438dd5
            }
            element "Client" {
                shape WebBrowser
                background #2e7d32
            }
            element "AdminUI" {
                shape WebBrowser
                background #6a1b9a
            }
            element "Realtime" {
                background #00838f
            }
            element "Worker" {
                background #ef6c00
            }
            element "Cache" {
                shape Cylinder
                background #c62828
            }
            element "Database" {
                shape Cylinder
                background #1565c0
            }
            element "Storage" {
                shape Folder
                background #f57f17
            }
            element "Component" {
                background #85bbf0
                color #000000
            }
            relationship "Relationship" {
                thickness 2
                fontSize 20
            }
        }
    }

}
