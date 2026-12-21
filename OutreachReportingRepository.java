package com.cern.communication.repository;

import com.cern.communication.dto.request.OutreachReportRequest;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import jakarta.persistence.Query;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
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

    private static final String SQL = loadSql();

    public record Row(String id, String useCase, LocalDate date, String channel,
                      long sessions, long notStarted, long menu, long chose, long noNode,
                      long multiple, long pay, long soon, long unaware, long lowUse) {}
    public record Result(long total, List<Row> rows) {}

    private static String loadSql() {
        try (var in = OutreachReportingRepository.class.getResourceAsStream("/sql/outreach-report.sql")) {
            if (in == null) throw new IllegalStateException("Missing sql/outreach-report.sql");
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
    }

    @Transactional(readOnly = true)
    public Result fetch(OutreachReportRequest request) {
        String filters = "";
        if (request.outreachId() != null) filters += " AND s.ref_batch_id = :batchId";
        if (request.businessDate() != null) filters += " AND s.business_dt = :businessDate";
        // The only enabled funnel is NOT_MET_AMB. The controller rejects other use cases.
        String channelFilter = request.channel().isEmpty() ? "" :
                IntStream.range(0, request.channel().size()).mapToObj(i -> ":ch" + i)
                        .collect(Collectors.joining(", ", " AND channel IN (", ")"));
        Query query = entityManager.createNativeQuery(SQL.replace("/*BASE_FILTERS*/", filters)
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
