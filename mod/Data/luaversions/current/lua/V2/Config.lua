-- The private observer enables reducers, never writes. No campaign in the daily.
-- Schema covers persisted subscriptions: v1 lacks the four stock event traces.
return {schema=2, log_prefix='V2 memory ', enabled=false, effects=false,
        receipt=false, max_active=2, max_round=10000}
