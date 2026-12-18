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
                WHEN s.ch IN ('SMS','EMAIL','WHATSAPP') THEN s.ch
                ELSE 'UNKNOWN' END AS channel,
           r.id AS request_id, r.status AS send_status, a.customer_id,
           s.session_id, s.first_opened_at, s.verified_at, s.started_at,
           s.status AS journey_status, s.choice
    FROM requests r
    FULL JOIN sessions s ON s.ref_batch_id=r.ref_batch_id
                        AND s.request_id=r.id AND s.child_id=r.child_id
    LEFT JOIN accounts a ON a.cod_acct_no=COALESCE(r.customer_account_no,s.customer_account_no)
),
-- Recompute distinct customers and rates across all channels for the total.
summary AS (
    SELECT l.ord, l.channel,
           COUNT(x.request_id) AS attempts,
           COUNT(*) FILTER (WHERE x.send_status='SENT') AS sent,
           COUNT(DISTINCT x.customer_id) FILTER (WHERE x.send_status='SENT') AS customers,
           COUNT(x.first_opened_at) AS opened,
           COUNT(x.verified_at) AS verified,
           COUNT(x.started_at) AS started,
           COUNT(*) FILTER (WHERE x.journey_status='COMPLETED') AS completed,
           COUNT(*) FILTER (WHERE x.journey_status='COMPLETED' AND x.started_at IS NOT NULL) AS finished_after_start,
           COUNT(*) FILTER (WHERE x.choice='PAY_NOW') AS pay_now,
           COUNT(*) FILTER (WHERE x.choice='MONEY_COMING_SOON') AS soon,
           COUNT(*) FILTER (WHERE x.choice='UNAWARE_OF_REQUIREMENT') AS unaware,
           COUNT(*) FILTER (WHERE x.choice='LOW_ACCOUNT_USE') AS low_use,
           COUNT(DISTINCT x.customer_id) FILTER (WHERE x.first_opened_at IS NOT NULL) AS unique_openers,
           COUNT(*) FILTER (WHERE x.send_status='SENT' AND x.customer_id IS NULL) AS unmapped,
           COUNT(x.session_id) AS sessions
    FROM labels l LEFT JOIN activity x ON x.channel=l.channel OR l.ord=5
    GROUP BY l.ord,l.channel
)
SELECT CASE WHEN d.first_dt=d.last_dt THEN d.first_dt END AS "Business date",
       CASE channel WHEN 'EMAIL' THEN 'Email' WHEN 'WHATSAPP' THEN 'WhatsApp'
                    WHEN 'TOTAL' THEN 'Total' WHEN 'UNKNOWN' THEN 'Unknown' ELSE channel END AS "Channel",
       sent AS "Messages sent",
       customers AS "Unique customers sent",
       opened AS "Link opened",
       verified AS "Mobile verified",
       pay_now+soon+unaware+low_use AS "Chose an option",
       pay_now AS "Add money now",
       soon AS "Money is coming soon",
       unaware AS "Unaware of requirement",
       low_use AS "Rarely use this account",
       started AS "Journey started",
       completed AS "Journey completed",
       ROUND(100.0*finished_after_start/NULLIF(started,0),2) AS "Completion among started (%)",
       ROUND(100.0*sent/NULLIF(attempts,0),2) AS "Send success (%)",
       unique_openers AS "Unique customers who opened",
       unmapped AS "Sends without customer ID"
FROM summary CROSS JOIN dates d
WHERE (ord<>4 OR attempts+sessions>0)
  AND EXISTS (SELECT 1 FROM summary WHERE ord=5 AND attempts+sessions>0)
ORDER BY ord;
