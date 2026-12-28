package com.cern.analytics.repository;

import com.cern.analytics.dto.request.OutreachReportRequest;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import jakarta.persistence.Query;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;
import java.util.stream.IntStream;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class OutreachReportingRepository {
    @PersistenceContext
    private EntityManager entityManager;

    // One-batch Metabase reference. Used only by mode=metabase.
    static final String METABASE_SQL = """
        WITH channels(channel) AS (VALUES ('SMS'), ('EMAIL'), ('WHATSAPP')),
        linked AS (
         SELECT s.session_id, s.journey_id, COALESCE(j.name,'UNKNOWN') AS journey,
                s.status, s.first_opened_at, s.verified_at, s.started_at, s.current_node_id,
                s.entry_reason_code, s.conclusion_code,
                CASE UPPER(TRIM(r.channel))
                    WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
                    WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
                    WHEN 'SMS' THEN 'SMS'
                    ELSE NULLIF(UPPER(TRIM(r.channel)), '') END AS request_channel,
                CASE UPPER(TRIM(s.channel))
                    WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
                    WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
                    WHEN 'SMS' THEN 'SMS'
                    ELSE NULLIF(UPPER(TRIM(s.channel)), '') END AS session_channel,
                r.id AS matched_request
         FROM cern.chat_session s
         LEFT JOIN cern.chat_journey j ON j.journey_id=s.journey_id
         LEFT JOIN cern.customer_communication_request r
           ON r.ref_batch_id=s.ref_batch_id AND r.id=s.request_id AND r.child_id=s.child_id
         WHERE s.ref_batch_id=:batchId
         AND j.name IN ('NOT_MET_AMB')
        ),
        sessions AS (
         SELECT linked.*,
                CASE WHEN request_channel IN ('SMS','EMAIL','WHATSAPP') THEN request_channel
                     WHEN session_channel IN ('SMS','EMAIL','WHATSAPP') THEN session_channel
                     ELSE 'UNKNOWN' END AS channel
         FROM linked
        ),
        grid AS (
         SELECT DISTINCT journey, c.channel FROM (SELECT DISTINCT journey FROM sessions) j CROSS JOIN channels c
         UNION
         SELECT journey, channel FROM sessions WHERE channel='UNKNOWN'
        ),
        visits AS (
         SELECT s.session_id,n.node_code FROM sessions s
         JOIN cern.chat_node_history h ON h.session_id=s.session_id
         JOIN cern.chat_node n ON n.node_id=h.node_id AND n.journey_id=s.journey_id
         UNION ALL
         SELECT s.session_id,n.node_code FROM sessions s
         JOIN cern.chat_node n ON n.node_id=s.current_node_id AND n.journey_id=s.journey_id
        ),
        flags AS (
         SELECT session_id,
                MAX(CASE WHEN node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END) AS flag1,
                MAX(CASE WHEN node_code='END_PAY_NOW' THEN 1 ELSE 0 END) AS flag2,
                MAX(CASE WHEN node_code='END_MONEY_COMING' THEN 1 ELSE 0 END) AS flag3,
                MAX(CASE WHEN node_code='END_UNAWARE' THEN 1 ELSE 0 END) AS flag4,
                MAX(CASE WHEN node_code='END_LOW_USE' THEN 1 ELSE 0 END) AS flag5
         FROM visits GROUP BY session_id
        ),
        marked AS (
         SELECT s.*, f.session_id AS visited, f.flag1,f.flag2,f.flag3,f.flag4,f.flag5,
                COALESCE(f.flag2+f.flag3+f.flag4+f.flag5,0) AS choices
         FROM sessions s LEFT JOIN flags f ON f.session_id=s.session_id
        ),
        results AS (
         SELECT journey, channel,
                COUNT(*) AS "Total Sessions",
                COUNT(*) FILTER (WHERE status='NOT_STARTED') AS "Not Started",
                SUM(flag1) AS "Reached Options Menu",
                COUNT(*) FILTER (WHERE choices>0) AS "Chose Any Option",
                SUM(flag2) AS "Add money now",
                SUM(flag3) AS "Money is coming soon",
                SUM(flag4) AS "Unaware of requirement",
                SUM(flag5) AS "Rarely use this account"
         FROM marked GROUP BY journey, channel
        )
        SELECT g.journey, g.channel,
               COALESCE(r."Total Sessions",0) AS "Total Sessions",
               COALESCE(r."Not Started",0) AS "Not Started",
               COALESCE(r."Reached Options Menu",0) AS "Reached Options Menu",
               COALESCE(r."Chose Any Option",0) AS "Chose Any Option",
               COALESCE(r."Add money now",0) AS "Add money now",
               COALESCE(r."Money is coming soon",0) AS "Money is coming soon",
               COALESCE(r."Unaware of requirement",0) AS "Unaware of requirement",
               COALESCE(r."Rarely use this account",0) AS "Rarely use this account"
        FROM grid g LEFT JOIN results r ON r.journey=g.journey AND r.channel=g.channel
        ORDER BY g.journey, CASE g.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END
        """;

    @Transactional(readOnly = true)
    public List<?> fetchMetabaseReference(String batchId) {
        if (batchId == null || batchId.isBlank()) throw new IllegalArgumentException("Missing batch");
        return entityManager.createNativeQuery(METABASE_SQL).setParameter("batchId", batchId.strip()).getResultList();
    }

    private static final String LIVE_PAGE_FIRST = """
        WITH eligible AS (
            SELECT s.ref_batch_id, s.journey_id, s.business_dt
            FROM cern.chat_session s
            JOIN cern.chat_journey j ON j.journey_id = s.journey_id
            WHERE j.name IN (/*NAMES*/) AND s.ref_batch_id IS NOT NULL /*BASE_FILTERS*/
        ), batches AS (
            SELECT ref_batch_id, journey_id,
                   CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
            FROM eligible GROUP BY ref_batch_id, journey_id
        ), selected AS (
            SELECT * FROM batches
            ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, journey_id
            LIMIT :pageSize OFFSET :pageOffset
        ), linked AS (
            SELECT b.ref_batch_id, b.journey_id, b.business_dt, s.session_id,
                   s.status, s.current_node_id,
                   upper(trim(r.channel)) AS rc, upper(trim(s.channel)) AS sc
            FROM selected b JOIN cern.chat_session s ON s.ref_batch_id = b.ref_batch_id AND s.journey_id = b.journey_id
            LEFT JOIN cern.customer_communication_request r
              ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
            WHERE 1=1 /*BASE_FILTERS*/
        ), sessions AS (
            SELECT l.ref_batch_id,l.journey_id,l.business_dt,l.session_id,l.status,l.current_node_id,
                   CASE WHEN rc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                        WHEN rc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                        WHEN rc = 'SMS' THEN 'SMS'
                        WHEN sc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                        WHEN sc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                        WHEN sc = 'SMS' THEN 'SMS'
                        ELSE 'UNKNOWN' END AS channel
            FROM linked l
        """;

    private static final String LIVE_FILTER_FIRST = """
        WITH linked AS (
            SELECT s.ref_batch_id, s.journey_id, s.business_dt, s.session_id,
                   s.status, s.current_node_id,
                   upper(trim(r.channel)) AS rc, upper(trim(s.channel)) AS sc
            FROM cern.chat_session s
            JOIN cern.chat_journey j ON j.journey_id = s.journey_id
            LEFT JOIN cern.customer_communication_request r
              ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
            WHERE j.name IN (/*NAMES*/) AND s.ref_batch_id IS NOT NULL
              /*BASE_FILTERS*/
        ), resolved AS (
            SELECT l.ref_batch_id,l.journey_id,l.business_dt,l.session_id,l.status,l.current_node_id,
                   CASE WHEN rc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                        WHEN rc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                        WHEN rc = 'SMS' THEN 'SMS'
                        WHEN sc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                        WHEN sc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                        WHEN sc = 'SMS' THEN 'SMS'
                        ELSE 'UNKNOWN' END AS channel
            FROM linked l
        ), eligible AS (
            SELECT * FROM resolved WHERE 1=1 /*CHANNEL_FILTER*/
        ), batches AS (
            SELECT ref_batch_id, journey_id,
                   CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
            FROM eligible GROUP BY ref_batch_id, journey_id
        ), selected AS (
            SELECT * FROM batches
            ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, journey_id
            LIMIT :pageSize OFFSET :pageOffset
        ), sessions AS (
            SELECT e.session_id, e.current_node_id, e.status, e.channel,
                   b.ref_batch_id, b.journey_id, b.business_dt
            FROM selected b JOIN eligible e
              ON e.ref_batch_id = b.ref_batch_id AND e.journey_id = b.journey_id
        """;

    // Without a channel filter, node lookups need only the selected keys and session columns.
    // The request join and channel normalization are used once, in the totals branch.
    private static final String PAGE_VISITS = """
        ), visits AS (
            SELECT s.session_id, n.node_code FROM selected b
            JOIN cern.chat_session s ON s.ref_batch_id=b.ref_batch_id AND s.journey_id=b.journey_id
            JOIN cern.chat_node_history h ON h.session_id = s.session_id
            JOIN cern.chat_node n ON n.node_id = h.node_id AND n.journey_id = s.journey_id
            WHERE TRUE /*BASE_FILTERS*/
            UNION ALL
            SELECT s.session_id, n.node_code FROM selected b
            JOIN cern.chat_session s ON s.ref_batch_id=b.ref_batch_id AND s.journey_id=b.journey_id
            JOIN cern.chat_node n ON n.node_id = s.current_node_id AND n.journey_id = s.journey_id
            WHERE s.current_node_id IS NOT NULL /*BASE_FILTERS*/
        """;

    private static final String VISITS = """
        ), visits AS (
            SELECT s.session_id, n.node_code FROM sessions s
            JOIN cern.chat_node_history h ON h.session_id = s.session_id
            JOIN cern.chat_node n ON n.node_id = h.node_id AND n.journey_id = s.journey_id
            UNION ALL
            SELECT s.session_id, n.node_code FROM sessions s
            JOIN cern.chat_node n ON n.node_id = s.current_node_id AND n.journey_id = s.journey_id
        """;

    private static final String FLAGS = """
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
            FROM sessions s LEFT JOIN flags f ON f.session_id = s.session_id
        """;

    private static final String SINGLE_BATCH = """
        WITH linked AS (
            SELECT s.ref_batch_id, s.journey_id, s.business_dt, s.session_id,
                   s.status, s.current_node_id,
                   CASE UPPER(TRIM(r.channel))
                               WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
                               WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
                               WHEN 'SMS' THEN 'SMS'
                               ELSE NULLIF(UPPER(TRIM(r.channel)), '') END AS request_channel,
                           CASE UPPER(TRIM(s.channel))
                               WHEN 'WA' THEN 'WHATSAPP' WHEN 'WHATSAPP' THEN 'WHATSAPP'
                               WHEN 'E-MAIL' THEN 'EMAIL' WHEN 'EMAIL' THEN 'EMAIL'
                               WHEN 'SMS' THEN 'SMS'
                               ELSE NULLIF(UPPER(TRIM(s.channel)), '') END AS session_channel
            FROM cern.chat_session s
            JOIN cern.chat_journey j ON j.journey_id = s.journey_id
            LEFT JOIN cern.customer_communication_request r
              ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
            WHERE j.name IN (/*NAMES*/) AND s.ref_batch_id IS NOT NULL
              /*BASE_FILTERS*/
        ), resolved AS (
            SELECT session_id, journey_id, business_dt, ref_batch_id, status, current_node_id,
                   CASE WHEN request_channel IN ('SMS','EMAIL','WHATSAPP') THEN request_channel
                        WHEN session_channel IN ('SMS','EMAIL','WHATSAPP') THEN session_channel
                        ELSE 'UNKNOWN' END AS channel
            FROM linked
        ), sessions AS (
            SELECT * FROM resolved WHERE TRUE /*CHANNEL_FILTER*/
        """;

    // Broad report for a small number of campaigns. Fold history before joining sessions.
    private static final String BROAD = """
        WITH history_flags AS (
            SELECT v.session_id, x.journey_id,
                   max(CASE WHEN node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END) AS menu,
                   max(CASE WHEN node_code='END_PAY_NOW' THEN 1 ELSE 0 END) AS pay_now,
                   max(CASE WHEN node_code='END_MONEY_COMING' THEN 1 ELSE 0 END) AS soon,
                   max(CASE WHEN node_code='END_UNAWARE' THEN 1 ELSE 0 END) AS unaware,
                   max(CASE WHEN node_code='END_LOW_USE' THEN 1 ELSE 0 END) AS low_use
            FROM cern.chat_node_history v JOIN cern.chat_node x ON x.node_id=v.node_id
            GROUP BY v.session_id, x.journey_id
        ), linked AS (
            SELECT s.ref_batch_id, s.journey_id, s.business_dt, s.status,
                   r.channel AS rc, s.channel AS sc,
                   coalesce(h.session_id,CASE WHEN n.node_id IS NOT NULL THEN s.session_id END) AS visited,
                   CASE WHEN h.menu=1 OR n.node_code='ADD_MONEY_MENU' THEN 1 ELSE 0 END AS menu,
                   CASE WHEN h.pay_now=1 OR n.node_code='END_PAY_NOW' THEN 1 ELSE 0 END AS pay_now,
                   CASE WHEN h.soon=1 OR n.node_code='END_MONEY_COMING' THEN 1 ELSE 0 END AS soon,
                   CASE WHEN h.unaware=1 OR n.node_code='END_UNAWARE' THEN 1 ELSE 0 END AS unaware,
                   CASE WHEN h.low_use=1 OR n.node_code='END_LOW_USE' THEN 1 ELSE 0 END AS low_use
            FROM cern.chat_session s
            JOIN cern.chat_journey j ON j.journey_id=s.journey_id
            LEFT JOIN cern.customer_communication_request r
              ON r.ref_batch_id=s.ref_batch_id AND r.id=s.request_id AND r.child_id=s.child_id
            LEFT JOIN history_flags h ON h.session_id=s.session_id AND h.journey_id=s.journey_id
            LEFT JOIN cern.chat_node n ON n.node_id=s.current_node_id AND n.journey_id=s.journey_id
            WHERE j.name IN (/*NAMES*/) AND s.ref_batch_id IS NOT NULL
        ), compact AS (
            SELECT ref_batch_id, journey_id, min(business_dt) AS first_day, max(business_dt) AS last_day,
                   upper(trim(rc)) AS rc, upper(trim(sc)) AS sc, count(*) AS total_sessions,
                   count(*) FILTER (WHERE status='NOT_STARTED') AS not_started,
                   sum(menu) AS menu_count, count(*) FILTER (WHERE visited IS NULL) AS no_node,
                   count(*) FILTER (WHERE pay_now+soon+unaware+low_use>0) AS chose_any,
                   count(*) FILTER (WHERE pay_now+soon+unaware+low_use>1) AS multiple,
                   sum(pay_now) AS pay_count, sum(soon) AS soon_count,
                   sum(unaware) AS unaware_count, sum(low_use) AS low_count
            FROM linked GROUP BY ref_batch_id, journey_id, rc, sc
        ), resolved AS (
            SELECT l.*,
                   CASE WHEN rc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                        WHEN rc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                        WHEN rc = 'SMS' THEN 'SMS'
                        WHEN sc IN ('WA','WHATSAPP') THEN 'WHATSAPP'
                        WHEN sc IN ('E-MAIL','EMAIL') THEN 'EMAIL'
                        WHEN sc = 'SMS' THEN 'SMS'
                        ELSE 'UNKNOWN' END AS channel
            FROM compact l
        ), results AS (
            SELECT ref_batch_id, journey_id, min(first_day) AS first_day, max(last_day) AS last_day, channel,
                   cast(sum(total_sessions) as bigint) AS total_sessions,
                   cast(sum(not_started) as bigint) AS not_started,
                   cast(sum(menu_count) as bigint) AS menu_count,
                   cast(sum(chose_any) as bigint) AS chose_any,
                   cast(sum(no_node) as bigint) AS no_node,
                   cast(sum(multiple) as bigint) AS multiple,
                   cast(sum(pay_count) as bigint) AS pay_count,
                   cast(sum(soon_count) as bigint) AS soon_count,
                   cast(sum(unaware_count) as bigint) AS unaware_count,
                   cast(sum(low_count) as bigint) AS low_count
            FROM resolved WHERE TRUE /*CHANNEL_FILTER*/
            GROUP BY ref_batch_id, journey_id, channel
        """;

    private static final String BATCH_TOTALS = """
        ), results AS (
            SELECT ref_batch_id, journey_id, min(business_dt) AS first_day, max(business_dt) AS last_day, channel,
                   count(*) AS total_sessions,
                   count(*) FILTER (WHERE status='NOT_STARTED') AS not_started,
                   coalesce(sum(menu),0) AS menu_count,
                   count(*) FILTER (WHERE choices>0) AS chose_any,
                   count(*) FILTER (WHERE visited IS NULL) AS no_node,
                   count(*) FILTER (WHERE choices>1) AS multiple,
                   coalesce(sum(pay_now),0) AS pay_count, coalesce(sum(soon),0) AS soon_count,
                   coalesce(sum(unaware),0) AS unaware_count, coalesce(sum(low_use),0) AS low_count
            FROM marked GROUP BY ref_batch_id, journey_id, channel
        """;

    private static final String PAGINATE = """
        ), batches AS (
            SELECT ref_batch_id, journey_id,
                   CASE WHEN min(first_day)=max(last_day) THEN min(first_day) END AS business_dt
            FROM results GROUP BY ref_batch_id,journey_id
        ), selected AS (
            SELECT * FROM batches ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, journey_id
            LIMIT :pageSize OFFSET :pageOffset
        ), page_rows AS (
            SELECT b.business_dt, r.* FROM results r JOIN selected b USING (ref_batch_id,journey_id)
                """;

    private static final String PAGE_TOTALS = """
        ), results AS (
            SELECT ref_batch_id, journey_id, business_dt, channel,
                   count(*) AS total_sessions,
                   count(*) FILTER (WHERE status='NOT_STARTED') AS not_started,
                   coalesce(sum(menu),0) AS menu_count,
                   count(*) FILTER (WHERE choices>0) AS chose_any,
                   count(*) FILTER (WHERE visited IS NULL) AS no_node,
                   count(*) FILTER (WHERE choices>1) AS multiple,
                   coalesce(sum(pay_now),0) AS pay_count, coalesce(sum(soon),0) AS soon_count,
                   coalesce(sum(unaware),0) AS unaware_count, coalesce(sum(low_use),0) AS low_count
            FROM marked GROUP BY ref_batch_id, journey_id, business_dt, channel
        """;

    private static final String OUTPUT = """
        )
        -- Preserve the true total even for an out-of-range page.
        SELECT t.batch_count, r.ref_batch_id, r.journey_id, r.business_dt, r.channel,
               r.total_sessions, r.not_started, r.menu_count, r.chose_any, r.no_node, r.multiple,
               r.pay_count, r.soon_count, r.unaware_count, r.low_count, j.name AS journey_name
        FROM (SELECT count(*) AS batch_count FROM batches) t LEFT JOIN /*PAGE_ROWS*/ r ON TRUE
        LEFT JOIN cern.chat_journey j ON j.journey_id = r.journey_id
        ORDER BY r.business_dt DESC NULLS LAST, r.ref_batch_id DESC, r.journey_id,
                 CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END
        """;

    public record Row(String refBatchId, long journeyId, String journeyName, LocalDate date, String channel,
                      long sessions, long notStarted, long menu, long chose, long noNode,
                      long multiple, long pay, long soon, long unaware, long lowUse) {}
    public record Result(long total, List<Row> rows) {}

    @Transactional(readOnly = true)
    public Result fetch(OutreachReportRequest request) {
        request.validate();
        String filters = "";
        if (request.journeyId() != null) filters += " AND s.journey_id = :journeyId";
        if (request.batchKey() != null) filters += " AND s.ref_batch_id = :batchId";
        if (request.businessDate() != null) filters += " AND s.business_dt = :businessDate";
        String names = request.useCase().isEmpty() ? "'AMB','NOT_MET_AMB','NOT_MET_AMB_DYNAMIC'" :
                IntStream.range(0, request.useCase().size()).mapToObj(i -> ":uc" + i)
                        .collect(Collectors.joining(", "));
        String channelFilter = request.channel().isEmpty() ? "" :
                IntStream.range(0, request.channel().size()).mapToObj(i -> ":ch" + i)
                        .collect(Collectors.joining(", ", " AND channel IN (", ")"));
        // A channel filter changes batch eligibility and the reported date.
        boolean broad = filters.isEmpty() && request.useCase().isEmpty();
        String sql;
        if (broad || request.batchKey() != null) {
            String source = broad ? BROAD : SINGLE_BATCH + VISITS + FLAGS + BATCH_TOTALS;
            sql = source + PAGINATE + OUTPUT.replace("/*PAGE_ROWS*/", "page_rows");
        } else {
            String source = request.channel().isEmpty() ? LIVE_PAGE_FIRST + PAGE_VISITS : LIVE_FILTER_FIRST + VISITS;
            sql = source + FLAGS + PAGE_TOTALS + OUTPUT.replace("/*PAGE_ROWS*/", "results");
        }
        sql = sql.replace("/*NAMES*/", names);
        Query query = entityManager.createNativeQuery(sql.replace("/*BASE_FILTERS*/", filters)
                .replace("/*CHANNEL_FILTER*/", channelFilter));
        if (request.journeyId() != null) query.setParameter("journeyId", request.journeyId());
        if (request.batchKey() != null) query.setParameter("batchId", request.batchKey());
        if (request.businessDate() != null) query.setParameter("businessDate", request.businessDate());
        for (int i = 0; i < request.channel().size(); i++)
            query.setParameter("ch" + i, request.channel().get(i));
        for (int i = 0; i < request.useCase().size(); i++)
            query.setParameter("uc" + i, request.useCase().get(i));
        query.setParameter("pageSize", request.size());
        query.setParameter("pageOffset", (long) request.page() * request.size());
        List<Row> rows = new ArrayList<>();
        long total = 0;
        long start = System.nanoTime();
        List<?> raw = query.getResultList();
        System.getLogger(OutreachReportingRepository.class.getName()).log(System.Logger.Level.INFO,
                "funnel source=live dateFilter={0} batchFilter={1} journeyFilter={2} dbFetchMs={3} broad={4}",
                request.businessDate() != null, request.batchKey() != null, request.journeyId() != null,
                (System.nanoTime() - start) / 1_000_000, broad);
        for (Object item : raw) {
            Object[] v = (Object[]) item;
            total = number(v[0]);
            if (v[1] == null) continue;
            rows.add(new Row((String) v[1], number(v[2]), (String) v[15], date(v[3]), (String) v[4],
                    number(v[5]), number(v[6]), number(v[7]), number(v[8]), number(v[9]),
                    number(v[10]), number(v[11]), number(v[12]), number(v[13]), number(v[14])));
        }
        return new Result(total, List.copyOf(rows));
    }

    private static long number(Object value) {
        return ((Number) value).longValue();
    }

    private static LocalDate date(Object value) {
        if (value instanceof java.sql.Date date) return date.toLocalDate();
        return (LocalDate) value;
    }
}
