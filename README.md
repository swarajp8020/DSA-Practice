# Live AMB reporting for cern-analytics-service

Apply the four main Java replacements and update the service test. Based on the shared template with com.cern.analytics imports. Retain the existing GET controller with @ModelAttribute and service interface. Adjust imports if your application uses different packages. Update any callers constructing the request record for the two new trailing fields. Remove obsolete snapshot settings for this repository. No view, cache or refresh job is used. Leave existing database objects intact during validation.

## Contract

Each outreaches item represents (journeyId, refBatchId). journeyName is the actual chat_journey.name joined via chat_session.journey_id. The supported names are AMB, NOT_MET_AMB and NOT_MET_AMB_DYNAMIC. The existing useCase remains the shared NOT_MET_AMB reporting category. Validate that AMB uses the same node codes before rollout. The response replaces outreachId with refBatchId. Coordinate the client change. For input, outreachId remains a legacy batch alias. Conflicting IDs return 400. Journey IDs use Java long. Pagination counts matching journey/batch pairs. Multiple dates for one pair yield a null businessDate unless filtered to one day.

Try GET /v1/reporting/business-funnel with the usual service prefix and any of the following query strings. Replace IDs with actual UAT values.

- ?journeyId=1&page=0&size=20
- ?refBatchId=1788764663895&businessDate=2026-12-23
- ?businessDate=2026-12-23&channel=SMS
- No parameters for all dates, page 0, size 20

## Validate in UAT

Run 01_profile.sql statement by statement before and after index changes. The unfiltered EXPLAIN is estimate-only by default. For measured results use EXPLAIN (ANALYZE, BUFFERS, TIMING OFF) on that query during a controlled test. Compare the same data and filters across runs. Check actual rows, loops, temporary reads/writes and time. Check the request key (ref_batch_id,id,child_id) has at most one match per session to avoid inflated totals. Reconcile channel totals against distinct sessions. Check AMB journey node codes and outcome counts with known completed sessions.

Review 02_candidates.sql with the DBA. Skip redundant indexes, use one statement at a time and check validity after creation. Existing index names do not guarantee matching definitions. The request covering index assumes PostgreSQL 11+. Roll back code via the previous release. Only remove newly created indexes after DBA review.

Without a channel filter the query pages journey/batch keys before joining requests and history. Channel filters require request resolution before pagination. Exact totalElements still requires finding all eligible keys, and selected campaigns can contain millions of sessions. dbFetchMs measures getResultList only. Compare with HTTP latency and test both small and large campaigns before switching UAT traffic. Indexes do not guarantee the previous snapshot latency.

## Local verification

Synthetic PostgreSQL tests checked 12 cases before and after creating candidate indexes, including a shared batch across journeys, multiple batches per journey, dates, channel priority, overlapping node flags and empty pages. Three Java checks ran with dependency stubs. No application deployment or UAT performance test was performed.
