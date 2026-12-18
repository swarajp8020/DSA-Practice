-- One Metabase question. Required Text variable ref_batch_id. Example 1795719244248.
WITH sessions AS (
 SELECT s.session_id, s.journey_id, j.name AS journey,
        CASE UPPER(TRIM(s.channel)) WHEN 'WA' THEN 'WHATSAPP'
             ELSE COALESCE(NULLIF(UPPER(TRIM(s.channel)),''),'UNKNOWN') END AS channel,
        s.status, s.first_opened_at, s.verified_at, s.started_at,
        s.current_node_id, s.entry_reason_code, s.conclusion_code
 FROM cern.chat_session s
 LEFT JOIN cern.chat_journey j ON j.journey_id = s.journey_id
 WHERE s.ref_batch_id = {{ref_batch_id}}
)
SELECT s.journey, s.channel, s.entry_reason_code, s.conclusion_code,
       n.node_code, n.conclusion_code AS node_conclusion, COUNT(*) AS sessions
FROM sessions s
LEFT JOIN cern.chat_node n ON n.node_id=s.current_node_id AND n.journey_id=s.journey_id
GROUP BY 1,2,3,4,5,6
ORDER BY 1,2,7 DESC;


-- One Metabase question. Required Text variable ref_batch_id. Example 1795719244248.
WITH sessions AS (
 SELECT s.session_id, s.journey_id, j.name AS journey,
        CASE UPPER(TRIM(s.channel)) WHEN 'WA' THEN 'WHATSAPP'
             ELSE COALESCE(NULLIF(UPPER(TRIM(s.channel)),''),'UNKNOWN') END AS channel,
        s.status, s.first_opened_at, s.verified_at, s.started_at,
        s.current_node_id, s.entry_reason_code, s.conclusion_code
 FROM cern.chat_session s
 LEFT JOIN cern.chat_journey j ON j.journey_id = s.journey_id
 WHERE s.ref_batch_id = {{ref_batch_id}}
)
SELECT journey, channel, COUNT(*) AS "Sessions",
 COUNT(*) FILTER (WHERE status='NOT_STARTED') AS "Not started",
 COUNT(*) FILTER (WHERE status='IN_PROGRESS') AS "In progress",
 COUNT(*) FILTER (WHERE status='COMPLETED') AS "Completed",
 COUNT(*) FILTER (WHERE status IS NULL OR status NOT IN ('NOT_STARTED','IN_PROGRESS','COMPLETED')) AS "Other status",
 COUNT(first_opened_at) AS "Opened link",
 COUNT(verified_at) AS "Mobile verified",
 COUNT(started_at) AS "Started chat",
 ROUND(100.0 * COUNT(*) FILTER (WHERE status='COMPLETED' AND started_at IS NOT NULL)
       / NULLIF(COUNT(started_at),0),2) AS "Completed among started (%)"
FROM sessions GROUP BY 1,2 ORDER BY 1,2;


-- One Metabase question. Required Text variable ref_batch_id. Example 1795719244248.
WITH sessions AS (
 SELECT s.session_id, s.journey_id, j.name AS journey,
        CASE UPPER(TRIM(s.channel)) WHEN 'WA' THEN 'WHATSAPP'
             ELSE COALESCE(NULLIF(UPPER(TRIM(s.channel)),''),'UNKNOWN') END AS channel,
        s.status, s.first_opened_at, s.verified_at, s.started_at,
        s.current_node_id, s.entry_reason_code, s.conclusion_code
 FROM cern.chat_session s
 LEFT JOIN cern.chat_journey j ON j.journey_id = s.journey_id
 WHERE s.ref_batch_id = {{ref_batch_id}}
)
SELECT s.journey, s.channel, s.status, e.event_type,
 COUNT(e.session_id) AS "Event records", COUNT(DISTINCT s.session_id) AS "Sessions"
FROM sessions s LEFT JOIN cern.chat_event e ON e.session_id=s.session_id
GROUP BY 1,2,3,4 ORDER BY 1,2,3,4;


-- One Metabase question. Required Text variable ref_batch_id. Example 1795719244248.
-- 04. Journey Node Drop-off and Customer Choices

WITH sessions AS (

    SELECT
        s.session_id,
        s.journey_id,
        j.name AS journey,

        CASE
            WHEN UPPER(TRIM(s.channel)) = 'WA'
                THEN 'WHATSAPP'
            ELSE COALESCE(
                NULLIF(UPPER(TRIM(s.channel)), ''),
                'UNKNOWN'
            )
        END AS channel,

        s.status,
        s.started_at,
        s.current_node_id

    FROM cern.chat_session s

    LEFT JOIN cern.chat_journey j
        ON j.journey_id = s.journey_id

    WHERE s.ref_batch_id = {{ref_batch_id}}

    AND j.name IN (
        'NOT_MET_AMB',
        'NOT_MET_AMB_DYNAMIC'
    )
),

-- Historical and current nodes visited by each session

visits AS (

    SELECT
        s.session_id,
        n.node_code

    FROM sessions s

    JOIN cern.chat_node_history h
        ON h.session_id = s.session_id

    JOIN cern.chat_node n
        ON n.node_id = h.node_id
        AND n.journey_id = s.journey_id

    UNION

    SELECT
        s.session_id,
        n.node_code

    FROM sessions s

    JOIN cern.chat_node n
        ON n.node_id = s.current_node_id
        AND n.journey_id = s.journey_id
),

-- Consolidate visited nodes into one record per session

session_nodes AS (

    SELECT
        session_id,

        BOOL_OR(node_code = 'INTRO')
            AS intro,

        BOOL_OR(node_code = 'ADD_MONEY_MENU')
            AS options_menu,

        BOOL_OR(node_code = 'END_PAY_NOW')
            AS pay_now,

        BOOL_OR(node_code = 'END_MONEY_COMING')
            AS money_coming,

        BOOL_OR(node_code = 'END_UNAWARE')
            AS unaware,

        BOOL_OR(node_code = 'END_LOW_USE')
            AS low_usage,

        BOOL_OR(
            node_code IN (
                'END_PAY_NOW',
                'END_MONEY_COMING',
                'END_UNAWARE',
                'END_LOW_USE'
            )
        ) AS selected_option

    FROM visits

    GROUP BY session_id
)

-- Channel-wise customer journey funnel

SELECT

    s.journey AS "Journey",

    s.channel AS "Channel",

    COUNT(*) AS "Total Sessions",

    COUNT(*) FILTER (
        WHERE s.status = 'NOT_STARTED'
    ) AS "Not Started",

    COUNT(*) FILTER (
        WHERE sn.intro
    ) AS "Introduction Viewed",

    COUNT(*) FILTER (
        WHERE sn.options_menu
    ) AS "Reached Options Menu",

    COUNT(*) FILTER (
        WHERE sn.selected_option
    ) AS "Chose Any Option",

    COUNT(*) FILTER (
        WHERE sn.pay_now
    ) AS "Add Money Now",

    COUNT(*) FILTER (
        WHERE sn.money_coming
    ) AS "Money Is Coming Soon",

    COUNT(*) FILTER (
        WHERE sn.unaware
    ) AS "Unaware of Requirement",

    COUNT(*) FILTER (
        WHERE sn.low_usage
    ) AS "Rarely Use This Account",

    COUNT(*) FILTER (
        WHERE s.started_at IS NOT NULL
        AND sn.selected_option IS NOT TRUE
    ) AS "Started Without Selection",

    COUNT(*) FILTER (
        WHERE sn.session_id IS NULL
    ) AS "No Journey Node Recorded",

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE sn.selected_option
            AND s.started_at IS NOT NULL
        )
        / NULLIF(COUNT(s.started_at), 0),
        2
    ) AS "Option Selection Rate (%)"

FROM sessions s

LEFT JOIN session_nodes sn
    ON sn.session_id = s.session_id

GROUP BY
    s.journey,
    s.channel

ORDER BY
    s.journey,
    s.channel;


-- One Metabase question. Required Text variable ref_batch_id. Example 1795719244248.
WITH channels(channel) AS (VALUES ('SMS'),('EMAIL'),('WHATSAPP')),
requests AS (
 SELECT CASE UPPER(TRIM(channel)) WHEN 'WA' THEN 'WHATSAPP'
        ELSE COALESCE(NULLIF(UPPER(TRIM(channel)),''),'UNKNOWN') END AS channel,
        status, customer_account_no
 FROM cern.customer_communication_request WHERE ref_batch_id={{ref_batch_id}}
)
SELECT channel, COUNT(r.channel) AS "Requests",
 COUNT(*) FILTER (WHERE status='SENT') AS "Messages sent",
 COUNT(DISTINCT customer_account_no) FILTER (WHERE status='SENT') AS "Accounts sent",
 ROUND(100.0 * COUNT(*) FILTER (WHERE status='SENT') / NULLIF(COUNT(r.channel),0),2) AS "Send success (%)"
FROM channels FULL JOIN requests r USING(channel)
GROUP BY 1 ORDER BY 1;


--q6:
WITH session_base AS (

    SELECT
        s.ref_batch_id,
        s.session_id,
        j.name AS journey,

        CASE
            WHEN UPPER(TRIM(s.channel)) = 'WA'
                THEN 'WHATSAPP'
            ELSE UPPER(TRIM(s.channel))
        END AS channel,

        s.status,
        s.first_opened_at,
        s.verified_at,
        s.started_at,

        UPPER(TRIM(s.conclusion_code))
            AS conclusion_code

    FROM cern.chat_session s

    JOIN cern.chat_journey j
        ON s.journey_id = j.journey_id

    WHERE s.ref_batch_id = {{ref_batch_id}}

    AND j.name IN (
        'NOT_MET_AMB',
        'NOT_MET_AMB_DYNAMIC'
    )
)

SELECT

    journey AS "Journey",

    channel AS "Channel",

    COUNT(*) AS "Total Sessions",

    COUNT(first_opened_at)
        AS "Link Clicked",

    COUNT(verified_at)
        AS "Mobile Number Verified",

    COUNT(started_at)
        AS "Journey Started",

    COUNT(*) FILTER (
        WHERE status = 'NOT_STARTED'
    ) AS "Not Started",

    COUNT(*) FILTER (
        WHERE status = 'IN_PROGRESS'
    ) AS "In Progress",

    COUNT(*) FILTER (
        WHERE status = 'COMPLETED'
    ) AS "Journey Completed",

    COUNT(*) FILTER (
        WHERE conclusion_code IN (
            'PAY_NOW',
            'MONEY_COMING_SOON',
            'UNAWARE_OF_REQUIREMENT',
            'LOW_ACCOUNT_USE'
        )
    ) AS "Chose Any Option",

    COUNT(*) FILTER (
        WHERE conclusion_code = 'PAY_NOW'
    ) AS "Add Money Now",

    COUNT(*) FILTER (
        WHERE conclusion_code = 'MONEY_COMING_SOON'
    ) AS "Money Is Coming Soon",

    COUNT(*) FILTER (
        WHERE conclusion_code = 'UNAWARE_OF_REQUIREMENT'
    ) AS "Unaware of Requirement",

    COUNT(*) FILTER (
        WHERE conclusion_code = 'LOW_ACCOUNT_USE'
    ) AS "Rarely Use This Account",

    ROUND(
        100.0 * COUNT(first_opened_at)
        / NULLIF(COUNT(*), 0),
        2
    ) AS "Link Open Rate (%)",

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE verified_at IS NOT NULL
              AND first_opened_at IS NOT NULL
        )
        / NULLIF(COUNT(first_opened_at), 0),
        2
    ) AS "Verification Rate (%)",

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE status = 'COMPLETED'
              AND started_at IS NOT NULL
        )
        / NULLIF(COUNT(started_at), 0),
        2
    ) AS "Journey Completion Rate (%)"

FROM session_base

GROUP BY
    journey,
    channel

ORDER BY
    journey,
    channel;


--1A

-- 01A. Sessions Without Recorded Customer Choices

SELECT

    s.channel,

    s.status,

    COUNT(*) AS "Total Sessions",

    COUNT(s.first_opened_at)
        AS "Link Opened",

    COUNT(*) FILTER (
        WHERE s.first_opened_at IS NULL
    ) AS "Link Not Opened",

    COUNT(s.verified_at)
        AS "Mobile Verified",

    COUNT(s.started_at)
        AS "Journey Started",

    COUNT(*) FILTER (
        WHERE s.first_opened_at IS NOT NULL
        AND s.verified_at IS NULL
    ) AS "Opened Without Verification",

    COUNT(*) FILTER (
        WHERE s.current_node_id IS NOT NULL
    ) AS "Unmatched Node Reference"

FROM cern.chat_session s

LEFT JOIN cern.chat_node n
    ON n.node_id = s.current_node_id
    AND n.journey_id = s.journey_id

WHERE s.ref_batch_id = {{ref_batch_id}}

AND s.entry_reason_code IS NULL
AND s.conclusion_code IS NULL
AND n.node_code IS NULL
AND n.conclusion_code IS NULL

GROUP BY
    s.channel,
    s.status

ORDER BY
    s.channel,
    s.status;
