-- One-time DBA deployment. Run separately in Auto mode. Builds the initial snapshot.
CREATE MATERIALIZED VIEW cern.outreach_funnel_daily_v2 AS
WITH linked AS (
    SELECT s.ref_batch_id, CAST('NOT_MET_AMB' AS text) AS use_case, s.business_dt, s.session_id,
           s.journey_id, s.status, s.current_node_id,
           upper(trim(r.channel)) AS rc, upper(trim(s.channel)) AS sc
    FROM cern.chat_session s
    JOIN cern.chat_journey j ON j.journey_id = s.journey_id
    LEFT JOIN cern.customer_communication_request r
      ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
    WHERE j.name IN ('NOT_MET_AMB','NOT_MET_AMB_DYNAMIC') AND s.ref_batch_id IS NOT NULL
      
), resolved AS (
    SELECT l.*,
           CASE WHEN rc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN rc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN rc = 'SMS' THEN 'SMS'
                WHEN sc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                WHEN sc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                WHEN sc = 'SMS' THEN 'SMS'
                ELSE 'UNKNOWN' END AS channel
    FROM linked l
), eligible AS (
    SELECT * FROM resolved 
), visits AS (
    SELECT s.session_id, n.node_code FROM eligible s
    JOIN cern.chat_node_history h ON h.session_id = s.session_id
    JOIN cern.chat_node n ON n.node_id = h.node_id AND n.journey_id = s.journey_id
    UNION ALL
    SELECT s.session_id, n.node_code FROM eligible s
    JOIN cern.chat_node n ON n.node_id = s.current_node_id AND n.journey_id = s.journey_id
), flags AS (
    SELECT session_id,
           max(CASE WHEN node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END) AS menu,
           max(CASE WHEN node_code='END_PAY_NOW' THEN 1 ELSE 0 END) AS pay_now,
           max(CASE WHEN node_code='END_MONEY_COMING' THEN 1 ELSE 0 END) AS soon,
           max(CASE WHEN node_code='END_UNAWARE' THEN 1 ELSE 0 END) AS unaware,
           max(CASE WHEN node_code='END_LOW_USE' THEN 1 ELSE 0 END) AS low_use
    FROM visits GROUP BY session_id
), marked AS (
    SELECT s.*, f.session_id AS visited, f.menu, f.pay_now, f.soon, f.unaware, f.low_use,
           coalesce(f.pay_now + f.soon + f.unaware + f.low_use, 0) AS choices
    FROM eligible s LEFT JOIN flags f ON f.session_id = s.session_id
)
    SELECT ref_batch_id, use_case, business_dt, channel,
           count(*) AS total_sessions,
           count(*) FILTER (WHERE status='NOT_STARTED') AS not_started,
           coalesce(sum(menu),0) AS menu_count,
           count(*) FILTER (WHERE choices>0) AS chose_any,
           count(*) FILTER (WHERE visited IS NULL) AS no_node,
           count(*) FILTER (WHERE choices>1) AS multiple,
           coalesce(sum(pay_now),0) AS pay_count, coalesce(sum(soon),0) AS soon_count,
           coalesce(sum(unaware),0) AS unaware_count, coalesce(sum(low_use),0) AS low_count
    FROM marked GROUP BY ref_batch_id, use_case, business_dt, channel;
CREATE UNIQUE INDEX outreach_funnel_daily_v2_key
ON cern.outreach_funnel_daily_v2 (ref_batch_id, use_case, business_dt, channel);
CREATE INDEX outreach_funnel_daily_v2_date
ON cern.outreach_funnel_daily_v2 (business_dt, channel, ref_batch_id);
ANALYZE cern.outreach_funnel_daily_v2;
-- Grant SELECT on the view to the reporting application role per environment.
