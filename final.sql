-- NM AMB | Outreach volume and journey status
-- One Metabase Table question. Required Text variable ref_batch_id.
-- Use one NM AMB campaign batch. Both NM AMB journey versions roll up together.
-- Business date comes from the cohort. Activity includes later interactions.
-- Messages count requests. Funnel counts sessions. Customer columns count distinct mapped IDs.
WITH
labels(ord, channel) AS (
    VALUES (1,'SMS'), (2,'EMAIL'), (3,'WHATSAPP'), (4,'UNKNOWN'), (5,'TOTAL')
),
-- Collapse duplicate cohort rows before joining. Leave ambiguous customers unmapped.
accounts AS (
    SELECT cod_acct_no,
           CASE WHEN MIN(cod_cust)=MAX(cod_cust) THEN MIN(cod_cust) END AS customer_id,
           MIN(business_dt) AS first_dt, MAX(business_dt) AS last_dt
    FROM cern.daily_non_amb_customers
    WHERE batch_id={{ref_batch_id}}
    GROUP BY cod_acct_no
),
dates AS (
    SELECT MIN(first_dt) AS first_dt, MAX(last_dt) AS last_dt FROM accounts
),
requests AS (
    SELECT ref_batch_id, id, child_id, customer_account_no, status,
           CASE UPPER(TRIM(channel))
             WHEN 'WA' THEN 'WHATSAPP' WHEN 'E-MAIL' THEN 'EMAIL'
             ELSE UPPER(TRIM(channel)) END AS ch
    FROM cern.customer_communication_request
    WHERE ref_batch_id={{ref_batch_id}}
),
sessions AS (
    SELECT s.ref_batch_id, s.request_id, s.child_id, s.session_id, s.customer_account_no,
           s.first_opened_at, s.verified_at, s.started_at, s.status,
           UPPER(TRIM(s.conclusion_code)) AS choice,
           CASE UPPER(TRIM(s.channel))
             WHEN 'WA' THEN 'WHATSAPP' WHEN 'E-MAIL' THEN 'EMAIL'
             ELSE UPPER(TRIM(s.channel)) END AS ch
    FROM cern.chat_session s
    JOIN cern.chat_journey j ON j.journey_id=s.journey_id
    WHERE s.ref_batch_id={{ref_batch_id}}
      AND j.name IN ('NOT_MET_AMB','NOT_MET_AMB_DYNAMIC')
),
-- The request PK and session unique key support a zero-or-one match.
-- Retain sends without sessions and sessions without matching requests.
activity AS (
    SELECT CASE WHEN r.ch IN ('SMS','EMAIL','WHATSAPP') THEN r.ch
