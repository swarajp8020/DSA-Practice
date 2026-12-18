-- NM AMB | Customer outreach and responses
-- One Metabase Table question. Required Text variable ref_batch_id, one NM AMB batch.
-- Each cell counts distinct target customer IDs. Totals include all channels.
-- Each target channel requires an attempted request, irrespective of send status.
-- A targeted customer without a request still contributes to the overall base.
-- Responses use the session conclusion. Different selections can overlap across sessions.
WITH cohort AS (
    SELECT cod_acct_no, cod_cust, business_dt, flg_target_customer
    FROM cern.daily_non_amb_customers
    WHERE batch_id={{ref_batch_id}}
),
accounts AS (
    SELECT cod_acct_no, MIN(cod_cust) AS customer_id
    FROM cohort
    WHERE cod_acct_no IS NOT NULL
    GROUP BY cod_acct_no
    HAVING MIN(cod_cust)=MAX(cod_cust)
       AND MAX(CASE WHEN flg_target_customer IS TRUE AND cod_cust IS NOT NULL THEN 1 ELSE 0 END)=1
),
base AS (
    SELECT CASE WHEN MIN(business_dt)=MAX(business_dt) THEN MIN(business_dt) END AS business_date,
           COUNT(DISTINCT cod_cust) FILTER (WHERE flg_target_customer IS TRUE) AS targeted
    FROM cohort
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
    JOIN accounts a ON a.cod_acct_no=COALESCE(r.customer_account_no,s.customer_account_no)
),
-- Deduplicate repeated requests, sessions and accounts for each customer.
-- The ALL group counts one customer even when multiple channels were used.
scopes(scope) AS (VALUES ('CHANNEL'),('ALL')),
flags AS (
    SELECT customer_id, CASE WHEN scope='ALL' THEN 'TOTAL' ELSE channel END AS bucket,
           MAX(CASE WHEN request_id IS NOT NULL THEN 1 ELSE 0 END) AS m0,
           MAX(CASE WHEN send_status='SENT' THEN 1 ELSE 0 END) AS m1,
           MAX(CASE WHEN first_opened_at IS NOT NULL THEN 1 ELSE 0 END) AS m2,
           MAX(CASE WHEN verified_at IS NOT NULL THEN 1 ELSE 0 END) AS m3,
           MAX(CASE WHEN choice IN ('PAY_NOW','MONEY_COMING_SOON','UNAWARE_OF_REQUIREMENT','LOW_ACCOUNT_USE') THEN 1 ELSE 0 END) AS m4,
           MAX(CASE WHEN choice='PAY_NOW' THEN 1 ELSE 0 END) AS m5,
           MAX(CASE WHEN choice='MONEY_COMING_SOON' THEN 1 ELSE 0 END) AS m6,
           MAX(CASE WHEN choice='UNAWARE_OF_REQUIREMENT' THEN 1 ELSE 0 END) AS m7,
           MAX(CASE WHEN choice='LOW_ACCOUNT_USE' THEN 1 ELSE 0 END) AS m8
    FROM activity CROSS JOIN scopes
    GROUP BY 1,2
),
counts AS (
    SELECT bucket, SUM(m0) AS m0,
           SUM(m1) AS m1,
           SUM(m2) AS m2,
           SUM(m3) AS m3,
           SUM(m4) AS m4,
           SUM(m5) AS m5,
           SUM(m6) AS m6,
           SUM(m7) AS m7,
           SUM(m8) AS m8
    FROM flags GROUP BY bucket
),
lines(ord, metric) AS (
    VALUES (0,'Customers targeted'),
           (1,'Customers sent a message'),
           (2,'Clicked the link'),
           (3,'Verified mobile number'),
           (4,'Chose any option'),
           (5,'Add money now'),
           (6,'Money is coming soon'),
           (7,'Unaware of the AMB requirement'),
           (8,'Rarely use this account')
),
report AS (
    SELECT l.ord, l.metric, c.bucket,
           CASE l.ord
             WHEN 0 THEN c.m0
             WHEN 1 THEN c.m1
             WHEN 2 THEN c.m2
             WHEN 3 THEN c.m3
             WHEN 4 THEN c.m4
             WHEN 5 THEN c.m5
             WHEN 6 THEN c.m6
             WHEN 7 THEN c.m7
             WHEN 8 THEN c.m8
           END AS amount
    FROM lines l LEFT JOIN counts c ON TRUE
)
SELECT b.business_date AS "Business date",
       r.metric AS "Volume and journey status",
       COALESCE(MAX(amount) FILTER (WHERE bucket='SMS'),0) AS "SMS",
       COALESCE(MAX(amount) FILTER (WHERE bucket='EMAIL'),0) AS "Email",
       COALESCE(MAX(amount) FILTER (WHERE bucket='WHATSAPP'),0) AS "WhatsApp",
       CASE WHEN r.ord=0 THEN b.targeted
            ELSE COALESCE(MAX(amount) FILTER (WHERE bucket='TOTAL'),0)
       END AS "Total"
FROM report r CROSS JOIN base b
WHERE EXISTS (SELECT 1 FROM cohort)
GROUP BY b.business_date,b.targeted,r.ord,r.metric
ORDER BY r.ord;
