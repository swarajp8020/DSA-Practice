package com.cern.communication.repository;

import com.cern.communication.dto.request.OutreachReportRequest;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import jakarta.persistence.Query;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;
import java.util.stream.IntStream;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class OutreachReportingRepository {
    @PersistenceContext
    private EntityManager entityManager;

    @Value("${communication.reporting.funnel.snapshot-enabled:false}")
    private boolean snapshotEnabled;

    private static final String SNAPSHOT = """
        WITH eligible AS (
            SELECT * FROM cern.outreach_funnel_daily_v2 s
            WHERE 1=1 /*BASE_FILTERS*/ /*CHANNEL_FILTER*/
        ), batches AS (
            SELECT ref_batch_id, use_case,
                   CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
            FROM eligible GROUP BY ref_batch_id, use_case
        ), selected AS (
            SELECT * FROM batches
            ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
            LIMIT :pageSize OFFSET :pageOffset
        ), results AS (
            SELECT b.ref_batch_id, b.use_case, b.business_dt, e.channel,
                   CAST(sum(e.total_sessions) AS bigint) AS total_sessions,
                   CAST(sum(e.not_started) AS bigint) AS not_started,
                   CAST(sum(e.menu_count) AS bigint) AS menu_count,
                   CAST(sum(e.chose_any) AS bigint) AS chose_any,
                   CAST(sum(e.no_node) AS bigint) AS no_node,
                   CAST(sum(e.multiple) AS bigint) AS multiple,
                   CAST(sum(e.pay_count) AS bigint) AS pay_count,
                   CAST(sum(e.soon_count) AS bigint) AS soon_count,
                   CAST(sum(e.unaware_count) AS bigint) AS unaware_count,
                   CAST(sum(e.low_count) AS bigint) AS low_count
            FROM selected b JOIN eligible e USING (ref_batch_id, use_case)
            GROUP BY b.ref_batch_id, b.use_case, b.business_dt, e.channel
        """;

    private static final String LIVE_PAGE_FIRST = """
        WITH eligible AS (
            SELECT s.ref_batch_id, CAST('NOT_MET_AMB' AS text) AS use_case, s.business_dt
            FROM cern.chat_session s
            JOIN cern.chat_journey j ON j.journey_id = s.journey_id
            WHERE j.name IN ('NOT_MET_AMB','NOT_MET_AMB_DYNAMIC') AND s.ref_batch_id IS NOT NULL /*BASE_FILTERS*/
        ), batches AS (
            SELECT ref_batch_id, use_case,
                   CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
            FROM eligible GROUP BY ref_batch_id, use_case
        ), selected AS (
            SELECT * FROM batches
            ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
            LIMIT :pageSize OFFSET :pageOffset
        ), linked AS (
            SELECT b.ref_batch_id, b.use_case, b.business_dt, s.session_id,
                   s.journey_id, s.status, s.current_node_id,
                   upper(trim(r.channel)) AS rc, upper(trim(s.channel)) AS sc
            FROM selected b JOIN cern.chat_session s ON s.ref_batch_id = b.ref_batch_id
            JOIN cern.chat_journey j ON j.journey_id = s.journey_id AND j.name IN ('NOT_MET_AMB','NOT_MET_AMB_DYNAMIC')
            LEFT JOIN cern.customer_communication_request r
              ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
            WHERE 1=1 /*BASE_FILTERS*/
        ), sessions AS (
            SELECT l.*,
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
            SELECT s.ref_batch_id, CAST('NOT_MET_AMB' AS text) AS use_case, s.business_dt, s.session_id,
                   s.journey_id, s.status, s.current_node_id,
                   upper(trim(r.channel)) AS rc, upper(trim(s.channel)) AS sc
            FROM cern.chat_session s
            JOIN cern.chat_journey j ON j.journey_id = s.journey_id
            LEFT JOIN cern.customer_communication_request r
              ON r.ref_batch_id = s.ref_batch_id AND r.id = s.request_id AND r.child_id = s.child_id
            WHERE j.name IN ('NOT_MET_AMB','NOT_MET_AMB_DYNAMIC') AND s.ref_batch_id IS NOT NULL
              /*BASE_FILTERS*/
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
            SELECT * FROM resolved WHERE 1=1 /*CHANNEL_FILTER*/
        ), batches AS (
            SELECT ref_batch_id, use_case,
                   CASE WHEN min(business_dt) = max(business_dt) THEN min(business_dt) END AS business_dt
            FROM eligible GROUP BY ref_batch_id, use_case
        ), selected AS (
            SELECT * FROM batches
            ORDER BY business_dt DESC NULLS LAST, ref_batch_id DESC, use_case
            LIMIT :pageSize OFFSET :pageOffset
        ), sessions AS (
            SELECT e.session_id, e.journey_id, e.current_node_id, e.status, e.channel,
                   b.ref_batch_id, b.use_case, b.business_dt
            FROM selected b JOIN eligible e
              ON e.ref_batch_id = b.ref_batch_id AND e.use_case = b.use_case
        """;

    private static final String VISITS = """
        ), visits AS (
            SELECT s.session_id, n.node_code FROM sessions s
            JOIN cern.chat_node_history h ON h.session_id = s.session_id
            JOIN cern.chat_node n ON n.node_id = h.node_id AND n.journey_id = s.journey_id
            UNION ALL
            SELECT s.session_id, n.node_code FROM sessions s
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
            FROM sessions s LEFT JOIN flags f ON f.session_id = s.session_id
        ), results AS (
            SELECT ref_batch_id, use_case, business_dt, channel,
                   count(*) AS total_sessions,
                   count(*) FILTER (WHERE status='NOT_STARTED') AS not_started,
                   coalesce(sum(menu),0) AS menu_count,
                   count(*) FILTER (WHERE choices>0) AS chose_any,
                   count(*) FILTER (WHERE visited IS NULL) AS no_node,
                   count(*) FILTER (WHERE choices>1) AS multiple,
                   coalesce(sum(pay_now),0) AS pay_count, coalesce(sum(soon),0) AS soon_count,
                   coalesce(sum(unaware),0) AS unaware_count, coalesce(sum(low_use),0) AS low_count
            FROM marked GROUP BY ref_batch_id, use_case, business_dt, channel
        """;

    private static final String OUTPUT = """
        )
        -- Preserve the true total even for an out-of-range page.
        SELECT t.batch_count, r.ref_batch_id, r.use_case, r.business_dt, r.channel,
               r.total_sessions, r.not_started, r.menu_count, r.chose_any, r.no_node, r.multiple,
               r.pay_count, r.soon_count, r.unaware_count, r.low_count
        FROM (SELECT count(*) AS batch_count FROM batches) t LEFT JOIN results r ON TRUE
        ORDER BY r.business_dt DESC NULLS LAST, r.ref_batch_id DESC, r.use_case,
                 CASE r.channel WHEN 'SMS' THEN 1 WHEN 'EMAIL' THEN 2 WHEN 'WHATSAPP' THEN 3 ELSE 4 END
        """;

    public record Row(String id, String useCase, LocalDate date, String channel,
                      long sessions, long notStarted, long menu, long chose, long noNode,
                      long multiple, long pay, long soon, long unaware, long lowUse) {}
    public record Result(long total, List<Row> rows) {}

    @Transactional(readOnly = true)
    public Result fetch(OutreachReportRequest request) {
        request.validate();
        String filters = "";
        if (request.outreachId() != null) filters += " AND s.ref_batch_id = :batchId";
        if (request.businessDate() != null) filters += " AND s.business_dt = :businessDate";
        // Both allowed journey names belong to the same public NOT_MET_AMB funnel.
        String channelFilter = request.channel().isEmpty() ? "" :
                IntStream.range(0, request.channel().size()).mapToObj(i -> ":ch" + i)
                        .collect(Collectors.joining(", ", " AND channel IN (", ")"));
        // A channel filter changes batch eligibility and the reported date.
        String sql = snapshotEnabled ? SNAPSHOT + OUTPUT
                : (request.channel().isEmpty() ? LIVE_PAGE_FIRST : LIVE_FILTER_FIRST) + VISITS + OUTPUT;
        Query query = entityManager.createNativeQuery(sql.replace("/*BASE_FILTERS*/", filters)
                .replace("/*CHANNEL_FILTER*/", channelFilter));
        if (request.outreachId() != null) query.setParameter("batchId", request.outreachId());
        if (request.businessDate() != null) query.setParameter("businessDate", request.businessDate());
        for (int i = 0; i < request.channel().size(); i++)
            query.setParameter("ch" + i, request.channel().get(i));
        query.setParameter("pageSize", request.size());
        query.setParameter("pageOffset", (long) request.page() * request.size());
        List<Row> rows = new ArrayList<>();
        long total = 0;
        for (Object item : query.getResultList()) {
            Object[] v = (Object[]) item;
            total = number(v[0]);
            if (v[1] == null) continue;
            rows.add(new Row((String) v[1], (String) v[2], date(v[3]), (String) v[4],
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
