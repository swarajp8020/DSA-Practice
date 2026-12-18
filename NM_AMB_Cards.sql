-- Copy each numbered section into a SEPARATE Metabase SQL question.
-- Use Cern DB and a single Text variable ref_batch_id on each card.

-- 1. Campaign base (Table). An empty result means the batch has no cohort rows.
SELECT business_dt AS "Business date",
       COUNT(DISTINCT cod_cust) AS "Identified customers",
       COUNT(DISTINCT cod_cust) FILTER (WHERE flg_target_customer IS TRUE) AS "Targeted customers",
       COUNT(DISTINCT cod_acct_no) FILTER (WHERE flg_target_customer IS TRUE) AS "Targeted accounts",
       COUNT(*) FILTER (WHERE flg_target_customer IS TRUE AND cod_cust IS NULL) AS "Target rows missing customer ID"
FROM cern.daily_non_amb_customers
WHERE batch_id = {{ref_batch_id}}
GROUP BY business_dt ORDER BY business_dt;

-- 2. Provider reconciliation (Table). The unit is a sent WhatsApp request.
-- Blanks, IDs reused across WhatsApp requests, and multiple provider rows
-- are kept separate. Delivery and read here are timestamp evidence only.
WITH wa AS (
  SELECT NULLIF(TRIM(tracking_id),'') AS tid
  FROM cern.customer_communication_request
  WHERE ref_batch_id = {{ref_batch_id}} AND status = 'SENT'
    AND UPPER(TRIM(channel)) IN ('WHATSAPP','WA')
),
ids AS (SELECT DISTINCT tid FROM wa WHERE tid IS NOT NULL),
ownership AS (
  SELECT i.tid, COUNT(*) AS uses_count
  FROM ids i JOIN cern.customer_communication_request r ON TRIM(r.tracking_id) = i.tid
  WHERE UPPER(TRIM(r.channel)) IN ('WHATSAPP','WA') GROUP BY i.tid
),
provider AS (
  SELECT i.tid, COUNT(*) AS matches,
         MAX(p.message_delivery_time) AS delivered_at, MAX(p.message_read_time) AS read_at
  FROM ids i JOIN cern.user_message_activity p ON TRIM(p.tracking_id) = i.tid
  GROUP BY i.tid
)
SELECT COUNT(*) AS "WA sent requests",
       COUNT(*) FILTER (WHERE w.tid IS NULL) AS "Missing ID",
       COUNT(*) FILTER (WHERE o.uses_count > 1) AS "Reused ID",
       COUNT(*) FILTER (WHERE o.uses_count = 1 AND p.matches IS NULL) AS "No report",
       COUNT(*) FILTER (WHERE o.uses_count = 1 AND p.matches > 1) AS "Multiple reports",
       COUNT(*) FILTER (WHERE o.uses_count = 1 AND p.matches = 1) AS "Matched once",
       COUNT(*) FILTER (WHERE o.uses_count = 1 AND p.matches = 1 AND p.delivered_at IS NOT NULL) AS "Delivery timestamp",
       COUNT(*) FILTER (WHERE o.uses_count = 1 AND p.matches = 1 AND p.read_at IS NOT NULL) AS "Read timestamp"
FROM wa w LEFT JOIN ownership o ON o.tid = w.tid LEFT JOIN provider p ON p.tid = w.tid;

-- 3. Compare with legacy cards before customer deduplication (Table).
WITH base AS (
 SELECT batch_id, cod_acct_no, COUNT(DISTINCT cod_cust) AS ids,
        COUNT(DISTINCT cod_cust) FILTER (WHERE flg_target_customer IS TRUE) AS target_ids
 FROM cern.daily_non_amb_customers WHERE batch_id = {{ref_batch_id}}
 GROUP BY batch_id, cod_acct_no
)
SELECT r.channel, COUNT(*) AS requests,
       COUNT(*) FILTER (WHERE r.status='SENT') AS sent_requests,
       COUNT(*) FILTER (WHERE b.cod_acct_no IS NULL) AS no_cohort_match,
       COUNT(*) FILTER (WHERE b.target_ids = 0) AS no_target_customer_id,
       COUNT(*) FILTER (WHERE b.target_ids > 1) AS conflicting_target_ids,
       COUNT(s.session_id) AS sessions, COUNT(s.first_opened_at) AS opened_sessions,
       COUNT(s.verified_at) AS verified_sessions, COUNT(s.started_at) AS started_sessions,
       COUNT(*) FILTER (WHERE s.status='COMPLETED') AS completed_sessions
FROM cern.customer_communication_request r
LEFT JOIN base b ON b.batch_id=r.ref_batch_id AND b.cod_acct_no=r.customer_account_no
LEFT JOIN cern.chat_session s ON s.ref_batch_id=r.ref_batch_id
 AND s.request_id=r.id AND s.child_id=r.child_id
WHERE r.ref_batch_id={{ref_batch_id}}
GROUP BY r.channel ORDER BY r.channel;

-- 4. Check actual response codes before publishing (Table).
SELECT s.journey_id, s.entry_reason_code, s.conclusion_code, n.node_code,
       n.conclusion_code AS configured_conclusion, s.status, COUNT(*) AS sessions
FROM cern.chat_session s LEFT JOIN cern.chat_node n
 ON n.node_id=s.current_node_id AND n.journey_id=s.journey_id
WHERE s.ref_batch_id={{ref_batch_id}}
GROUP BY s.journey_id, s.entry_reason_code, s.conclusion_code, n.node_code,
         n.conclusion_code, s.status
ORDER BY sessions DESC;
