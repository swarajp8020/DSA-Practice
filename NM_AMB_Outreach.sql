-- METABASE / Cern DB. Paste this entire file as ONE native SQL question.
-- ref_batch_id = Basic Text, single value. Test with 1795719244248.
-- One row per channel plus a distinct-customer total. All linked activity
-- observed to date for the selected batch, including later interactions.
WITH channels(ord, label) AS (
  VALUES (1,'SMS'),(2,'Email'),(3,'WhatsApp'),(4,'Total')
),
base AS (
  SELECT batch_id, cod_acct_no, MIN(cod_cust) AS customer_id
  FROM cern.daily_non_amb_customers
  WHERE batch_id = {{ref_batch_id}}
    AND flg_target_customer IS TRUE
  GROUP BY batch_id, cod_acct_no
  HAVING COUNT(DISTINCT cod_cust) = 1
),
requests AS (
  SELECT b.customer_id, r.id, r.channel, r.status, s.session_id,
         s.first_opened_at, s.verified_at, s.completed_at,
         CASE UPPER(TRIM(r.channel))
           WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2
           WHEN 'WHATSAPP' THEN 3 WHEN 'WA' THEN 3
         END AS channel_no,
         COALESCE(NULLIF(UPPER(TRIM(s.entry_reason_code)), ''),
                  NULLIF(UPPER(TRIM(s.conclusion_code)), ''),
                  n.conclusion_code) AS reason
  FROM base b
  JOIN cern.customer_communication_request r
    ON r.ref_batch_id = b.batch_id AND r.customer_account_no = b.cod_acct_no
  LEFT JOIN cern.chat_session s
    ON s.ref_batch_id = r.ref_batch_id AND s.request_id = r.id
   AND s.child_id = r.child_id
  LEFT JOIN cern.chat_node n
    ON n.node_id = s.current_node_id AND n.journey_id = s.journey_id
  WHERE r.ref_batch_id = {{ref_batch_id}}
),
classified AS (
  SELECT requests.*,
    CASE
      WHEN reason IN ('PAY_NOW','END_PAY_NOW') THEN 'pay'
      WHEN reason IN ('MONEY_COMING_SOON','END_MONEY_COMING') THEN 'soon'
      WHEN reason IN ('UNAWARE_OF_REQUIREMENT','END_UNAWARE') THEN 'unaware'
      WHEN reason IN ('LOW_ACCOUNT_USE','END_LOW_USE') THEN 'low'
      WHEN reason IS NOT NULL THEN 'review'
    END AS choice
  FROM requests WHERE channel_no IS NOT NULL
),
-- Each request contributes to its own channel and to the overall group.
-- Prefer a mapped choice, then the earliest recorded completion.
ranked AS (
  SELECT c.ord, x.*,
    ROW_NUMBER() OVER (
      PARTITION BY c.ord, x.customer_id
      ORDER BY CASE WHEN x.choice IS NULL THEN 2
                    WHEN x.choice = 'review' THEN 1 ELSE 0 END,
               x.completed_at NULLS LAST, x.first_opened_at NULLS LAST,
               x.session_id, x.id
    ) AS rn
  FROM classified x JOIN channels c ON c.ord IN (x.channel_no,4)
),
customers AS (
  SELECT ord, customer_id,
    MAX(CASE WHEN status = 'SENT' THEN 1 ELSE 0 END) AS sent,
    MAX(CASE WHEN first_opened_at IS NOT NULL THEN 1 ELSE 0 END) AS clicked,
    MAX(CASE WHEN verified_at IS NOT NULL THEN 1 ELSE 0 END) AS verified,
    MAX(CASE WHEN rn = 1 THEN choice END) AS choice
  FROM ranked GROUP BY ord, customer_id
)
SELECT c.label AS "Channel",
       COUNT(*) FILTER (WHERE a.sent = 1) AS "Sent customers",
       COUNT(*) FILTER (WHERE a.clicked = 1) AS "Clicked",
       COUNT(*) FILTER (WHERE a.verified = 1) AS "Mobile verified",
       COUNT(*) FILTER (WHERE a.choice IN ('pay','soon','unaware','low')) AS "Chose option",
       COUNT(*) FILTER (WHERE a.choice = 'pay') AS "Add money now",
       COUNT(*) FILTER (WHERE a.choice = 'soon') AS "Money coming soon",
       COUNT(*) FILTER (WHERE a.choice = 'unaware') AS "Unaware",
       COUNT(*) FILTER (WHERE a.choice = 'low') AS "Low usage",
       COUNT(*) FILTER (WHERE a.choice = 'review') AS "Review codes",
       COUNT(a.customer_id) AS "Attempted customers"
FROM channels c LEFT JOIN customers a ON a.ord = c.ord
GROUP BY c.ord, c.label ORDER BY c.ord;
