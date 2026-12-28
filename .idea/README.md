# Business funnel UAT candidate

For the CERN_Funnel_Metabase.zip version of cern-analytics-service. Preserve your existing repository for rollback. Compare local changes before replacing src/main/java/com/cern/analytics/repository/OutreachReportingRepository.java. No new dependencies, database objects, scheduled refresh or Helm settings. Run the application build and existing tests before deploying.

Only the default and channel-only dashboard paths (including page and size) use broad=true. Date, journey, use case, batch and mode=metabase retain their previous SQL paths. Optional dates remain optional. No implicit latest-date default.

The broad path reads chat_session through one SQL reference, combines valid history and current node flags per session, groups raw channel pairs, resolves request before session channel, then merges the groups before counting and paging campaign keys. Mixed dates still produce null. The request join must be unique on (ref_batch_id,id,child_id) just as in the existing report. The history aggregation reads all history. A large history table or increased campaign count can make this path slower. Check actual partitions and plans before release.

## DBeaver

1. Run 01_check.sql to inspect indexes and partitions. Check the application role and DB match. Review stats for chat_journey and partition parents with the DBA. No DDL included.
2. Run 02_estimate.sql to plan page 0 size 20 without executing the report. Compare with the saved old plan. Watch for repeated large scans, large nested loops and estimated group sizes.
3. Only in a controlled window run 03_measure.sql once. It executes the expensive report. Export the entire plan through Execution Time. Compare temporary blocks and elapsed time under comparable load. Never run both timing tests simultaneously.
4. Confirm matching totals by journey ID, batch and channel, mixed dates, empty pages and filters before accepting the change. Check dbFetchMs and end-to-end latency separately. Compare the same inputs. For the dated control use ?refBatchId=1788764663895&journeyId=2&businessDate=2026-12-23. The original UAT snapshot had 106 sessions. Revert the Java file if results change or timings regress.

## Local evidence

Java source compiled against local stubs. 18 PostgreSQL query cases, 13 validation cases and a single-batch metric comparison passed. Synthetic PostgreSQL single-user runs with 200,000 added sessions, matching requests and 40,000 added history rows, analyzed tables, three runs per variant. Old 4007/1312/1873 ms, candidate 1100/847/2849 ms. Results varied substantially. These measurements do not predict UAT latency. No live application or UAT connection was available.
