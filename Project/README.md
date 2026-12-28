# Live business funnel

Merge src into cern-analytics-service, retaining your internal security, response wrapper and namespace. This version replaces the prior controller, service interface, implementation, request, response, repository and test. Adapt package names or additional service implementors if needed. No resource SQL, materialized view, cache or new configuration is required. The SQL files are for DBeaver only.

## Compare the same records first

GET /v1/reporting/business-funnel behind your existing namespace. Send parameters in Params, without a body. Use a batch present in the same database and role as the card.

1. ?mode=metabase&refBatchId=1797430309582 executes the screenshot card inside the repository, binding the text variable via JPA. Only NOT_MET_AMB. The usual API envelope contains a list of ten-column maps. This opt-in comparison rejects extra filters. It groups by name as the card does. Keep it under existing access controls.
2. ?refBatchId=1797430309582&useCase=NOT_MET_AMB executes the dashboard version. Compare counts with step 1. It preserves journey IDs, groups by campaign, adds no-node and multiple counts, and fills absent channels in Java. Compare across all pages if multiple IDs share a name. Check 01_metabase.sql then 02_compare.sql. A zero-row card alone proves nothing. The comparison assumes the first 20 pairs cover the batch. Check that the request join is unique on (ref_batch_id,id,child_id) since duplicates inflate both reports.
3. ?businessDate=2026-12-23&refBatchId=1788764663895&useCase=NOT_MET_AMB_DYNAMIC&channel=EMAIL should show 40 if the previous UAT fixture is unchanged. Inspect every outcome breakdown. Test channel=email alone as well.
4. ?channel=SMS,EMAIL&journeyId=1&page=0&size=10 combines filters. Multiple values within a field are OR. Different fields are AND. useCase now matches the actual journey name and is returned as such. AMB, NOT_MET_AMB and NOT_MET_AMB_DYNAMIC are distinct. Omission includes all three. Check that each uses the same node codes. outreachId is a legacy alias of refBatchId. Dates are optional ISO dates. Mixed dates on one campaign yield a null date.
5. Expect 400 for channels=EMAIL, channel=, channel=VOICE, incompatible batch aliases, invalid date, repeated scalar or unknown parameter. Valid filters with no matching sessions produce an empty page. Repeated channel/useCase values and comma lists are supported. UNKNOWN appears only when present. Without a channel filter, standard channels appear even with zero counts.
6. No parameters still means all history, page 0 size 20. Exact totalElements requires discovering all campaign keys. A page limits campaigns, not session count. The channel-only path resolves request precedence before pagination, which can still be expensive. Single batch bypasses the initial global campaign list. The no-channel page path lets PostgreSQL use separate history and current-node lookups without carrying joined request fields through them.

## Performance

Run 03_plans.sql for the specific slow shape first. Capture the plan, actual row counts, loops, temp reads/writes, execution time, source=live dbFetchMs (normal mode only) and end-to-end duration. Compare cold and warm repetitions. Check pool wait and request routing if database time is small. Review 04_candidates.sql only after checking existing indexes. Do not run all indexes by default. No UAT timings were available.

Synthetic verification used Java-generated SQL on local PostgreSQL, Java checks with framework stubs, and the screenshot SQL baseline. Run the real Spring build and HTTP tests in your environment before deployment.
