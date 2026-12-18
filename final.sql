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
